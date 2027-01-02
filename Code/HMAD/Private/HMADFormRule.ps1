<#
    The rules of a form: what a command of Forms.json calculates for a field. Visible and readOnly give
    true or false, default a value, list the values to choose from.

    A command runs away from the window, which stays drawn and answers: in a worker (a runspace of its own
    with HMAD imported, New-OADUCWindowWorker), one for every form, one command at a time, the others
    wait. It runs in the global scope, as if it was typed at a prompt: it finds the commands of HMAD
    and of the modules of the computer, not the private functions of HMAD. It gets $Request, what the
    form holds (Get-HMADFormRequest), which a param($Request) block gets too.

    When a field changes, half a second after the last key, the rules of the other fields that
    read it ($Request.l) are calculated again; every rule of the others when the field says
    "recalculate": true, none when it says false. What a rule changes counts as a change too, a few
    times only until the next change of the user: two fields that never agree end.

    A command that fails, or that takes more than its timeout, is said under its field. A field is then
    shown, and read only: what is not known is not open.

    In a test without a worker ($script:HMADFormInline), the commands run at once on the thread of the
    window.
#>

$script:HMADFormWorker = $null
$script:HMADFormQueue = [System.Collections.Generic.List[hashtable]]::new()
$script:HMADFormRun = $null
$script:HMADFormTimer = $null
$script:HMADFormInline = $false
# The most values a list shows: more is a command without a filter.
$script:HMADFormItemLimit = 5000
# How many times a field changed by the rules has the others calculated, before the next change of the user.
$script:HMADFormWaveLimit = 8
# The commands of the forms: Auto (those of the domain of the computer or of the account), Always, Never.
$script:HMADFormCommandMode = 'Auto'
# The domain HMAD was started on, which Always is for: $null until a console is connected to another one, then
# DomainName ('' when it is not known) and Servers, the domain controllers read until then, or the one asked
# for when none was read.
$script:HMADFormCommandStart = $null

# What runs in the worker.
$script:HMADFormRunner = {
    param([string]$Command, $Request, [int]$Limit, [bool]$Own)
    $ErrorActionPreference = 'Stop'
    # Here only: a command of HMAD looks at the code of the programs it runs itself (klist -s).
    $PSNativeCommandUseErrorActionPreference = $true
    $ProgressPreference = 'SilentlyContinue'
    $ConfirmPreference = 'None'
    # A command of a module reads the preferences of the session, not those of here: without them, its error
    # would be no error but nothing, and nothing is an answer. Only in the runspace of the rules.
    if ($Own) { $global:ErrorActionPreference = 'Stop'; $global:ConfirmPreference = 'None' }
    $block = [scriptblock]::Create($Command)
    $(if ($block.Ast.ParamBlock -and $block.Ast.ParamBlock.Parameters.Count) { & $block $Request } else { & $block }) | Select-Object -First $Limit
}

# Forms.json is code of its domain: it runs for the domain of this computer or of the account, not for
# any domain an administrator connects to. Start-HMAD -FormCommand Always adds the domain HMAD is started
# on, not those chosen later in the bar of a console. A local file was chosen by the administrator.
function Test-HMADFormCommandAllowed {
    [CmdletBinding()]
    [OutputType([bool])]
    param([AllowNull()] $Directory)

    if ($script:HMADFormCommandMode -eq 'Never') { return $false }
    if ($script:HMADFormCommandMode -eq 'Always' -and (Test-HMADFormCommandStart -Directory $Directory)) { return $true }
    if ($script:HMADFormPath -or ($Directory -isnot [OADUCLdapDirectory] -and $Directory -isnot [GPOToolsLdapDirectory])) { return $true }
    $domain = "$($Directory.DomainName)"
    $own = $domain -and ($domain -in @((Get-PSGPOPlatform).DomainName, $(if ($IsWindows) { $env:USERDNSDOMAIN }) | Where-Object { $_ }) -or (-not $IsWindows -and $domain -eq (Get-HMADFormTicketDomain)))
    $own -and (Test-HMADFormServerName -Directory $Directory)
}

