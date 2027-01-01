<#
    The domain controller a command of HMAD writes the files of the domain on (SYSVOL\<domain>\HMAD):
    the PDC emulator by default, or the one of -Server, whatever the one the directory was read from.
#>

# $Directory as read from the target: a copy whose Server is the one of -Server (a DNS name, or an
# object of Get-ADDomainController), else the PDC emulator; $Directory itself when it is in memory or
# was read from it. A read-only domain controller is refused: it takes no change.
function Get-HMADTargetDirectory {
    [CmdletBinding()]
    [OutputType([OADUCDirectory])]
    param(
        [Parameter(Mandatory)] [OADUCDirectory]$Directory,
        [AllowNull()] [object]$Server
    )

    if ($Directory -isnot [OADUCLdapDirectory]) { return $Directory }
    $name = "$(if ($null -ne $Server -and $Server -isnot [string]) { $Server.HostName } else { $Server })".Trim().TrimEnd('.')
    if (-not $name) {
        if ($null -ne $Server -and "$Server") { throw '-Server takes the DNS name of a domain controller, or an object of Get-ADDomainController.' }
        # The PDC emulator is never a read-only domain controller.
        $name = $Directory.PdcEmulator
        if (-not $name) { throw "The PDC emulator of $($Directory.DomainName) is not known: give the domain controller with -Server." }
    } else {
        $address = $null
        if ($name -notmatch '^[A-Za-z0-9]([A-Za-z0-9.-]*[A-Za-z0-9])?$' -or [ipaddress]::TryParse($name, [ref]$address)) { throw "'$name' is not the DNS name of a domain controller." }
        $readOnly = $Server -isnot [string] -and $Server.IsReadOnly -eq $true
        try {
            $found = @($Directory.GetReplicationTopology().Servers | Where-Object { $_.IsDomainController -and ($_.DnsHostName -eq $name -or ($_.Name -eq $name -and $_.DnsHostName -like "*.$($Directory.DomainName)")) })[0]
            if ($found) {
                $name = $found.DnsHostName
                $readOnly = $readOnly -or $found.IsReadOnly
            }
        } catch {
            Write-Verbose "The domain controllers of the forest are not read: $($_.Exception.GetBaseException().Message)"
        }
        if ($readOnly) { throw "$name is a read-only domain controller: nothing is written there." }
        if (-not $name.Contains('.')) { $name = "$name.$($Directory.DomainName)" }
    }
    if ($name -eq $Directory.Server) { return $Directory }
    $target = Copy-OADUCWorkerDirectory -Directory $Directory
    $target.Server = $name
    $target.Source = "domain controller $name"
    $target
}
