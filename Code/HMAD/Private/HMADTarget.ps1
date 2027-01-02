<#
    The domain controller a command of HMAD writes the files of the domain on (SYSVOL\<domain>\HMAD):
    the PDC emulator by default, or the one of -Server, whatever the one the directory was read from.
    Never another one by itself: one that does not answer is an error that says to give -Server.
#>

# The DNS name -Server gives: a text, or an object of Get-ADDomainController; '' when it is not given.
function Get-HMADTargetName {
    [CmdletBinding()]
    [OutputType([string])]
    param([AllowNull()] [object]$Server)

    $name = "$(if ($null -ne $Server -and $Server -isnot [string]) { $Server.HostName } else { $Server })".Trim().TrimEnd('.')
    if (-not $name) {
        if ($null -ne $Server -and "$Server") { throw '-Server takes the DNS name of a domain controller, or an object of Get-ADDomainController.' }
        return ''
    }
    $address = $null
    if ($name -notmatch '^[A-Za-z0-9]([A-Za-z0-9.-]*[A-Za-z0-9])?$' -or [ipaddress]::TryParse($name, [ref]$address)) { throw "'$name' is not the DNS name of a domain controller." }
    if ($Server -isnot [string] -and $Server.IsReadOnly -eq $true) { throw "$name is a read-only domain controller: nothing is written there." }
    $name
}

# The directory of a command given without -Directory: the domain of -Server, which may be one this
# computer is not in; else the domain of the computer.
function Get-HMADCommandDirectory {
    [CmdletBinding()]
    [OutputType([OADUCDirectory])]
    param([AllowNull()] [object]$Server)

    $name = Get-HMADTargetName -Server $Server
    if ($name) { Get-OADUCDirectory -Server $name } else { Get-OADUCDirectory }
}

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
    $name = Get-HMADTargetName -Server $Server
    if (-not $name) {
        # The PDC emulator is never a read-only domain controller.
        $name = $Directory.PdcEmulator
        if (-not $name) { throw "The PDC emulator of $($Directory.DomainName) is not known: give the domain controller with -Server." }
    } else {
        $domain = $Directory.DomainName
        if ($name -eq $domain) { throw "$name is the domain, not a domain controller: give the DNS name of one with -Server, or no -Server for the PDC emulator." }
        $known = @()
        try {
            $known = @($Directory.GetReplicationTopology().Servers | Where-Object { $_.IsDomainController -and $_.DnsHostName })
        } catch {
            Write-Verbose "The domain controllers of the forest are not read: $($_.Exception.GetBaseException().Message)"
        }
        # A short name is one of this domain: another domain of the forest can have the same.
        $short = -not $name.Contains('.')
        $full = if ($short) { "$name.$domain" } else { $name }
        $found = @($known | Where-Object DnsHostName -EQ $full)[0]
        # One whose name has another suffix than its domain: its account says the domain.
        $domainOf = { param($Each) if ($Each.Computer) { ConvertTo-OADUCDomainName -DistinguishedName $Each.Computer } }
        if (-not $found -and $short) { $found = @($known | Where-Object { $_.Name -eq $name -and (& $domainOf $_) -eq $domain })[0] }
        $name = if ($found) { $found.DnsHostName } else { $full }
        # What is written in the SYSVOL of another domain is read by no console of this one. The one the
        # directory was read from is of this domain, whatever its name, even when the forest does not say so.
        $of = if ($name -eq $Directory.Server) { $domain } else { & $domainOf $found }
        if ($of -and $of -ne $domain) { throw "$name is a domain controller of $($of.ToLowerInvariant()), not of ${domain}: nothing is done there." }
        if (-not $of -and $known.Count -and $name -notlike "*.$domain") { throw "$name is not a domain controller of ${domain}: nothing is done there." }
        if ($found.IsReadOnly) { throw "$name is a read-only domain controller: nothing is written there." }
    }
    if ($name -eq $Directory.Server) { return $Directory }
    $target = Copy-OADUCWorkerDirectory -Directory $Directory
    $target.Server = $name
    $target.Source = "domain controller $name"
    $target
}

# Forms.json as the domain controller of $Target has it ($null: it has none), read before anything is
# written. A domain controller that does not answer is said at once, without the wait of SMB, with
# what to do.
function Read-HMADTargetFormFile {
    [CmdletBinding()]
    [OutputType([byte[]])]
    param(
        # Of Get-HMADTargetDirectory
        [Parameter(Mandatory)] [OADUCDirectory]$Target,
        # The one it was made from
        [Parameter(Mandatory)] [OADUCDirectory]$Directory,
        # What is not done: 'Nothing is written.'
        [Parameter(Mandatory)] [string]$Consequence
    )

    $problem = $null
    # The one the directory was just read from answers.
    if (-not [object]::ReferenceEquals($Target, $Directory) -and -not (Select-HMADListeningServer -Name $Target.Server -Port 445)) { $problem = 'it does not answer on the port 445' }
    if (-not $problem) {
        try {
            $bytes = $Target.ReadFormFile()
            if ($null -ne $bytes) { , $bytes }
            return
        } catch {
            $problem = $_.Exception.GetBaseException().Message
        }
    }
    # On Linux, a directory read with a password reaches no SYSVOL, whichever the domain controller.
    $advice = if ($IsWindows -or -not $Target.Credential) { " Give another domain controller with -Server$(if ($Target.Server -ne $Directory.Server) { ", for example -Server $($Directory.Server)" })." }
    $role = if ($Target.Server -eq $Directory.PdcEmulator) { ", the PDC emulator of $($Directory.DomainName)," } else { '' }
    throw "The SYSVOL of $($Target.Server)$role cannot be read: $($problem.TrimEnd('.')). $Consequence$advice"
}

# After a change of Forms.json: SYSVOL has it on one domain controller. Nothing to say when it is the
# PDC emulator, which the consoles read, and the one the directory was read from.
function Write-HMADTargetReplication {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)] [OADUCDirectory]$Target,
        [Parameter(Mandatory)] [OADUCDirectory]$Directory
    )

    if ($Target -isnot [OADUCLdapDirectory]) { return }
    if ($Target.Server -eq $Directory.Server -and (-not $Directory.PdcEmulator -or $Target.Server -eq $Directory.PdcEmulator)) { return }
    Write-Warning "$($Target.GetFormPath()) is changed on $($Target.Server) only: a console connected to another domain controller uses it once SYSVOL is replicated (Samba does not replicate it by itself)."
}
