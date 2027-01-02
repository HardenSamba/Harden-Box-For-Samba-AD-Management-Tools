<#
    The long operations of a console in the background: a worker (a runspace of its own, HMAD
    imported in it once) runs them one at a time, while the window stays drawn and answers; the
    window says what runs and can cancel it. What an operation returns comes back to the window on
    its thread (-Done), or its error (-Failed), or its cancellation (-Cancelled).

    The block of an operation runs in the worker, in the scope of the module there: it finds the
    functions of HMAD, not the variables of the window; what it needs is given with -ArgumentList.
    The classes of HMAD are the same types in both runspaces, and the worker gets the state of the
    module the window has when the operation starts: the language and the configuration of the
    domain.

    An object of a class of HMAD belongs to the runspace that made it: PowerShell runs its methods
    there, whoever calls them. So a domain given to an operation is made again in the worker
    (Copy-OADUCWorkerDirectory): the methods of the one of the window would run on the thread of
    the window, which would not answer until they end. And what an operation returns is made again
    in the window (Copy-OADUCWorkerResult): the methods of an object of the worker fail once the
    worker is closed. What the operation changed is not in the domain the window has: -Done forgets
    what it had read of it. The other objects given to an operation hold values; a short method of
    one (ToString) is taken by the window between two commands of its pipeline: the timer of an
    operation runs Start-Sleep -Milliseconds 0 every 5 ms for that. (NoRunspaceAffinity on the
    classes is not the way: their methods would then look for the functions of the module in the
    session of the caller, where a closure or a script of the user does not have them.)

    Without a worker (-Inline: the GUI tests, whose mocks are in the runspace of the window), the
    block runs on the thread of the window, posted, as before.
#>

# A worker: its runspace opened and HMAD imported in it, started at once (some seconds on Windows,
# where the module is scanned); the first operation waits for the import.
function New-OADUCWindowWorker {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param()

    $modulePath = $MyInvocation.MyCommand.Module.Path -replace '\.psm1$', '.psd1'
    $runspace = [runspacefactory]::CreateRunspace()
    $runspace.Open()
    $powershell = [powershell]::Create()
    $powershell.Runspace = $runspace
    [void]$powershell.AddScript('param($Path) $global:HMADWorker = $true; Import-Module $Path -WarningAction SilentlyContinue -InformationAction SilentlyContinue | Out-Null').AddArgument($modulePath)
    @{ PowerShell = $powershell; Runspace = $runspace; Handle = $powershell.BeginInvoke(); Ready = $false; Operation = $null }
}

# The domain of a window made again in the worker: where it is read and written, with what account;
# what the window has read of it is not taken, it is read again when it is needed.
function Copy-OADUCWorkerDirectory {
    [CmdletBinding()]
    [OutputType([OADUCLdapDirectory])]
    param([Parameter(Mandatory)] [OADUCLdapDirectory]$Directory)

    $copy = [OADUCLdapDirectory]::new($Directory.DomainName, $Directory.Domain.DistinguishedName, $Directory.Server, $Directory.ServerType)
    foreach ($name in 'NetBiosName', 'Source', 'IsReadOnly', 'IsDemonstration', 'Account', 'AccountSid', 'IsDomainAdministrator', 'ManagerSids', 'AuditTier', 'ServerVersion', 'PdcEmulator', 'Credential', 'UseSsl', 'Port') { $copy.$name = $Directory.$name }
    # And the configuration of its domain, when it is known: not read again, and what is done with the
    # copy is checked and audited as with the one of the window.
    $own = $null
    if ([object]::ReferenceEquals($script:OADUCConfigurationState.Directory, $Directory)) { $own = $script:OADUCConfigurationState }
    elseif (-not $script:OADUCConfigurationStateTable.TryGetValue($Directory, [ref]$own)) { $own = $null }
    if ($own) { Set-OADUCConfigurationState -State $own -Directory $copy }
    $copy
}

