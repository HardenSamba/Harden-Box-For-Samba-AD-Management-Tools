Function Set-GPPrefRegistryValue {
    <#
    .SYNOPSIS
        Adds a Registry preference item to a GPO.
    .DESCRIPTION
        Same name, parameters and output (the GPO) as Set-GPPrefRegistryValue of the GroupPolicy module of
        Microsoft. As with it, an item is always added, and the ones the GPO has are not changed: remove
        them first with Remove-GPPrefRegistryValue. For a value, -ValueName, -Type and -Value; for the key
        itself, none of them. The version of the GPO and its client-side extensions are updated.

        What differs: -Type and -Value may be left out with -Action Delete.
    .PARAMETER Guid
        GUID of the GPO, with or without braces.
    .PARAMETER Name
        Exact display name of the GPO, whatever its case.
    .PARAMETER Context
        Computer or User: the configuration of the GPO. Each one may have keys of any hive.
    .PARAMETER Key
        The registry key, of any hive: HKLM\..., HKCU\..., HKCR\..., HKU\..., HKCC\... or their long names.
    .PARAMETER ValueName
        The value; '' or (default) for the default value of the key. Without it, the item is about the key.
    .PARAMETER Value
        The data: a text, a number, an array of texts for MultiString, bytes for Binary.
    .PARAMETER Type
        String, ExpandString, Binary, DWord, MultiString or QWord. Unknown and None are refused.
    .PARAMETER Action
        Create, Replace, Update or Delete.
    .PARAMETER Order
        Place among the Registry items of the configuration, which apply in this order; the last one by
        default, or when it is beyond.
    .PARAMETER Disable
        The item is added disabled: the clients leave it out.
    .PARAMETER Domain
        DNS name of the domain; the one of the computer by default.
    .PARAMETER Server
        Domain controller to work on; the PDC emulator of the domain by default.
    .EXAMPLE
        Set-GPPrefRegistryValue -Name 'Workstations' -Context Computer -Action Update -Key 'HKLM\Software\Contoso' -ValueName Mode -Type DWord -Value 2
    .EXAMPLE
        Get-GPPrefRegistryValue -Name 'Workstations' -Context Computer -Key 'HKLM\Software\Contoso' | Set-GPPrefRegistryValue -Name 'Laptops' -Context Computer -ErrorAction SilentlyContinue

        Copies the items of a key to another GPO; its subkeys, which are not items, give an error each.
    .LINK
        https://github.com/HardenSamba/Harden-Box-For-Samba-AD-Management-Tools/blob/master/docs/en/reference/commands/set-gpprefregistryvalue.md
    .LINK
        Get-PSGPOPolicyRuleSet
    #>
    [CmdletBinding(DefaultParameterSetName = 'ByGUID', SupportsShouldProcess)]
    [OutputType('HMADGpo')]
    param(
        [Parameter(ParameterSetName = 'ByGUID', Mandatory, ValueFromPipelineByPropertyName)]
        [Alias('Id')]
        [guid]$Guid,

        # Not Mandatory: with two mandatory sets, PowerShell refuses a name given by the pipeline.
        [Parameter(ParameterSetName = 'ByName', Position = 0, ValueFromPipeline)]
        [Alias('DisplayName')]
        [ValidateNotNullOrEmpty()]
        [string]$Name,

        [Parameter(Mandatory)]
        [ValidateSet('User', 'Computer')]
        [string]$Context,

        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [Alias('FullKeyPath')]
        [ValidateNotNullOrEmpty()]
        [string]$Key,

        [Parameter(ValueFromPipelineByPropertyName)]
        [AllowEmptyString()]
        [string]$ValueName,

        [Parameter(ValueFromPipelineByPropertyName)]
        [AllowNull()]
        [psobject]$Value,

        [Parameter(ValueFromPipelineByPropertyName)]
        [Microsoft.Win32.RegistryValueKind]$Type,

        [Parameter(Mandatory, ValueFromPipelineByPropertyName)]
        [ValidateSet('Create', 'Replace', 'Update', 'Delete')]
        [string]$Action,

        [Parameter(ValueFromPipelineByPropertyName)]
        [ValidateRange(1, [int]::MaxValue)]
        [int]$Order,

        [switch]$Disable,

        [Parameter(ValueFromPipelineByPropertyName)]
        [Alias('DomainName')]
        [string]$Domain,

        [Alias('DC')]
        [string]$Server
    )

    begin {
        Use-HMADGpoCallerPreference -Cmdlet $PSCmdlet
        $given = @($PSBoundParameters.Keys)
    }
    process {
        $directory = Resolve-HMADGpoDirectory -Cmdlet $PSCmdlet -Domain $Domain -Server $Server
        $gpo = Resolve-HMADGpo -Cmdlet $PSCmdlet -Directory $directory -Guid $PSBoundParameters['Guid'] -Name $Name
        if (-not $gpo) { return }
        $target = if (Test-HMADParameterGiven -Cmdlet $PSCmdlet -Given $given -InputObject $_ -Name ValueName) { ConvertTo-HMADRegistryValueName -Name $ValueName }
        $hasValue = Test-HMADParameterGiven -Cmdlet $PSCmdlet -Given $given -InputObject $_ -Name Value
        $hasType = Test-HMADParameterGiven -Cmdlet $PSCmdlet -Given $given -InputObject $_ -Name Type
        try {
            if ($null -eq $target -and ($hasValue -or $hasType)) { throw "Give -ValueName with -Value and -Type ('' for the default value of the key)." }
            if ($null -ne $target -and $Action -ne 'Delete' -and -not ($hasValue -and $hasType)) { throw "Give -Type and -Value with -ValueName." }
            $path = ConvertTo-HMADRegistryKey -Key $Key
            # Its type and its data, before the user is asked.
            if ($hasType -and $hasValue) { $null = ConvertTo-HMADRegistryData -Value $Value -Type $Type }
        } catch {
            $PSCmdlet.WriteError((New-HMADGpoError -Message $_.Exception.Message -Id 'GpoRegistryValueNotValid' -Category InvalidArgument -Target $Key))
            return
        }
        # An item given by the pipeline that is disabled stays so, unless -Disable:$false says otherwise.
        $piped = Get-HMADPipedRegistrySetting -Cmdlet $PSCmdlet -InputObject $_ -TypeName HMADPreferenceRegistrySetting
        $disabled = if ($PSBoundParameters.ContainsKey('Disable')) { [bool]$Disable } else { [bool]($piped -and $piped.DisabledDirectly) }
        $what = "Add the Registry preference item $($Action.Substring(0, 1).ToUpperInvariant() + $Action.Substring(1).ToLowerInvariant()) $($path.FullKeyPath)$(if ($null -ne $target) { ": $(if ($target) { $target } else { '(default)' })" }) to its $($Context.ToLowerInvariant()) configuration$(if ($disabled) { ', disabled' })"
        if (-not $PSCmdlet.ShouldProcess("GPO '$($gpo.DisplayName)' of $($directory.DomainName)", $what)) { return }
        try {
            $read = Read-HMADGpoPrefRegistry -Directory $directory -Gpo $gpo -Context $Context -Create
            $item = @{ Preference = $read; Key = $path; ValueName = $target; Action = $Action; Order = $Order; Disabled = $disabled }
            if ($hasType -and $hasValue) { $item.Type = $Type; $item.Value = $Value }
            Add-HMADPrefRegistryItem @item
            Write-HMADGpoPrefRegistry -Directory $directory -Gpo $gpo -Preference $read
        } catch {
            $PSCmdlet.WriteError((ConvertTo-HMADGpoError -ErrorRecord $_ -Id 'SetGpoPrefRegistryValueFailed' -Target $gpo.DisplayName))
            return
        }
        ConvertTo-HMADGpo -Directory $directory -Gpo $gpo
    }
}