# What Always is for: every domain until a console is connected to another one, then the domain HMAD was started
# on. A domain controller read after that must have a name in this domain, as for Auto: it says itself of
# which domain it is. When this domain is not known (a server that did not answer), this server only.
function Test-HMADFormCommandStart {
    [CmdletBinding()]
    [OutputType([bool])]
    param([AllowNull()] $Directory)

    $start = $script:HMADFormCommandStart
    if ($null -eq $start) { return $true }
    $known = "$($Directory.Server)" -in $start.Servers
    if (-not $start.DomainName) { return $known }
    "$($Directory.DomainName)" -eq $start.DomainName -and ($known -or (Test-HMADFormServerName -Directory $Directory))
}

# Keeps the domain HMAD was started on, before the bar of a console connects it to another one the first time:
# the one a console has read, else what HMAD was asked for and could not read. No domain is guessed from the
# name of a server: it could be the one of another domain.
function Save-HMADFormCommandStart {
    [CmdletBinding()]
    param([Parameter(Mandatory)] [hashtable]$Bar)

    if ($script:HMADFormCommandMode -ne 'Always' -or $null -ne $script:HMADFormCommandStart) { return }
    $bars = @($Bar) + @(if ($script:HMADHost) { foreach ($page in @($script:HMADHost.State.Pages.Values)) { Get-HMADConnectionBar -Window $script:HMADHost.Window -Page $page } })
    $read = @(foreach ($each in $bars) { if ($each.Contract) { & $each.Contract.Directory | Where-Object { $_ -is [OADUCLdapDirectory] -or $_ -is [GPOToolsLdapDirectory] } } })
    $asked = if ($Bar.Parameters) { $Bar.Parameters } else { @{} }
    $server = if (-not $read.Count -and -not $asked.DomainName) { "$($asked.Server)".Trim().TrimEnd('.') }
    $name = if ($read.Count) { "$($read[0].DomainName)" } elseif (-not $server) { Get-HMADConnectionName -DomainParameters $asked }
    $script:HMADFormCommandStart = @{ DomainName = "$name"; Servers = [string[]]@(if ($server) { $server } else { $read | Where-Object { "$($_.DomainName)" -eq $name } | ForEach-Object { "$($_.Server)" } }) }
}

# The server says itself of which domain it is: one of another domain could name ours, and have its commands
# run. Forms.json is read from the name of the directory ($Directory.Server): that name must be in the domain too, one
# label before it, and Kerberos checks who answers to it.
function Test-HMADFormServerName {
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)] $Directory)

    "$($Directory.Server)" -match ('^[\w-]+\.' + [regex]::Escape("$($Directory.DomainName)") + '\z')
}

# Linux and macOS: the domain of the account, from its Kerberos ticket (MIT and Heimdal); nothing without one.
function Get-HMADFormTicketDomain {
    [CmdletBinding()]
    [OutputType([string])]
    param()

    if (-not (Get-Command -Name 'klist' -CommandType Application -ErrorAction SilentlyContinue)) { return '' }
    try { $result = Invoke-PSGPONativeCommand -FilePath '/usr/bin/env' -ArgumentList 'LC_ALL=C', 'klist' -TimeoutSeconds 10 } catch { return '' }
    if ($result.ExitCode -eq 0 -and (@($result.Output) -join "`n") -match '(?m)^\s*(?:Default principal|Principal):[ \t]*\S.*@([^@\s]+)\s*$') { $Matches[1].ToLowerInvariant() } else { '' }
}

# A rule of a field of a window.
function New-HMADFormRule {
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Makes an object in memory.')]
    [OutputType([hashtable])]
    param([Parameter(Mandatory)] [hashtable]$Field, [Parameter(Mandatory)] [ValidateSet('visible', 'readOnly', 'default', 'list')] [string]$Type, [Parameter(Mandatory)] [hashtable]$Source)

    # Known: calculated once at least. Stale: not calculated while the field is hidden. Missing: its
    # value is not in the list of the field. Failed: what it gave last was an error, also while it is asked again.
    @{
        Field = $Field; Type = $Type; Command = $Source.Command; Timeout = $Source.Timeout; DependsOn = $Source.DependsOn; DependsOnAll = $Source.DependsOnAll
        Reading = $false; Known = $false; Stale = $false; Problem = ''; Missing = $false; Failed = $false
    }
}

