<#
    The properties of the objects of Classes/HMADGroupPolicy.ps1 a script sets, or that are read when
    they are asked for, and what the console shows of them (the list of Get-GPO of Microsoft, with no
    format file). Declared once, when the module is loaded.

    PowerShell runs these scripts in the scope of the caller, not in the module: they call the methods
    of the object only, never a private function.

    They are made again from their text, out of the module: PowerShell keeps the types of a runspace
    in its caches once it is closed, and a block of the module would keep with them all the copy of
    HMAD that a worker imports (New-PSGPOWindowWorker), some 15 MB for each console closed.
#>

# In a scope of its own: no variable nor function left in the module.
& {
    function Add-ScriptProperty {
        param([string]$TypeName, [hashtable]$Property)
        $blocks = @{}
        foreach ($name in 'Value', 'SecondValue') { if ($Property[$name]) { $blocks[$name] = [scriptblock]::Create("$($Property[$name])") } }
        Update-TypeData -Force -TypeName $TypeName -MemberType ScriptProperty -MemberName $Property.MemberName @blocks
    }

    Update-TypeData -Force -TypeName HMADGpo -DefaultDisplayPropertySet 'DisplayName', 'DomainName', 'Owner', 'Id', 'GpoStatus', 'Description',
        'CreationTime', 'ModificationTime', 'UserVersion', 'ComputerVersion', 'WmiFilter' -DefaultKeyPropertySet Id -DefaultDisplayProperty DisplayName

    foreach ($property in @(
            @{ MemberName = 'DisplayName'; Value = { $this.Source.DisplayName }; SecondValue = { $this.Rename("$($args[0])") } }
            # The name the domain has: written as the domain, not as the server that answers
            @{ MemberName = 'DomainName'; Value = { $this.Directory.DomainName } }
            @{ MemberName = 'Path'; Value = { $this.Source.DistinguishedName } }
            @{ MemberName = 'Owner'; Value = { $this.Detail.GetContainer($this.Source).Owner } }
            @{ MemberName = 'CreationTime'; Value = { $this.Detail.GetContainer($this.Source).Created } }
            @{ MemberName = 'ModificationTime'; Value = { if ($this.Source.Modified) { $this.Source.Modified.ToLocalTime() } } }
            @{
                MemberName = 'Description'
                Value = { $this.GetDescription() }
                SecondValue = { $this.SetDescription("$($args[0])") }
            }
            @{
                MemberName = 'GpoStatus'
                Value = { $this.GetGpoStatus() }
                SecondValue = { $this.SetGpoStatus($args[0]) }
            }
            @{
                MemberName = 'WmiFilter'
                Value = { $this.GetWmiFilter() }
                SecondValue = { $this.SetWmiFilter($args[0]) }
            }
            # What the list of Get-GPO shows of its configurations
            @{ MemberName = 'UserVersion'; Value = { "$($this.User)" } }
            @{ MemberName = 'ComputerVersion'; Value = { "$($this.Computer)" } }
        )) {
        Add-ScriptProperty -TypeName HMADGpo -Property $property
    }

    foreach ($property in @(
            @{ MemberName = 'DSVersion'; Value = { $this.GetDSVersion() } }
            @{ MemberName = 'SysvolVersion'; Value = { $this.GetSysvolVersion() } }
            @{ MemberName = 'Enabled'; Value = { $this.GetEnabled() }; SecondValue = { $this.SetEnabled([System.Management.Automation.LanguagePrimitives]::IsTrue($args[0])) } }
        )) {
        Add-ScriptProperty -TypeName HMADGpoConfiguration -Property $property
    }

    foreach ($property in @(
            @{ MemberName = 'Owner'; Value = { $this.GetFolder().Owner } }
            @{ MemberName = 'CreationTime'; Value = { $this.GetFolder().Created } }
            @{ MemberName = 'ModificationTime'; Value = { $this.GetFolder().Modified } }
        )) {
        Add-ScriptProperty -TypeName HMADStarterGpo -Property $property
    }
    Update-TypeData -Force -TypeName HMADStarterGpo -DefaultDisplayPropertySet 'DisplayName', 'Id', 'Owner', 'CreationTime', 'ModificationTime', 'UserVersion', 'ComputerVersion',
        'StarterGpoVersion', 'StarterGpoType', 'Author', 'Description'
    Update-TypeData -Force -TypeName HMADGpoBackup -DefaultDisplayPropertySet 'DisplayName', 'GpoId', 'Id', 'BackupDirectory', 'CreationTime', 'DomainName', 'Comment'

    foreach ($property in @(
            @{ MemberName = 'Enabled'; Value = { $this.GetEnabled() }; SecondValue = { $this.SetEnabled([System.Management.Automation.LanguagePrimitives]::IsTrue($args[0])) } }
            @{ MemberName = 'Enforced'; Value = { $this.GetEnforced() }; SecondValue = { $this.SetEnforced([System.Management.Automation.LanguagePrimitives]::IsTrue($args[0])) } }
        )) {
        Add-ScriptProperty -TypeName HMADGpoLink -Property $property
    }
    Update-TypeData -Force -TypeName HMADGpoLink -DefaultDisplayPropertySet 'GpoId', 'DisplayName', 'Enabled', 'Enforced', 'Target', 'Order'
    Add-ScriptProperty -TypeName HMADSom -Property @{
        MemberName = 'GpoInheritanceBlocked'; Value = { $this.GetBlocked() }; SecondValue = { $this.SetBlocked([System.Management.Automation.LanguagePrimitives]::IsTrue($args[0])) }
    }
    Update-TypeData -Force -TypeName HMADSom -DefaultDisplayPropertySet 'Name', 'ContainerType', 'Path', 'GpoInheritanceBlocked', 'GpoLinks', 'InheritedGpoLinks'

    # What Get-GPPermission shows: the type of the trustee, in no property of its own
    Add-ScriptProperty -TypeName HMADGpoPermission -Property @{ MemberName = 'TrusteeType'; Value = { $this.Trustee.SidType } }
    Update-TypeData -Force -TypeName HMADGpoPermission -DefaultDisplayPropertySet 'Trustee', 'TrusteeType', 'Permission', 'Inherited'

    # Not the Uid of the item, which Remove-GPPrefRegistryValue uses
    Update-TypeData -Force -TypeName HMADPreferenceRegistrySetting -DefaultDisplayPropertySet 'KeyPath', 'FullKeyPath', 'Hive', 'Action', 'Order', 'DisabledDirectly',
        'DisabledByAncestor', 'Value', 'Type', 'ValueName', 'HasValue'
}

