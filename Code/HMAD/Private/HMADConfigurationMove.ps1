<#
    The configuration of the domain taken out of the folders of SYSVOL HMAD had until 1.0.0-preview4
    (Move-HMADConfiguration): what is to be done for a file, then the file moved.
#>

# The files: what each one is, in SYSVOL\<domain>.
$script:HMADFormerConfiguration = @(
    @{ Name = 'GroupPolicy.psd1'; Folder = 'PSGPOTools'; From = 'PSGPOTools\Configuration.psd1'; To = 'HMAD\GroupPolicy.psd1' }
    @{ Name = 'Directory.psd1'; Folder = 'OADUC'; From = 'OADUC\Configuration.psd1'; To = 'HMAD\Directory.psd1' }
)

# What is to be done for a file on the domain controller of $Directory: Result (the object of the
# command, its State as it is when nothing is done), Action (what to ask, empty when there is nothing
# to do), Bytes (of the former file) and Same (the new file has all they hold already).
function Get-HMADConfigurationMove {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)] [OADUCDirectory]$Directory,
        [Parameter(Mandatory)] [hashtable]$File,
        [switch]$Force
    )

    $inMemory = $Directory -isnot [OADUCLdapDirectory]
    $root = if ($inMemory) { "SYSVOL\$($Directory.DomainName)" } else { "\\$($Directory.Server)\SYSVOL\$($Directory.DomainName)" }
    $result = [pscustomobject]@{
        PSTypeName = 'HMAD.ConfigurationMove'; Name = $File.Name; Server = $(if (-not $inMemory) { $Directory.Server })
        From = "$root\$($File.From)"; To = "$root\$($File.To)"; State = 'None'; Message = ''
    }
    $plan = @{ File = $File; Result = $result; Action = ''; Bytes = $null; Same = $false }
    # A directory in memory has one configuration, and no folder.
    if ($inMemory) { return $plan }
    try {
        # A file that cannot be read is an error here, never a file that is not there.
        $plan.Bytes = Read-OADUCSysvolItem -Directory $Directory -Share 'SYSVOL' -Path "$($Directory.DomainName)\$($File.From)"
        $there = Read-OADUCSysvolItem -Directory $Directory -Share 'SYSVOL' -Path "$($Directory.DomainName)\$($File.To)"
    } catch {
        Set-HMADConfigurationMoveFailure -Result $result -ErrorRecord $_
        return $plan
    }
    # An empty file is as none: the former one is read then (LoadConfigurationFile).
    $exists = $null -ne $there -and $there.Length -gt 0
    if ($null -eq $plan.Bytes) {
        if ($exists) { $result.State = 'AlreadyThere' }
        return $plan
    }
    $plan.Same = Test-HMADSameByte -First $there -Second $plan.Bytes
    # The console of an administrator that was not updated makes an empty one again when it starts.
    $empty = $exists -and -not $plan.Same -and (Test-HMADEmptyConfiguration -Bytes $plan.Bytes)
    if ($empty) { $plan.Same = $true }
    if ($exists -and -not $plan.Same -and -not $Force) {
        $result.State = 'Conflict'
        $result.Message = 'The new file is there already, with another content: it is the one in use. Compare them, then delete the former one, or replace the new one with -Force.'
        return $plan
    }
    $result.State = 'Skipped'
    $plan.Action = if ($empty) { 'Delete this former file of the configuration, which holds no setting' }
        elseif ($plan.Same) { 'Delete this former file of the configuration, already in the folder HMAD' }
        elseif ($exists) { "Replace $($result.To), which has another content, with this former file of the configuration" }
        else { "Move this file of the configuration to $($result.To)" }
    $plan
}

# Does what Get-HMADConfigurationMove says, and its State.
function Invoke-HMADConfigurationMove {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)] [OADUCLdapDirectory]$Directory,
        [Parameter(Mandatory)] [hashtable]$Plan
    )

    $result = $Plan.Result
    $former = "$($Directory.DomainName)\$($Plan.File.From)"
    try {
        $Directory.AssertWritable()
        if (-not $Plan.Same) {
            Write-OADUCSysvolItem -Directory $Directory -Share 'SYSVOL' -Base $Directory.DomainName -Path $Plan.File.To -Bytes $Plan.Bytes
            $there = Read-OADUCSysvolItem -Directory $Directory -Share 'SYSVOL' -Path "$($Directory.DomainName)\$($Plan.File.To)"
            if (-not (Test-HMADSameByte -First $there -Second $Plan.Bytes)) { throw "$($result.To) is not what was written: the former file stays." }
        }
    } catch {
        Set-HMADConfigurationMoveFailure -Result $result -ErrorRecord $_
        return
    }
    $result.State = if ($Plan.Same) { 'AlreadyThere' } else { 'Moved' }
    try {
        # An older console may have saved it meanwhile.
        if (-not (Test-HMADSameByte -First (Read-OADUCSysvolItem -Directory $Directory -Share 'SYSVOL' -Path $former) -Second $Plan.Bytes)) { throw 'it changed meanwhile, compare it with the new one' }
        Remove-OADUCSysvolItem -Directory $Directory -Share 'SYSVOL' -Path $former
        try { $null = Remove-OADUCSysvolFolder -Directory $Directory -Share 'SYSVOL' -Path "$($Directory.DomainName)\$($Plan.File.Folder)" }
        catch { $result.Message = "The former folder is not deleted: $($_.Exception.GetBaseException().Message)" }
    } catch {
        $result.State = 'Copied'
        $result.Message = "The new file is there, the former one is not deleted: $($_.Exception.GetBaseException().Message)"
        Write-Warning "$($result.From) is not deleted: $($_.Exception.GetBaseException().Message)"
    }
    Write-OADUCAuditEntry -Directory $Directory -Action 'SaveConfiguration' -Target $result.To -Details ([ordered]@{ Removed = $false; MovedFrom = $result.From; State = $result.State })
}

# The file is not moved: said in its object and as an error, which does not stop the other file.
function Set-HMADConfigurationMoveFailure {
    [CmdletBinding()]
    param([Parameter(Mandatory)] [object]$Result, [Parameter(Mandatory)] [System.Management.Automation.ErrorRecord]$ErrorRecord)

    $Result.State = 'Failed'
    $Result.Message = $ErrorRecord.Exception.GetBaseException().Message
    Write-Error -Message "$($Result.From) is not moved: $($Result.Message)" -Category WriteError -TargetObject $Result.From
}

# A configuration without any setting. One that cannot be read is not empty.
function Test-HMADEmptyConfiguration {
    [CmdletBinding()]
    [OutputType([bool])]
    param([Parameter(Mandatory)] [AllowEmptyCollection()] [byte[]]$Bytes)

    if (-not $Bytes.Length) { return $true }
    try { (ConvertFrom-OADUCConfigurationByte -Bytes $Bytes -Name 'Configuration.psd1').Count -eq 0 } catch { $false }
}

# The same bytes; a file that is not there ($null) is the same as nothing.
function Test-HMADSameByte {
    [CmdletBinding()]
    [OutputType([bool])]
    param([AllowNull()] [AllowEmptyCollection()] [byte[]]$First, [AllowNull()] [AllowEmptyCollection()] [byte[]]$Second)

    if ($null -eq $First -or $null -eq $Second) { return $false }
    [System.Linq.Enumerable]::SequenceEqual($First, $Second)
}