# The rules to calculate again when $Name changes: never those of the field itself (one that is read
# only once it has a value would be at the first letter).
function Get-HMADFormDependent {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param([Parameter(Mandatory)] [hashtable]$Form, [Parameter(Mandatory)] [string]$Name)

    $recalculate = $Form.Fields[$Name].Recalculate
    if ($recalculate -eq $false) { return }
    foreach ($field in $Form.Fields.Values) {
        if ($field.Name -eq $Name) { continue }
        foreach ($rule in $field.Rules.Values) { if ($recalculate -or $rule.DependsOnAll -or $Name -in $rule.DependsOn) { $rule } }
    }
}

# A field changed: the rules that depend on it are calculated again, once the typing stops.
function Update-HMADFormDependent {
    [CmdletBinding()]
    param([Parameter(Mandatory)] [hashtable]$Form, [Parameter(Mandatory)] [string]$Name)

    if ($Form.Closed -or $Form.Starting) { return }
    # A change of the user starts again; one a rule makes goes on, until the rules agree.
    if (-not $Form.Applying) { $Form.Wave.Clear() }
    $rules = @(Get-HMADFormDependent -Form $Form -Name $Name)
    if (-not $rules.Count) { return }
    $Form.Wave[$Name] = 1 + $Form.Wave[$Name]
    if ($Form.Wave[$Name] -gt $script:HMADFormWaveLimit) {
        if ($Form.Wave[$Name] -eq $script:HMADFormWaveLimit + 1) { Write-OADUCLogEntry -Level Warning -Source 'Forms' -Message "The rules of $($Form.Name) change $Name again and again: they are not calculated any more until the next change." }
        return
    }
    foreach ($rule in $rules) {
        if (Test-HMADFormRuleStale -Rule $rule) { $rule.Stale = $true; continue }
        # A rule that waits for its turn will read what the form has then.
        if (@($script:HMADFormQueue | Where-Object { [object]::ReferenceEquals($_.Rule, $rule) }).Count) { continue }
        # What a rule changed is whole: nobody is typing it.
        if ($script:HMADFormInline -or $Form.Applying) { Start-HMADFormRule -Rule $rule; continue }
        if (-not $Form.Waiting.Contains($rule)) { $Form.Waiting.Add($rule) }
        # OK waits for it from now on.
        $rule.Reading = $true
        Update-HMADFormLook -Field $rule.Field
    }
    if (-not $Form.Waiting.Count) { return }
    if (-not $Form.Timer) {
        $Form.Timer = [Avalonia.Threading.DispatcherTimer]::new()
        $Form.Timer.Interval = [TimeSpan]::FromMilliseconds(500)
        $Form.Timer.Tag = $Form
        $Form.Timer.Add_Tick({
                param($clock)
                $clock.Stop()
                $waiting = @($clock.Tag.Waiting)
                $clock.Tag.Waiting.Clear()
                if ($clock.Tag.Closed) { return }
                foreach ($each in $waiting) { Start-HMADFormRule -Rule $each }
            })
    }
    $Form.Timer.Stop()
    $Form.Timer.Start()
}

# The list of a field that is not shown, and whether it is read only, wait until it is.
function Test-HMADFormRuleStale {
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)] [hashtable]$Rule)

    if ($Rule.Type -notin 'list', 'readOnly') { return $false }
    $visible = $Rule.Field.Rules['visible']
    -not $Rule.Field.Visible -or [bool]($visible -and -not $visible.Known)
}