# The status of a GPO from the flags of its container (1: user settings disabled, 2: computer
# settings disabled).
function ConvertTo-HMADGpoStatus {
    [CmdletBinding()]
    [OutputType([HMADGpoStatus])]
    param([int]$Flags)

    switch ($Flags -band 3) {
        0 { [HMADGpoStatus]::AllSettingsEnabled }
        1 { [HMADGpoStatus]::UserSettingsDisabled }
        2 { [HMADGpoStatus]::ComputerSettingsDisabled }
        3 { [HMADGpoStatus]::AllSettingsDisabled }
    }
}

# The flags of a status: its name, its number, or the value of Microsoft's own enumeration.
function ConvertFrom-HMADGpoStatus {
    [CmdletBinding()]
    [OutputType([int])]
    param([Parameter(Mandatory)] [AllowNull()] $Status)

    $value = "$Status" -as [HMADGpoStatus]
    if ($null -eq $value -or -not [enum]::IsDefined([HMADGpoStatus], $value)) {
        throw "Unknown GPO status '$Status': $([enum]::GetNames([HMADGpoStatus]) -join ', ')."
    }
    switch ($value) {
        AllSettingsEnabled { 0 }
        UserSettingsDisabled { 1 }
        ComputerSettingsDisabled { 2 }
        AllSettingsDisabled { 3 }
    }
}

# Links a GPO to a WMI filter: $null for none, a filter of a GPO (Get-GPO), of Get-PSGPOWmiFilter, or
# its name.
function Set-HMADGpoWmiFilter {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)] [GPOToolsDirectory]$Directory,
        [Parameter(Mandatory)] [GPOToolsGpo]$Gpo,
        [AllowNull()] $Filter
    )

    if ($null -eq $Filter -or "$Filter" -eq '') { $Directory.SetWmiFilter($Gpo, $null); return }
    # By its Id: the filter may come from an earlier reading of the domain.
    $wanted = if ($Filter -is [HMADWmiFilter]) { "$($Filter.Source.Id)" } elseif ($Filter -is [GPOToolsWmiFilter]) { "$($Filter.Id)" } else { "$Filter" }
    $found = $Directory.FindWmiFilter($wanted)
    if (-not $found) { throw "The WMI filter '$Filter' is not in the domain $($Directory.DomainName)." }
    $Directory.SetWmiFilter($Gpo, $found)
}
