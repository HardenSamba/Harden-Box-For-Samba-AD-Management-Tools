<#
    The recommendation of Repair-OADUCDnsPartition when HMAD opens (Start-HMADWindow): the
    partitions of the DNS of a domain made by Samba have no domain of reference, and a domain
    controller of Windows refuses new names there. HMAD writes nothing by itself: the window says it
    in a banner, with the command to run, to an account that may write the setting.
#>

# What the check found, by domain, for the window made again in another language, and the domains
# whose recommendation was closed since Start-HMAD.
$script:HMADDnsPartitionAdvice = @{}
$script:HMADDnsPartitionLater = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)

# The command to recommend for the domain of the window, or nothing: the setting is there, the
# account may not write it, or it was asked not to recommend it again. Plain values, not the objects
# of the directory: it runs in the worker of the window. Throws when the domain cannot be read.
function Get-HMADDnsPartitionAdvice {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        # Server, DomainName, Credential, UseSsl: those of Start-HMAD.
        [hashtable]$DomainParameters = @{}
    )

    $directory = Get-OADUCDirectory @DomainParameters -ErrorAction Stop
    if (@((Get-PSGPOUserSetting).DnsPartitionDeclined) -contains $directory.DomainName) { return }
    $missing = @($directory.ReadDnsPartitions() | Where-Object { -not $_.ReferenceDomain })
    # An account that may not write it has nothing to do about it.
    if (-not $missing.Count -or @($missing | Where-Object { -not $_.CanWrite }).Count) { return }
    $command = 'Repair-OADUCDnsPartition'
    # A domain found by its name: the domain controller it was read from, which the command takes.
    $server = if ($DomainParameters.Server) { $DomainParameters.Server } elseif ($DomainParameters.DomainName) { $directory.Server }
    if ($server) { $command += " -Server $server" }
    if ($DomainParameters.UseSsl) { $command += ' -UseSsl' }
    if ($DomainParameters.Credential) { $command += ' -Credential (Get-Credential)' }
    @{
        DomainName = $directory.DomainName
        Partitions = @($missing | ForEach-Object { ($_.Name -split ',')[0] -replace '^DC=' })
        Command    = $command
    }
}

# The recommendation of a domain is never made again.
function Set-HMADDnsPartitionDeclined {
    [CmdletBinding(SupportsShouldProcess)]
    param([Parameter(Mandatory)] [string]$DomainName)

    if (-not $PSCmdlet.ShouldProcess($DomainName, 'Do not recommend the repair of the DNS partitions')) { return }
    $declined = @(@((Get-PSGPOUserSetting).DnsPartitionDeclined) + $DomainName | Where-Object { $_ } | Sort-Object -Unique)
    Set-PSGPOUserSetting -Values @{ DnsPartitionDeclined = $declined } -Confirm:$false
}