# Calculates a rule: its command waits for its turn in the worker.
function Start-HMADFormRule {
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'A rule of a window.')]
    param([Parameter(Mandatory)] [hashtable]$Rule)

    $field = $Rule.Field
    if ($field.Form.Closed) { return }
    $Rule.Problem = ''
    $Rule.Missing = $false
    # It reads what the form has when its turn comes: nothing else to wait for.
    $null = $field.Form.Waiting.Remove($Rule)
    $Rule.Stale = Test-HMADFormRuleStale -Rule $Rule
    $Rule.Reading = -not $Rule.Stale
    Update-HMADFormMessage -Field $field
    Update-HMADFormLook -Field $field
    if ($Rule.Stale) { return }
    if ($script:HMADFormInline) { Invoke-HMADFormRuleInline -Rule $Rule; return }
    # The same rule asked again: what it was before is not wanted any more.
    foreach ($old in @($script:HMADFormQueue | Where-Object { [object]::ReferenceEquals($_.Rule, $Rule) })) { $null = $script:HMADFormQueue.Remove($old) }
    if ($script:HMADFormRun -and [object]::ReferenceEquals($script:HMADFormRun.Rule, $Rule)) { Stop-HMADFormRun }
    $script:HMADFormQueue.Add(@{ Rule = $Rule; Handle = $null; Until = $null; Stopped = $false; Late = $false })
    if (-not $script:HMADFormWorker) { $script:HMADFormWorker = New-OADUCWindowWorker; $script:HMADFormWorker.Since = [datetime]::UtcNow }
    if (-not $script:HMADFormTimer) {
        $script:HMADFormTimer = [Avalonia.Threading.DispatcherTimer]::new()
        $script:HMADFormTimer.Add_Tick({ Update-HMADFormRun })
    }
    $script:HMADFormTimer.Interval = [TimeSpan]::FromMilliseconds(40)
    $script:HMADFormTimer.Start()
}

# The command on the thread of the window.
function Invoke-HMADFormRuleInline {
    [CmdletBinding()]
    param([Parameter(Mandatory)] [hashtable]$Rule)

    $shell = [powershell]::Create([System.Management.Automation.RunspaceMode]::CurrentRunspace)
    $output = @()
    $problem = ''
    try {
        $null = $shell.AddScript($script:HMADFormRunner.ToString(), $true).AddArgument($Rule.Command).AddArgument((Get-HMADFormRequest -Form $Rule.Field.Form -FieldName $Rule.Field.Name)).AddArgument($script:HMADFormItemLimit + 1)
        $output = @($shell.Invoke())
    } catch { $problem = Get-HMADFormErrorText -ErrorRecord $_ } finally { $shell.Dispose() }
    Complete-HMADFormRule -Rule $Rule -Output $output -Problem $problem
}

# The error of a command, not the one of the call that carries it.
function Get-HMADFormErrorText {
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)] [System.Management.Automation.ErrorRecord]$ErrorRecord)

    $text = $ErrorRecord.Exception.Message
    for ($inner = $ErrorRecord.Exception; $inner; $inner = $inner.InnerException) {
        if ($inner -is [System.Management.Automation.RuntimeException] -and $inner -isnot [System.Management.Automation.MethodInvocationException]) { $text = $inner.Message }
    }
    "$text".Trim()
}

# Stops the command that runs: what it gives is not used.
function Stop-HMADFormRun {
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'A rule of a window.')]
    param()

    $run = $script:HMADFormRun
    if (-not $run -or $run.Stopped) { return }
    $run.Stopped = $true
    # How long it has to stop: a command that does not (a call that hangs) is left with its worker.
    $run.Until = [datetime]::UtcNow.AddSeconds(5)
    try { $null = $script:HMADFormWorker.PowerShell.BeginStop($null, $null) } catch { Write-Verbose "The command is not stopped: $($_.Exception.Message)" }
}

# The rules of a form that is closed are not calculated any more.
function Stop-HMADFormRule {
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'A rule of a window.')]
    param([Parameter(Mandatory)] [hashtable]$Form)

    if ($Form.Timer) { $Form.Timer.Stop() }
    foreach ($old in @($script:HMADFormQueue | Where-Object { [object]::ReferenceEquals($_.Rule.Field.Form, $Form) })) { $null = $script:HMADFormQueue.Remove($old) }
    if ($script:HMADFormRun -and [object]::ReferenceEquals($script:HMADFormRun.Rule.Field.Form, $Form)) { Stop-HMADFormRun }
}

# The worker closed: nothing uses it (some minutes without a rule, HMAD closed).
function Remove-HMADFormWorker {
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'A rule of a window.')]
    param()

    if ($script:HMADFormTimer) { $script:HMADFormTimer.Stop(); $script:HMADFormTimer = $null }
    $script:HMADFormQueue.Clear()
    $script:HMADFormRun = $null
    $worker = $script:HMADFormWorker
    $script:HMADFormWorker = $null
    if ($worker) { Remove-OADUCWindowWorker -Worker $worker }
}