# What an operation returned, made again in the runspace of the window: an object of a class of
# HMAD, or a table of them, with the same values; anything else as it is.
function Copy-OADUCWorkerResult {
    [CmdletBinding()]
    param([AllowNull()] [object]$Value)

    if ($null -eq $Value) { return }
    $object = $Value.PSObject.BaseObject
    if ($object -is [hashtable]) {
        $copy = @{}
        foreach ($key in $object.Keys) { $copy[$key] = $object[$key]; if ($null -ne $copy[$key] -and $copy[$key].GetType().Name -like 'OADUC*') { $copy[$key] = Copy-OADUCWorkerResult -Value $object[$key] } }
        return $copy
    }
    $type = $object.GetType()
    if ($type.Name -notlike 'OADUC*' -or $type.IsArray -or $type.IsEnum -or -not $type.GetConstructor([type]::EmptyTypes)) { return $Value }
    $copy = $type::new()
    foreach ($property in $type.GetProperties([System.Reflection.BindingFlags]'Public, Instance')) { if ($property.CanWrite) { $property.SetValue($copy, $property.GetValue($object)) } }
    $copy
}

# Stops what the worker runs and closes its runspace (the window is closed). What it runs ends first
# (a call to a domain controller): it is waited for on another thread, the other windows go on.
function Remove-OADUCWindowWorker {
    [CmdletBinding()]
    param([AllowNull()] [hashtable]$Worker)

    if (-not $Worker) { return }
    if ($Worker.Operation -and $Worker.Operation.Timer) { $Worker.Operation.Timer.Stop() }
    if ($Worker.PowerShell.InvocationStateInfo.State -in 'Running', 'Stopping') {
        try { [void]$Worker.PowerShell.BeginStop($null, $null) } catch { Write-Verbose "The worker is not stopped: $($_.Exception.Message)" }
        $null = [System.Threading.Tasks.Task]::Run([System.Action][System.Delegate]::CreateDelegate([System.Action], $Worker.Runspace, 'Dispose'))
        return
    }
    $Worker.PowerShell.Dispose()
    $Worker.Runspace.Dispose()
}

