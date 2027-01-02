<#
    Domains for the tests of the bar of the connection: each one is read from its domain controllers as
    a console does, without any of them. Dot-sourced in InModuleScope HMAD.

    $script:TestDomains gives, by the name of a domain controller, the domain it is of;
    $script:TestAsked the parameters of each reading. The directories are of the classes of a domain
    read over LDAP (OADUCLdapDirectory, GPOToolsLdapDirectory): the consoles treat them as such.
    Those of the consoles of the directory have the objects of the sample, in memory, with the names
    of their domain.
#>

# The text of a sample, or the distinguished name of an entry, in another domain.
function ConvertTo-TestDomainText {
    param([string]$Text, [string]$DomainName)
    $Dn = 'DC=' + ($DomainName -replace '\.', ',DC=')
    $Text -replace 'DC=corp,DC=contoso,DC=com', $Dn -replace 'corp\.contoso\.com', $DomainName -replace 'DC=hardenbox,DC=labo', $Dn -replace 'hardenbox\.labo', $DomainName
}

# The source of a type name, as the code of a class writes it.
function Get-TestTypeText {
    param([type]$Type)
    if ($Type.IsArray) { return "$(Get-TestTypeText $Type.GetElementType())[]" }
    if ($Type.IsGenericType) { return "$($Type.Namespace).$($Type.Name -replace '`.*')[$(@($Type.GetGenericArguments() | ForEach-Object { Get-TestTypeText $_ }) -join ', ')]" }
    if ($Type.Assembly.IsDynamic) { $Type.Name } else { $Type.FullName }
}

# A directory read over LDAP whose objects are those of a directory in memory: each method that would
# ask a domain controller is the one of the memory.
function Initialize-TestMemoryClass {
    if ($script:TestMemoryClass) { return }
    $Kept = 'IsPdcEmulator', 'BeforeChange', 'GetConfigurationPath', 'GetConfigurationTarget', 'GetFormPath', 'LoadConfigurationFile', 'SaveConfigurationFile', 'HasFormerConfiguration', 'LoadFormFile', 'SaveFormFile'
    $Methods = foreach ($Method in [OADUCLdapDirectory].GetMethods([System.Reflection.BindingFlags]'Public, Instance, DeclaredOnly')) {
        if ($Method.IsSpecialName -or $Method.Name -in $Kept) { continue }
        $Parameters = @($Method.GetParameters())
        $Returns = if ($Method.ReturnType -eq [void]) { '' } else { 'return ' }
        '    [{0}] {1}({2}) {{ {3}$this.Memory.{1}({4}) }}' -f (Get-TestTypeText $Method.ReturnType), $Method.Name,
            (@($Parameters | ForEach-Object { "[$(Get-TestTypeText $_.ParameterType)]`$$($_.Name)" }) -join ', '), $Returns, (@($Parameters | ForEach-Object { "`$$($_.Name)" }) -join ', ')
    }
    $Source = @"
class TestMemoryDirectory : OADUCLdapDirectory {
    [OADUCDirectory]`$Memory
    TestMemoryDirectory([string]`$DomainName, [string]`$Dn, [string]`$Server, [OADUCDirectory]`$Memory) : base(`$DomainName, `$Dn, `$Server, 'Samba AD') {
        `$this.Memory = `$Memory
        `$this.Domain = `$Memory.Domain
        `$this.NetBiosName = `$Memory.NetBiosName
    }
$($Methods -join "`n")
}
[TestMemoryDirectory]
"@
    $script:TestMemoryClass = & ([scriptblock]::Create($Source))
}