# One step of the worker, on the thread of the window: its import, the command that runs, the next one.
function Update-HMADFormRun {
    [CmdletBinding()]
    param()

    $worker = $script:HMADFormWorker
    if (-not $worker) { if ($script:HMADFormTimer) { $script:HMADFormTimer.Stop() }; return }
    # The calls of the worker to the methods of the classes, taken here (OADUCWindowOperation.ps1).
    Start-Sleep -Milliseconds 0
    if (-not $worker.Ready) {
        if (-not $worker.Handle.IsCompleted) { return }
        $worker.Ready = $true
        try { [void]$worker.PowerShell.EndInvoke($worker.Handle) } catch { Write-OADUCLogEntry -Level Warning -Source 'Forms' -Message 'HMAD is not imported where the rules are calculated.' -ErrorRecord $_ }
        $worker.PowerShell.Streams.ClearStreams()
    }
    $run = $script:HMADFormRun
    if ($run) {
        $now = [datetime]::UtcNow
        $late = Get-PSGPOText 'The command takes more than {0} seconds.' $run.Rule.Timeout
        if (-not $run.Handle.IsCompleted) {
            if (-not $run.Stopped -and $now -gt $run.Until) { $run.Late = $true; Stop-HMADFormRun; return }
            if (-not $run.Stopped -or $now -le $run.Until) { return }
            # It does not stop: its worker is left, another one is made for the next rule.
            $script:HMADFormRun = $null
            $script:HMADFormWorker = $null
            Remove-OADUCWindowWorker -Worker $worker
            if ($run.Late) { Complete-HMADFormRule -Rule $run.Rule -Problem $late }
            if ($script:HMADFormQueue.Count -and -not $script:HMADFormWorker) { $script:HMADFormWorker = New-OADUCWindowWorker; $script:HMADFormWorker.Since = $now }
            return
        }
        $script:HMADFormRun = $null
        $worker.Since = $now
        $output = @()
        $problem = ''
        try { $output = @($worker.PowerShell.EndInvoke($run.Handle)) } catch { $problem = Get-HMADFormErrorText -ErrorRecord $_ }
        $worker.PowerShell.Streams.ClearStreams()
        if ($run.Late) { Complete-HMADFormRule -Rule $run.Rule -Problem $late }
        elseif (-not $run.Stopped) { Complete-HMADFormRule -Rule $run.Rule -Output $output -Problem $problem }
    }
    while ($script:HMADFormQueue.Count) {
        $next = $script:HMADFormQueue[0]
        $script:HMADFormQueue.RemoveAt(0)
        $field = $next.Rule.Field
        if ($field.Form.Closed) { continue }
        # Another one in the same runspace: after a stop, the next call of the same one gives nothing.
        $shell = [powershell]::Create()
        $shell.Runspace = $worker.Runspace
        $worker.PowerShell.Dispose()
        $worker.PowerShell = $shell
        $request = Get-HMADFormRequest -Form $field.Form -FieldName $field.Name
        $null = $worker.PowerShell.AddScript($script:HMADFormRunner.ToString(), $true).AddArgument($next.Rule.Command).AddArgument($request).AddArgument($script:HMADFormItemLimit + 1).AddArgument($true)
        $next.Until = [datetime]::UtcNow.AddSeconds($next.Rule.Timeout)
        $next.Handle = $worker.PowerShell.BeginInvoke()
        $script:HMADFormRun = $next
        $script:HMADFormTimer.Interval = [TimeSpan]::FromMilliseconds(40)
        return
    }
    # Nothing to calculate: the worker is kept some minutes for the next form, then closed.
    if (([datetime]::UtcNow - $worker.Since).TotalMinutes -ge 5) { Remove-HMADFormWorker; return }
    $script:HMADFormTimer.Interval = [TimeSpan]::FromSeconds(1)
}

# True or false from what a command gave, as an if reads it: nothing, $false, 0 and an empty text are
# false; the text false too.
function ConvertTo-HMADFormFlag {
    [CmdletBinding()]
    [OutputType([bool])]
    param([AllowNull()] [AllowEmptyCollection()] [object[]]$Output = @())

    if (@($Output).Count -eq 1 -and "$($Output[0])" -match '^\s*(true|false)\s*$') { return $Matches[1] -eq 'true' }
    [System.Management.Automation.LanguagePrimitives]::IsTrue($Output)
}