# Runs $ScriptBlock in the worker; -Done gets what it returned, -Failed its error (an ErrorRecord),
# -Cancelled is called once Stop-OADUCWindowOperation stopped it. All three on the thread of the
# window, with -Context last (the state of a window: a handler that is no closure finds it there,
# and still finds the functions of the module). Throws when an operation runs already.
function Start-OADUCWindowOperation {
    [CmdletBinding()]
    param(
        # $null: the block runs on the thread of the window (-Inline).
        [AllowNull()] [hashtable]$Worker,
        [Parameter(Mandatory)] [scriptblock]$ScriptBlock,
        [object[]]$ArgumentList = @(),
        [Parameter(Mandatory)] [scriptblock]$Done,
        [Parameter(Mandatory)] [scriptblock]$Failed,
        [scriptblock]$Cancelled = {},
        [object]$Context,
        # The language of the interface, given to the worker.
        [string]$Language
    )

    if (-not $Worker) {
        # Posted: what the window shows first (the banner) is drawn before the block runs.
        $inline = @{ ScriptBlock = $ScriptBlock; ArgumentList = $ArgumentList; Done = $Done; Failed = $Failed; Context = $Context }
        [Avalonia.Threading.Dispatcher]::UIThread.Post([System.Action] {
                $result = $null
                $arguments = @($inline.ArgumentList)
                try { $result = @(& $inline.ScriptBlock @arguments) } catch { & $inline.Failed $_ $inline.Context; return }
                & $inline.Done $result $inline.Context
            }.GetNewClosure(), [Avalonia.Threading.DispatcherPriority]::Background)
        return
    }
    if ($Worker.Operation) { throw 'An operation of the console runs already: wait for it, or cancel it.' }

    $operation = @{ Done = $Done; Failed = $Failed; Cancelled = $Cancelled; Context = $Context; Stopped = $false; Handle = $null; Output = $null; Timer = $null; Started = $false }
    $Worker.Operation = $operation
    # The configuration of the domain of each directory given to the operation, the first one in use in
    # the worker; without a directory, the one in use here.
    $configurations = @(foreach ($argument in $ArgumentList) { if ($argument -is [OADUCDirectory]) { (Get-OADUCConfigurationState -Directory $argument).Clone() } })
    if (-not $configurations.Count) { $configurations = @((Get-OADUCConfigurationState).Clone()) }
    $state = @{
        Configuration = $configurations
        Language      = $(if ($Language) { $Language } else { $script:OADUCLanguage })
    }
    $start = {
        $Worker.PowerShell.Commands.Clear()
        [void]$Worker.PowerShell.AddScript({
                param($Body, $Arguments, $State)
                $module = Get-Module HMAD
                & $module {
                    param($State)
                    Set-OADUCConfigurationState -State $State.Configuration[0]
                    foreach ($each in $State.Configuration) { if ($each.Directory) { Set-OADUCConfigurationState -State $each -Directory $each.Directory } }
                    $null = Set-OADUCLanguage -Language $State.Language
                } $State
                for ($i = 0; $i -lt $Arguments.Count; $i++) {
                    if (& $module { param($Value) $Value -is [OADUCLdapDirectory] } $Arguments[$i]) { $Arguments[$i] = & $module { param($Value) Copy-OADUCWorkerDirectory -Directory $Value } $Arguments[$i] }
                }
                & $module ([scriptblock]::Create($Body)) @Arguments
            }.ToString()).AddArgument($ScriptBlock.ToString()).AddArgument(@($ArgumentList)).AddArgument($state)
        # Its own collection for what it gives: after an invocation that was stopped, EndInvoke returns
        # nothing for the next one.
        $none = [System.Management.Automation.PSDataCollection[psobject]]::new()
        $none.Complete()
        $operation.Output = [System.Management.Automation.PSDataCollection[psobject]]::new()
        $operation.Handle = $Worker.PowerShell.BeginInvoke($none, $operation.Output)
        $operation.Started = $true
    }.GetNewClosure()

    # The timer of the window: the import first, then the operation, then what it gives. A closure
    # does not find the functions of the module by their names: the one it calls goes with it.
    $copyResult = ${function:Copy-OADUCWorkerResult}
    $operation.Timer = [Avalonia.Threading.DispatcherTimer]::new()
    $operation.Timer.Interval = [TimeSpan]::FromMilliseconds(5)
    $operation.Timer.Add_Tick({
            # The calls of the worker to the methods of the classes, taken here (see above).
            Start-Sleep -Milliseconds 0
            if (-not $Worker.Ready) {
                if (-not $Worker.Handle.IsCompleted) { return }
                $Worker.Ready = $true
                try { [void]$Worker.PowerShell.EndInvoke($Worker.Handle) } catch { Write-Verbose "Import of the worker: $($_.Exception.Message)" }
                $Worker.PowerShell.Streams.ClearStreams()
            }
            if ($operation.Stopped -and -not $operation.Started) {
                $operation.Timer.Stop(); $Worker.Operation = $null
                & $operation.Cancelled $operation.Context
                return
            }
            if (-not $operation.Started) { & $start; return }
            if (-not $operation.Handle.IsCompleted) { return }
            $operation.Timer.Stop()
            $Worker.Operation = $null
            $result = $null
            $failure = $null
            try {
                $null = $Worker.PowerShell.EndInvoke($operation.Handle)
                $result = @(foreach ($each in $operation.Output) { & $copyResult -Value $each })
                if ($Worker.PowerShell.HadErrors -and $Worker.PowerShell.Streams.Error.Count) { $failure = $Worker.PowerShell.Streams.Error[0] }
            } catch {
                $failure = $_
            }
            $Worker.PowerShell.Streams.ClearStreams()
            if ($operation.Stopped) { & $operation.Cancelled $operation.Context; return }
            if ($failure) {
                # The error of the block, not the one of EndInvoke that carries it.
                $record = $failure
                $inner = $failure.Exception
                while ($inner) {
                    if ($inner -is [System.Management.Automation.IContainsErrorRecord] -and $inner.ErrorRecord -and $inner -isnot [System.Management.Automation.MethodInvocationException]) { $record = $inner.ErrorRecord; break }
                    $inner = $inner.InnerException
                }
                & $operation.Failed $record $operation.Context
                return
            }
            & $operation.Done $result $operation.Context
        }.GetNewClosure())
    $operation.Timer.Start()
}

# Cancels the operation the worker runs: the pipeline is stopped (between two commands: a call to
# a domain controller ends first), then -Cancelled is called.
function Stop-OADUCWindowOperation {
    [CmdletBinding()]
    param([AllowNull()] [hashtable]$Worker)

    if (-not $Worker -or -not $Worker.Operation -or $Worker.Operation.Stopped) { return }
    $Worker.Operation.Stopped = $true
    if ($Worker.Operation.Started) { [void]$Worker.PowerShell.BeginStop($null, $null) }
}