# A domain as the consoles of the directory read it.
function New-TestMemoryDirectory {
    param([string]$DomainName = 'corp.contoso.com', [string]$Server = "dc1.$DomainName")
    Initialize-TestMemoryClass
    $Path = Join-Path ([System.IO.Path]::GetTempPath()) "HMAD-tests-$([guid]::NewGuid()).json"
    $Sample = Join-Path $PSScriptRoot '..' '..' '..' 'HMAD' 'OADUC' 'Samples' 'Directory.sample.json'
    try {
        [System.IO.File]::WriteAllText($Path, (ConvertTo-TestDomainText ([System.IO.File]::ReadAllText($Sample)) $DomainName))
        $Memory = Import-OADUCDirectory -Path $Path
    } finally { Remove-Item -LiteralPath $Path -Force -ErrorAction Ignore }
    $Directory = $script:TestMemoryClass::new($DomainName, 'DC=' + ($DomainName -replace '\.', ',DC='), $Server, $Memory)
    $Directory.PdcEmulator = "dc1.$DomainName"
    $Directory.Account = 'CORP\admin'
    $Directory.AuditTier = 'Tier0'
    $Directory
}

# A domain as the GPO consoles read it.
function New-TestGpoDirectory {
    param([string]$DomainName = 'corp.contoso.com', [string]$Server = "dc1.$DomainName")
    . (Join-Path $PSScriptRoot 'LdapDirectory.ps1')
    $Set = Get-TestLdapEntrySet
    foreach ($Entry in @($Set.Domain) + @($Set.Ous) + @($Set.Gpos)) {
        $Entry.DistinguishedName = ConvertTo-TestDomainText $Entry.DistinguishedName $DomainName
        foreach ($Name in @($Entry.Attributes.Keys)) { $Entry.Attributes[$Name] = [string[]]@($Entry.Attributes[$Name] | ForEach-Object { ConvertTo-TestDomainText $_ $DomainName }) }
    }
    $Directory = ConvertTo-PSGPOLdapDirectory -Server $Server -VendorName 'Samba Team (https://www.samba.org)' -DomainEntry $Set.Domain -OrganizationalUnitEntry $Set.Ous -GpoEntry $Set.Gpos 3>$null
    $Directory.PdcEmulator = "dc1.$DomainName"
    $Directory.Account = 'CORP\admin'
    $Directory.AuditTier = 'Tier0'
    $Directory.IsDomainAdministrator = $true
    # No Forms.json in its SYSVOL: the windows ask no domain controller for it.
    $HMADFormStateTable.AddOrUpdate($Directory, (New-HMADFormState))
    $Directory
}

# The password policies of a domain as Show-PSOManagerAvalonia reads them: those of the sample.
function New-TestPasswordPolicyStore {
    param([string]$DomainName = 'corp.contoso.com', [string]$Server = "dc1.$DomainName")
    $Store = [GPOToolsLdapPasswordPolicyStore]::new((New-TestGpoDirectory -DomainName $DomainName -Server $Server))
    $Store.Refresh()
    $Store
}

# A function of the module with other code until Restore-TestCommand: not a mock, which the pages of the
# window of Start-HMAD do not see (Open-HMADConsole), and which keeps in memory what it is given.
function Set-TestCommand {
    param([string]$Name, [scriptblock]$Body)
    if (-not $script:TestCommands) { $script:TestCommands = @{} }
    if (-not $script:TestCommands[$Name]) { $script:TestCommands[$Name] = (Get-Item -LiteralPath "function:$Name").ScriptBlock }
    # Of the module, as the function it replaces: the pages take the functions of HMAD only.
    Set-Item -LiteralPath "function:script:$Name" -Value $ExecutionContext.SessionState.Module.NewBoundScriptBlock($Body)
}

function Restore-TestCommand {
    if (-not $script:TestCommands) { return }
    foreach ($Name in @($script:TestCommands.Keys)) { Set-Item -LiteralPath "function:script:$Name" -Value $script:TestCommands[$Name] }
    $script:TestCommands = $null
}