# What a command gave, or why it gave nothing: what it says of its field applied to the form.
function Complete-HMADFormRule {
    [CmdletBinding()]
    param([Parameter(Mandatory)] [hashtable]$Rule, [AllowNull()] [AllowEmptyCollection()] [object[]]$Output = @(), [AllowEmptyString()] [string]$Problem = '')

    $field = $Rule.Field
    $form = $field.Form
    if ($form.Closed) { return }
    # Asked again since (something was typed while the command ran): this answer is the one of before, and OK
    # still waits.
    if ($form.Waiting.Contains($Rule) -or @($script:HMADFormQueue | Where-Object { [object]::ReferenceEquals($_.Rule, $Rule) }).Count) { return }
    $Rule.Reading = $false
    $first = -not $Rule.Known
    $Rule.Known = $true
    $Rule.Failed = [bool]$Problem
    $before = $form.Applying
    $form.Applying = $true
    try {
        $items = [System.Collections.Generic.List[hashtable]]::new()
        if (-not $Problem -and $Rule.Type -in 'default', 'list') {
            try {
                if ($Output.Count -gt $script:HMADFormItemLimit) { throw (Get-PSGPOText 'The command gives more than {0} values: filter them.' $script:HMADFormItemLimit) }
                $seen = [System.Collections.Generic.HashSet[string]]::new()
                if ($Rule.Type -eq 'list' -or $field.Kind -ne 'Check') {
                    foreach ($value in $Output) {
                        $item = ConvertTo-HMADFormItem -Value $value -What 'What the command gives'
                        if (-not $item -or -not $item.Value) { continue }
                        if ($field.Kind -eq 'Number') {
                            $number = ConvertTo-HMADFormNumber -Text $item.Value
                            if (-not $number) { throw (Get-PSGPOText '{0} does not have the value {1}.' (Get-HMADFormFieldName -Field $field) $item.Value) }
                            $item.Value = $number
                        }
                        if ($seen.Add($item.Value)) { $items.Add($item) }
                    }
                }
                if ($Rule.Type -eq 'default') { Set-HMADFormComputed -Field $field -Output $Output -Item $items.ToArray() }
            } catch { $Problem = $_.Exception.Message }
        }
        $missing = $Rule.Problem
        $Rule.Problem = $Problem
        $Rule.Failed = [bool]$Problem
        if ($Problem) { $Rule.Missing = $false; Write-OADUCLogEntry -Level Warning -Source 'Forms' -Message "The rule '$($Rule.Type)' of $($field.Name) of $($form.Name) cannot be calculated: $Problem" }
        elseif ($Rule.Missing) { $Rule.Problem = $missing }
        switch ($Rule.Type) {
            # Not known: shown, and read only.
            'visible' { Set-HMADFormFieldVisible -Field $field -Visible ([bool]$Problem -or (ConvertTo-HMADFormFlag -Output $Output)) }
            # Read only, it has the value of its command, its default, the one of the window or of the object: not the one
            # typed before. Not known, it keeps it: it can be typed again once it is, or is given up then, also when it was
            # read only before the failure.
            'readOnly' {
                $was = $field.Settled
                $field.ReadOnly = [bool]$Problem -or (ConvertTo-HMADFormFlag -Output $Output)
                if (-not $Problem) {
                    $field.Settled = $field.ReadOnly
                    if ($field.ReadOnly -and (-not $was -or $field.Typed) -and ($field.Computed -or $field.Spec.Filled -or (-not $first -and ($field.Kept -or (Get-HMADFormGiven -Field $field))))) { Restore-HMADFormStart -Field $field }
                }
            }
            # An object that exists keeps its value; nothing can be chosen for a new one.
            'list' { if ($Problem) { $items.Clear() }; Set-HMADFormItem -Field $field -Item $items.ToArray() }
        }
    } finally { $form.Applying = $before }
    Update-HMADFormMessage -Field $field
    Update-HMADFormLook -Field $field
    # Try again had the keyboard, and goes away with the error: the field has it, or the first one that can be used.
    if ($field.Link.Retry -and $field.Link.Retry.IsKeyboardFocusWithin -and -not $field.Link.Message.IsVisible) {
        if ($field.Visible) { Show-HMADFormField -Field $field } else { Show-HMADFormStart -Control $field.Control }
    }
}

