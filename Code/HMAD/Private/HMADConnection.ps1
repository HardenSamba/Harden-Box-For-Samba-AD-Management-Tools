<#
    How a console reads its domain again, or another one: with the account, LDAPS and the port it was
    opened with. Nothing is read here.
#>

# The parameters of Get-OADUCDirectory or Get-PSGPODirectory for a console that has $Directory, or that
# was opened with $DomainParameters when it has none (the sample directory, a first read that failed):
# - -DomainName: this domain, on its PDC emulator;
# - -Server: this domain controller; with -DomainName too, the domain read must be this one;
# - neither: the same domain controller as now, or as it was opened (F5).
function Get-HMADConnectionParameter {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        # A directory of either side of HMAD
        [AllowNull()] [object]$Directory,
        # Server, DomainName, Credential, UseSsl, Port: those the console was opened with
        [AllowNull()] [hashtable]$DomainParameters,
        [string]$Server,
        [string]$DomainName
    )

    $read = @{}
    if ($Directory -is [OADUCLdapDirectory] -or $Directory -is [GPOToolsLdapDirectory]) {
        $read.Server = $Directory.Server
        if ($Directory.Credential) { $read.Credential = $Directory.Credential }
        if ($Directory.UseSsl) { $read.UseSsl = $true }
        if ($Directory.Port) { $read.Port = $Directory.Port }
    } elseif ($DomainParameters) {
        foreach ($name in 'Server', 'DomainName', 'Credential', 'UseSsl', 'Port') { if ($DomainParameters[$name]) { $read[$name] = $DomainParameters[$name] } }
    }
    if ($Server -or $DomainName) {
        $read.Remove('Server')
        $read.Remove('DomainName')
        if ($Server) { $read.Server = $Server }
        if ($DomainName) { $read.DomainName = $DomainName }
    }
    $read
}

# The domain the parameters of a console name, for its title and for what is kept by domain: the one
# given by its name, else the domain controller, else the domain of the computer ('' when there is none).
function Get-HMADConnectionName {
    [CmdletBinding()]
    [OutputType([string])]
    param([AllowNull()] [hashtable]$DomainParameters)

    if ($DomainParameters -and $DomainParameters.DomainName) { return "$($DomainParameters.DomainName)".Trim().TrimEnd('.') }
    if ($DomainParameters -and $DomainParameters.Server) { return "$($DomainParameters.Server)" }
    "$((Get-PSGPOPlatform).DomainName)"
}

# Puts the configuration of the domain of a directory in use (the page shown, of either side), for the
# code that has no directory; nothing is read when it was already.
function Use-HMADDirectoryConfiguration {
    [CmdletBinding()]
    param([AllowNull()] [object]$Directory)

    if ($Directory -is [OADUCDirectory]) { Use-OADUCDomainConfiguration -Directory $Directory }
    elseif ($Directory -is [GPOToolsDirectory]) { Use-PSGPODomainConfiguration -Directory $Directory }
}