# What the consoles read, here: the two commands that read a domain, its domain controllers, and its
# configuration, which says the folder of the audit log: one for each domain below $script:TestLogs.
function Set-TestDirectoryCommand {
    $script:TestAsked = [System.Collections.Generic.List[hashtable]]::new()
    $script:TestProblem = $null
    $script:TestLogs = '/logs'
    $Configuration = { param($Directory, $Share, $Path) if ("$Path" -like '*.psd1') { , [System.Text.Encoding]::UTF8.GetBytes("@{ Audit = @{ Path = '$script:TestLogs/$($Directory.DomainName)' } }") } }
    Set-TestCommand -Name 'Read-OADUCSysvolItem' -Body $Configuration
    Set-TestCommand -Name 'Read-PSGPOSysvolItem' -Body $Configuration
    Set-TestCommand -Name 'Get-OADUCDomainController' -Body { param($Directory) "dc1.$($Directory.DomainName)"; "dc2.$($Directory.DomainName)" }
    Set-TestCommand -Name 'Find-HMADDomainController' -Body { param($DomainName, [switch]$UseSsl, $Port) foreach ($Name in 'dc1', 'dc2') { [pscustomobject]@{ Name = "$Name.$DomainName"; IsPdcEmulator = $Name -eq 'dc1' } } }
    foreach ($Side in @{ Command = 'Get-OADUCDirectory'; New = 'New-TestMemoryDirectory' }, @{ Command = 'Get-PSGPODirectory'; New = 'New-TestGpoDirectory' }) {
        Set-TestCommand -Name $Side.Command -Body ([scriptblock]::Create(@"
            [CmdletBinding()]
            param([string]`$Server, [string]`$DomainName, [pscredential]`$Credential, [switch]`$UseSsl, [int]`$Port, [string]`$Path)
            `$script:TestAsked.Add((@{ Command = '$($Side.Command)' } + `$PSBoundParameters))
            if (`$script:TestProblem) { throw `$script:TestProblem }
            `$Name = if (`$DomainName) { `$DomainName } elseif (`$Server) { `$Server -replace '^[^.]+\.' } else { 'corp.contoso.com' }
            `$Directory = $($Side.New) -DomainName `$Name -Server `$(if (`$Server) { `$Server } else { "dc1.`$Name" })
            if (`$Credential) { `$Directory.Credential = `$Credential }
            `$Directory
"@))
    }
    Set-TestCommand -Name 'Connect-PSGPOPasswordPolicyStore' -Body {
        [CmdletBinding()]
        param([string]$Server, [string]$DomainName, [pscredential]$Credential, [switch]$UseSsl, [int]$Port)
        $Store = [GPOToolsLdapPasswordPolicyStore]::new((Get-PSGPODirectory @PSBoundParameters))
        $Store.Refresh()
        $Store
    }
    Set-TestCommand -Name 'Read-PSGPODomainPasswordPolicy' -Body {
        param($Store)
        $script:TestAsked.Add(@{ Command = 'Read-PSGPODomainPasswordPolicy'; Server = $Store.Server })
        $Sample = Import-PSGPOPasswordPolicyStore -Path (Join-Path $PSScriptRoot '..' '..' '..' 'HMAD' 'Samples' 'PasswordPolicy.sample.json')
        $Store.Policies.Clear()
        foreach ($Policy in $Sample.Policies) { $Store.Policies.Add($Policy) }
    }
}

# Connects the console of a bar as its user does: Change..., the names typed, Connect; waits for the
# end.
function Connect-TestConsole {
    param([hashtable]$Bar, [string]$DomainName, [string]$Server)
    if (-not $Bar.Ui.connectionPanel.IsVisible) { Invoke-Click $Bar.Ui.connectionChangeButton }
    $Bar.Ui.connectionDomainTextBox.Text = $DomainName
    Read-HMADConnectionServerList -Bar $Bar
    Invoke-UiLoop -Until { $Bar.Operation -and -not $Bar.Waiting -and $Bar.Ui.connectionMessageTextBlock.Text -notlike 'Looking for*' }
    if ($Server) {
        $Index = @($Bar.Servers).IndexOf($Server)
        if ($Index -ge 0) { $Bar.Ui.connectionServerComboBox.SelectedIndex = $Index + 1 }
        else {
            $Bar.Ui.connectionServerComboBox.SelectedIndex = @($Bar.Ui.connectionServerComboBox.ItemsSource).Count - 1
            $Bar.Ui.connectionServerTextBox.Text = $Server
        }
    } else { $Bar.Ui.connectionServerComboBox.SelectedIndex = 0 }
    Invoke-Click $Bar.Ui.connectionConnectButton
    Invoke-UiLoop -Until { -not $Bar.Connecting }
}