# The value a command gives to a field: while the user has not typed another one there.
function Set-HMADFormComputed {
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'A value of a window.')]
    param([Parameter(Mandatory)] [hashtable]$Field, [AllowEmptyCollection()] [object[]]$Output = @(), [AllowEmptyCollection()] [hashtable[]]$Item = @())

    $value = switch ($Field.Kind) {
        'Check' { ConvertTo-HMADFormFlag -Output $Output }
        'Values' { , [string[]]@($Item | ForEach-Object { $_.Value }) }
        default {
            if ($Item.Count -gt 1) { throw (Get-PSGPOText 'The command gives {0} values: the field has one.' $Item.Count) }
            if ($Item.Count) { $Item[0].Value } else { '' }
        }
    }
    # Nothing, for buttons: the one of the window. A choice and a number take it too (Set-HMADFormValue), once their list
    # says which: the command did not give it.
    if ($Field.Kind -eq 'Radio' -and -not $value) { $value = Get-HMADFormOwnChoice -Field $Field }
    $Field.Computed = @{ Value = $value; Label = $(if ($Item.Count) { "$($Item[0].Label)" } else { '' }) }
    # What is typed stays, also while nobody knows any more whether the field is shown or read only (the command that says
    # it failed): it is given up once the field really is (Restore-HMADFormStart).
    $failed = @('visible', 'readOnly' | Where-Object { $Field.Rules[$_] -and $Field.Rules[$_].Failed })
    $unsure = $failed.Count -and -not ($Field.ReadOnly -and 'readOnly' -notin $failed)
    if ($Field.Typed -and $Field.Visible -and ($unsure -or -not (Test-HMADFormLocked -Field $Field))) { return }
    $Field.Typed = $false
    Set-HMADFormComputedValue -Field $Field
}

# The field does not have the value its command calculated: an error, said under it; without a value, it has it. An
# error of the command itself stays: what was calculated is the value of before.
function Set-HMADFormMissing {
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'A rule of a window.')]
    param([Parameter(Mandatory)] [hashtable]$Field, [AllowEmptyString()] [string]$Value = '')

    $rule = $Field.Rules['default']
    if (-not $rule -or $rule.Failed) { return }
    if (-not $Value) {
        if ($rule.Missing) { $rule.Missing = $false; $rule.Problem = '' }
        return
    }
    $rule.Missing = $true
    $rule.Problem = Get-PSGPOText '{0} does not have the value {1}.' (Get-HMADFormFieldName -Field $Field) $Value
    Write-OADUCLogEntry -Level Warning -Source 'Forms' -Message "$($Field.Name) of $($Field.Form.Name) does not have the value its command gives: $Value"
}

# The field gets what its command calculated. Its list must have it, and so must the window: an error else, never the
# one calculated before.
function Set-HMADFormComputedValue {
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'A value of a window.')]
    param([Parameter(Mandatory)] [hashtable]$Field)

    $value = $Field.Computed.Value
    Set-HMADFormMissing -Field $Field
    if ($Field.List -and $Field.Visible -and $Field.Kind -ne 'Radio' -and "$value") {
        # A list gives the value once it has it.
        $Field.Default = $value
        if ($Field.Loaded) { Set-HMADFormItem -Field $Field -Item $Field.Items }
        return
    }
    $Field.Default = $null
    # Buttons: those the list leaves, once they are seen.
    $taken = $Field.Kind -ne 'Radio' -or -not $Field.List -or -not $Field.Visible -or $value -in @($Field.List.Items | ForEach-Object { $_.Value })
    if ($taken -and (Set-HMADFormValue -Field $Field -Value $value -Label $Field.Computed.Label)) { return }
    # Not the one calculated before.
    $null = Set-HMADFormValue -Field $Field -Value ''
    Set-HMADFormMissing -Field $Field -Value "$value"
}
