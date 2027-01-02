<#
    Finds the domain controllers of a domain from its DNS name (-DomainName), the same way on
    Windows and on Linux.

    Windows locates a domain controller by itself, libldap does not: it connects to the addresses of
    the name, and Kerberos then asks a ticket for ldap/<domain>, which no domain controller has. So
    HMAD asks the DNS servers of the computer for the records every domain controller registers,
    _ldap._tcp.dc._msdcs.<domain>, and connects to one of them by its full name. .NET resolves names
    to addresses only: the few lines of DNS needed for a SRV record are here. No program is run.

    1. Find-HMADDomainController: the names, the PDC emulator first (_ldap._tcp.pdc._msdcs.<domain>),
       then by priority and weight. Without such a record, the domain controller that answers at the
       address of the domain says its name.
    2. Select-HMADListeningServer: the first one that answers on the port of LDAP.
    3. Resolve-HMADDomainServer: both, or an error that says what to do.

    What a DNS server says is not trusted: an answer counts only with the number and the question of
    the query, from the server asked, and whatever it holds ends the reading, never the session. The
    domain read is checked against the one asked afterwards (Assert-HMADDomainName).
#>

# How long the DNS servers, then the domain controllers, have to answer.
$script:HMADLocatorTimeout = 2500

# A name as it is used, without spaces nor its last dot; an error for what is not a DNS name.
function Resolve-HMADDnsName {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)] [AllowEmptyString()] [string]$Name,
        # What the name is, for the error.
        [ValidateSet('domain', 'domain controller')] [string]$Kind = 'domain'
    )

    $text = $Name.Trim()
    if ($text.EndsWith('.')) { $text = $text.Substring(0, $text.Length - 1) }
    $address = $null
    # An address, with or without the brackets of a URL.
    if ([ipaddress]::TryParse($text.Trim('[', ']'), [ref]$address)) {
        if ($Kind -eq 'domain') { throw (Get-PSGPOText "'{0}' is an address: give the DNS name of the domain (corp.contoso.com), which Kerberos and the certificates need." $text) }
        throw (Get-PSGPOText "'{0}' is an address: give the DNS name of the domain controller (dc1.corp.contoso.com), which Kerberos and the certificates need." $text)
    }
    if ($text.Length -gt 253 -or $text -notmatch '^[A-Za-z0-9_](?:[A-Za-z0-9_-]{0,61}[A-Za-z0-9_])?(?:\.[A-Za-z0-9_](?:[A-Za-z0-9_-]{0,61}[A-Za-z0-9_])?)*\z') {
        if ($Kind -eq 'domain') { throw (Get-PSGPOText "'{0}' is not the DNS name of a domain (corp.contoso.com)." $text) }
        throw (Get-PSGPOText "'{0}' is not the DNS name of a domain controller (dc1.corp.contoso.com)." $text)
    }
    $text
}

# The end of an error: a domain controller can be given by its name. With -Server, or in the bar of the
# connection (-InBar), which has a choice for it and puts this text in place of the other.
function Get-HMADServerAdvice {
    [CmdletBinding()]
    [OutputType([string])]
    param([switch]$InBar)

    if ($InBar) { return Get-PSGPOText "To use a domain controller you know, choose '{0}'." (Get-PSGPOText 'Another one, by its name') }
    Get-PSGPOText 'To use a domain controller you know, give it with -Server.'
}

# The DNS servers of the computer: those of its network interfaces on Windows, of resolv.conf elsewhere.
function Get-HMADDnsServer {
    [CmdletBinding()]
    [OutputType([System.Net.IPEndPoint])]
    param([string]$Path = '/etc/resolv.conf')

    $addresses = [System.Collections.Generic.List[ipaddress]]::new()
    if (-not $IsWindows -and (Test-Path -LiteralPath $Path)) {
        foreach ($line in Get-Content -LiteralPath $Path) {
            $address = $null
            if ($line -match '^\s*nameserver\s+(\S+)' -and [ipaddress]::TryParse($Matches[1], [ref]$address)) { $addresses.Add($address) }
        }
    }
    if (-not $addresses.Count) {
        foreach ($interface in [System.Net.NetworkInformation.NetworkInterface]::GetAllNetworkInterfaces()) {
            if ($interface.NetworkInterfaceType -eq 'Loopback' -or $interface.OperationalStatus -notin 'Up', 'Unknown') { continue }
            foreach ($address in $interface.GetIPProperties().DnsAddresses) { $addresses.Add($address) }
        }
    }
    # fec0:0:0:ffff::1 to 3: what Windows shows for an interface that has none.
    foreach ($address in @($addresses | Select-Object -Unique)) { if (-not $address.IsIPv6SiteLocal) { [System.Net.IPEndPoint]::new($address, 53) } }
}

# The bytes of a query for the records $Type (33: SRV) of a name.
function ConvertTo-HMADDnsQuery {
    [CmdletBinding()]
    [OutputType([byte[]])]
    param(
        [Parameter(Mandatory)] [int]$Id,
        [Parameter(Mandatory)] [string]$Name,
        [int]$Type = 33
    )

    $bytes = [System.Collections.Generic.List[byte]]::new()
    # The number, a standard query with recursion, one question.
    $bytes.AddRange([byte[]]@(($Id -shr 8), ($Id -band 0xFF), 1, 0, 0, 1, 0, 0, 0, 0, 0, 0))
    foreach ($label in $Name.Split('.')) {
        $bytes.Add([byte]$label.Length)
        $bytes.AddRange([System.Text.Encoding]::ASCII.GetBytes($label))
    }
    $bytes.AddRange([byte[]]@(0, ($Type -shr 8), ($Type -band 0xFF), 0, 1))
    , $bytes.ToArray()
}

# A name of a message, from $Offset: Name, and Next, the offset after it. A name may end with a
# pointer to an earlier one: each pointer must go further back than the last, or it would never end.
function Read-HMADDnsName {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)] [byte[]]$Bytes,
        [Parameter(Mandatory)] [int]$Offset
    )

    $labels = [System.Collections.Generic.List[string]]::new()
    $next = -1
    $limit = $Offset
    $length = 0
    while ($true) {
        if ($Offset -ge $Bytes.Length) { throw 'a name goes past the end of the answer.' }
        $size = [int]$Bytes[$Offset]
        if (($size -band 0xC0) -eq 0xC0) {
            if ($Offset + 1 -ge $Bytes.Length) { throw 'a name goes past the end of the answer.' }
            if ($next -lt 0) { $next = $Offset + 2 }
            $Offset = (($size -band 0x3F) -shl 8) -bor $Bytes[$Offset + 1]
            if ($Offset -ge $limit) { throw 'a name of the answer refers to itself.' }
            $limit = $Offset
            continue
        }
        if ($size -band 0xC0) { throw 'a name of the answer has an unknown kind of label.' }
        if ($size -eq 0) { if ($next -lt 0) { $next = $Offset + 1 }; break }
        if ($Offset + 1 + $size -gt $Bytes.Length) { throw 'a name goes past the end of the answer.' }
        $length += $size + 1
        if ($length -gt 254) { throw 'a name of the answer is too long.' }
        $labels.Add([System.Text.Encoding]::ASCII.GetString($Bytes, $Offset + 1, $size))
        $Offset += $size + 1
    }
    @{ Name = $labels -join '.'; Next = $next }
}

# The answer to a query: Code (0: done, 3: there is no such name), Truncated, and Records, the SRV
# records of the name (Name, Port, Priority, Weight). $null for a message that is not the answer to this
# query; an error for an answer that cannot be read.
function Read-HMADDnsAnswer {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)] [AllowEmptyCollection()] [byte[]]$Bytes,
        [Parameter(Mandatory)] [int]$Id,
        [Parameter(Mandatory)] [string]$Name,
        [int]$Type = 33
    )

    if ($Bytes.Length -lt 12) { return }
    $number = { param([int]$At) if ($At + 1 -ge $Bytes.Length) { throw 'the answer is cut.' }; ([int]$Bytes[$At] -shl 8) -bor $Bytes[$At + 1] }
    # The same number, an answer (not a query), to one question, which is ours.
    if ((& $number 0) -ne $Id -or -not ($Bytes[2] -band 0x80) -or (& $number 4) -ne 1) { return }
    try { $question = Read-HMADDnsName -Bytes $Bytes -Offset 12 } catch { return }
    if ($question.Name -ne $Name -or $question.Next + 4 -gt $Bytes.Length -or (& $number $question.Next) -ne $Type) { return }

    $answer = @{ Code = $Bytes[3] -band 0x0F; Truncated = [bool]($Bytes[2] -band 0x02); Records = @() }
    $records = [System.Collections.Generic.List[object]]::new()
    # The name asked, and those it is an alias of.
    $names = [System.Collections.Generic.HashSet[string]]::new([string[]]@($Name), [System.StringComparer]::OrdinalIgnoreCase)
    $offset = $question.Next + 4
    try {
        for ($i = & $number 6; $i -gt 0; $i--) {
            $owner = Read-HMADDnsName -Bytes $Bytes -Offset $offset
            $kind = & $number $owner.Next
            $size = & $number ($owner.Next + 8)
            $data = $owner.Next + 10
            $offset = $data + $size
            if ($offset -gt $Bytes.Length) { throw 'a record goes past the end of the answer.' }
            if (-not $names.Contains($owner.Name)) { continue }
            if ($kind -eq 5) { [void]$names.Add((Read-HMADDnsName -Bytes $Bytes -Offset $data).Name); continue }
            if ($kind -ne $Type -or $kind -ne 33) { continue }
            if ($size -lt 7) { throw 'a SRV record is cut.' }
            $target = (Read-HMADDnsName -Bytes $Bytes -Offset ($data + 6)).Name
            # "." says that there is no such service; what is not the name of a computer is left out.
            try { $target = Resolve-HMADDnsName -Name $target -Kind 'domain controller' } catch { Write-Verbose "A SRV record of $Name is left out: $($_.Exception.Message)"; continue }
            $records.Add([pscustomobject]@{ Name = $target; Port = & $number ($data + 4); Priority = & $number $data; Weight = & $number ($data + 2) })
        }
    } catch {
        # A truncated answer ends anywhere: what comes before is kept, for a server that refuses TCP.
        if (-not $answer.Truncated) { throw }
    }
    $answer.Records = $records.ToArray()
    $answer
}

# A UDP socket to a DNS server, from a port taken at random: with the number of the query, what another
# computer would have to guess to answer in its place. Connected: only the server asked is heard.
function New-HMADDnsSocket {
    [CmdletBinding()]
    [OutputType([System.Net.Sockets.Socket])]
    param([Parameter(Mandatory)] [System.Net.IPEndPoint]$EndPoint)

    $any = if ($EndPoint.AddressFamily -eq 'InterNetworkV6') { [ipaddress]::IPv6Any } else { [ipaddress]::Any }
    $socket = [System.Net.Sockets.Socket]::new($EndPoint.AddressFamily, [System.Net.Sockets.SocketType]::Dgram, [System.Net.Sockets.ProtocolType]::Udp)
    try {
        for ($try = 0; -not $socket.IsBound; $try++) {
            # Ports in use, or reserved by the system: the one it gives after a few tries.
            $port = if ($try -lt 5) { [System.Security.Cryptography.RandomNumberGenerator]::GetInt32(49152, 65536) } else { 0 }
            try { $socket.Bind([System.Net.IPEndPoint]::new($any, $port)) } catch { if (-not $port) { throw } }
        }
        $socket.Connect($EndPoint)
    } catch {
        $socket.Dispose()
        throw
    }
    $socket
}

# The same query over TCP, for an answer too long for UDP; an error when it is not answered in time.
function Invoke-HMADDnsTcpQuery {
    [CmdletBinding()]
    [OutputType([byte[]])]
    param(
        [Parameter(Mandatory)] [System.Net.IPEndPoint]$EndPoint,
        [Parameter(Mandatory)] [byte[]]$Query,
        [int]$TimeoutMilliseconds = $script:HMADLocatorTimeout
    )

    $clock = [System.Diagnostics.Stopwatch]::StartNew()
    $client = [System.Net.Sockets.TcpClient]::new($EndPoint.AddressFamily)
    try {
        if (-not $client.ConnectAsync($EndPoint.Address, $EndPoint.Port).Wait($TimeoutMilliseconds)) { throw "$EndPoint does not answer over TCP." }
        $stream = $client.GetStream()
        # Two bytes of length, then the message; the same for the answer.
        $message = [byte[]](@(($Query.Length -shr 8), ($Query.Length -band 0xFF)) + $Query)
        $stream.Write($message, 0, $message.Length)
        $read = {
            param([int]$Length)
            $buffer = [byte[]]::new($Length)
            $count = 0
            while ($count -lt $Length) {
                $left = $TimeoutMilliseconds - $clock.ElapsedMilliseconds
                if ($left -le 0) { throw "$EndPoint does not answer over TCP." }
                $stream.ReadTimeout = [int]$left
                $got = $stream.Read($buffer, $count, $Length - $count)
                if (-not $got) { throw "$EndPoint closed the connection before the end of its answer." }
                $count += $got
            }
            , $buffer
        }
        $length = & $read 2
        , (& $read (([int]$length[0] -shl 8) -bor $length[1]))
    } finally {
        $client.Dispose()
    }
}

# The SRV records of a name, asked to every DNS server at once: the first that has some wins. A computer
# with a VPN has servers that do not know the domain, and they answer first. Records (empty when there
# are none), Server (the one that gave them) and Answered (one server at least did, even to say that there
# is no such name).
function Invoke-HMADDnsQuery {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory)] [string]$Name,
        [Parameter(Mandatory)] [AllowEmptyCollection()] [System.Net.IPEndPoint[]]$Server,
        [int]$TimeoutMilliseconds = $script:HMADLocatorTimeout
    )

    $result = @{ Records = @(); Server = $null; Answered = $false }
    $pending = [System.Collections.Generic.List[hashtable]]::new()
    try {
        foreach ($endPoint in $Server) {
            $one = @{ EndPoint = $endPoint; Id = [System.Security.Cryptography.RandomNumberGenerator]::GetInt32(65536); Query = $null; Socket = $null }
            $one.Query = ConvertTo-HMADDnsQuery -Id $one.Id -Name $Name
            try {
                $one.Socket = New-HMADDnsSocket -EndPoint $endPoint
                [void]$one.Socket.Send($one.Query)
                $pending.Add($one)
            } catch {
                Write-Verbose "The DNS server $endPoint is not asked: $($_.Exception.GetBaseException().Message)"
                if ($one.Socket) { $one.Socket.Dispose() }
            }
        }
        $buffer = [byte[]]::new(65535)
        $clock = [System.Diagnostics.Stopwatch]::StartNew()
        $sentAgain = $false
        while ($pending.Count) {
            # Asked once more half way: a datagram can be lost.
            $left = $(if ($sentAgain) { $TimeoutMilliseconds } else { $TimeoutMilliseconds / 2 }) - $clock.ElapsedMilliseconds
            if ($left -le 0) {
                if ($sentAgain) { break }
                $sentAgain = $true
                foreach ($one in $pending) { try { [void]$one.Socket.Send($one.Query) } catch { Write-Verbose "The DNS server $($one.EndPoint) is not asked again: $($_.Exception.GetBaseException().Message)" } }
                continue
            }
            $ready = [System.Collections.Generic.List[System.Net.Sockets.Socket]]::new()
            foreach ($one in $pending) { $ready.Add($one.Socket) }
            [System.Net.Sockets.Socket]::Select($ready, $null, $null, [int]($left * 1000))
            foreach ($one in @($pending | Where-Object { $ready.Contains($_.Socket) })) {
                $answer = $null
                try {
                    $bytes = [byte[]]::new($one.Socket.Receive($buffer))
                    [System.Array]::Copy($buffer, $bytes, $bytes.Length)
                    $answer = Read-HMADDnsAnswer -Bytes $bytes -Id $one.Id -Name $Name
                    # Not the answer to this query: the real one may still come.
                    if (-not $answer) { Write-Verbose "An answer of $($one.EndPoint) that was not asked for is left out."; continue }
                    if ($answer.Truncated) {
                        try {
                            $whole = Read-HMADDnsAnswer -Bytes (Invoke-HMADDnsTcpQuery -EndPoint $one.EndPoint -Query $one.Query -TimeoutMilliseconds $TimeoutMilliseconds) -Id $one.Id -Name $Name
                            if ($whole) { $answer = $whole }
                        } catch {
                            Write-Verbose "The whole answer of $($one.EndPoint) is not read, the beginning is used: $($_.Exception.GetBaseException().Message)"
                        }
                    }
                } catch {
                    Write-Verbose "The DNS server $($one.EndPoint): $($_.Exception.GetBaseException().Message)"
                }
                $one.Socket.Dispose()
                [void]$pending.Remove($one)
                # A server that refuses or fails (2, 5) says nothing of the name.
                if (-not $answer -or $answer.Code -notin 0, 3) { continue }
                $result.Answered = $true
                if ($answer.Records.Count) {
                    $result.Records = $answer.Records
                    $result.Server = $one.EndPoint
                    return $result
                }
            }
        }
    } finally {
        foreach ($one in $pending) { $one.Socket.Dispose() }
    }
    $result
}

# The name a domain controller gives itself (dnsHostName of its rootDSE, which it says to anyone); $null
# when $Server, the name of a domain, leads to no domain controller.
function Get-HMADRootDseHostName {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)] [string]$Server,
        [int]$Port,
        [switch]$UseSsl
    )

    Add-Type -AssemblyName System.DirectoryServices.Protocols
    if (-not $Port) { $Port = if ($UseSsl) { 636 } else { 389 } }
    if (-not (Select-HMADListeningServer -Name $Server -Port $Port)) { return }
    $connection = [System.DirectoryServices.Protocols.LdapConnection]::new([System.DirectoryServices.Protocols.LdapDirectoryIdentifier]::new($Server, $Port, $false, $false))
    try {
        $connection.AuthType = [System.DirectoryServices.Protocols.AuthType]::Anonymous
        $connection.Timeout = [timespan]::FromSeconds(5)
        $connection.SessionOptions.ProtocolVersion = 3
        $connection.SessionOptions.ReferralChasing = [System.DirectoryServices.Protocols.ReferralChasingOptions]::None
        if ($UseSsl) { $connection.SessionOptions.SecureSocketLayer = $true }
        $connection.Bind()
        $root = Invoke-OADUCLdapSearch -Connection $connection -SearchBase '' -Scope Base -Attribute 'dnsHostName'
        Resolve-HMADDnsName -Name "$(Get-OADUCLdapValue $root 'dnsHostName')" -Kind 'domain controller'
    } catch {
        Write-Verbose "The domain controller at $Server does not say its name: $($_.Exception.GetBaseException().Message)"
    } finally {
        $connection.Dispose()
    }
}

# The domain controllers of a domain, from its DNS name: an object for each, with Name (its full DNS
# name), IsPdcEmulator, Priority and Weight. The PDC emulator first when the DNS says which it is, then
# by priority (the lowest first) and weight (the highest first). Nothing when none is found.
function Find-HMADDomainController {
    [CmdletBinding()]
    [OutputType('HMAD.DomainControllerName')]
    param(
        [Parameter(Mandatory)] [string]$DomainName,
        # Of LDAP, for a domain without SRV records, whose domain controller is asked for its name.
        [int]$Port,
        [switch]$UseSsl
    )

    $DomainName = Resolve-HMADDnsName -Name $DomainName
    $answer = Invoke-HMADDnsQuery -Name "_ldap._tcp.dc._msdcs.$DomainName" -Server @(Get-HMADDnsServer)
    if (-not $answer.Records.Count) {
        $name = Get-HMADRootDseHostName -Server $DomainName -Port $Port -UseSsl:$UseSsl
        if ($name) { [pscustomobject]@{ PSTypeName = 'HMAD.DomainControllerName'; Name = $name; IsPdcEmulator = $false; Priority = 0; Weight = 0 } }
        return
    }
    $pdc = @((Invoke-HMADDnsQuery -Name "_ldap._tcp.pdc._msdcs.$DomainName" -Server $answer.Server).Records | Sort-Object Priority, Name | ForEach-Object { $_.Name })[0]
    $seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $records = @($answer.Records | Sort-Object Priority, @{ Expression = 'Weight'; Descending = $true }, Name)
    # One that only the record of the PDC emulator names is a domain controller too.
    if ($pdc -and $pdc -notin $records.Name) { $records = @([pscustomobject]@{ Name = $pdc; Priority = 0; Weight = 0 }) + $records }
    foreach ($record in @($records | Where-Object Name -EQ $pdc) + @($records | Where-Object Name -NE $pdc)) {
        if (-not $seen.Add($record.Name)) { continue }
        [pscustomobject]@{ PSTypeName = 'HMAD.DomainControllerName'; Name = $record.Name; IsPdcEmulator = $record.Name -eq $pdc; Priority = $record.Priority; Weight = $record.Weight }
    }
}

# The addresses of a name, or of an address itself, asked to the system: a task.
function Start-HMADNameResolution {
    [CmdletBinding()]
    [OutputType([System.Threading.Tasks.Task])]
    param([Parameter(Mandatory)] [string]$Server)

    [System.Net.Dns]::GetHostAddressesAsync($Server)
}

# A TCP connection being opened: Client, and Task, which ends when it is. To an address: given a name,
# .NET would ask it to the system again, and try its addresses one after the other.
function Start-HMADTcpConnection {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param([Parameter(Mandatory)] [ipaddress]$Address, [Parameter(Mandatory)] [int]$Port)

    $client = [System.Net.Sockets.TcpClient]::new($Address.AddressFamily)
    try {
        @{ Client = $client; Task = $client.ConnectAsync($Address, $Port) }
    } catch {
        $client.Dispose()
        throw
    }
}

# The first of these servers that accepts a connection on a port, in their order; $null when none
# does. All are tried at once, each at all its addresses (one may be of a network this computer does
# not reach): one that does not answer costs the timeout once, whatever their number. This time starts
# once the addresses are known: Linux waits 5 s for a DNS server that does not answer before it asks
# the next one.
function Select-HMADListeningServer {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)] [AllowEmptyCollection()] [string[]]$Name,
        [Parameter(Mandatory)] [int]$Port,
        [int]$TimeoutMilliseconds = $script:HMADLocatorTimeout,
        # Of the system, to give the addresses of the names: two DNS servers that do not answer.
        [int]$NameTimeoutMilliseconds = 12000
    )

    $probes = [System.Collections.Generic.List[hashtable]]::new()
    $clock = [System.Diagnostics.Stopwatch]::StartNew()
    # Once one answers, those before it have the time of a connection, no more: a name the DNS is slow
    # to give does not hold it.
    $last = [long]::MaxValue
    try {
        foreach ($each in @($Name | Select-Object -First 16)) {
            $lookup = Start-HMADNameResolution -Server $each
            $probes.Add(@{ Name = $each; Lookup = $lookup; Connections = $null; End = [long]$NameTimeoutMilliseconds })
        }
        while ($true) {
            $now = $clock.ElapsedMilliseconds
            $waiting = [System.Collections.Generic.List[System.Threading.Tasks.Task]]::new()
            foreach ($probe in $probes) {
                # Whether a task ended is read once in each look: it can end at any time.
                $open = $false
                $pending = [System.Collections.Generic.List[System.Threading.Tasks.Task]]::new()
                if (-not $probe.Lookup.IsCompleted) {
                    $pending.Add($probe.Lookup)
                } else {
                    if ($null -eq $probe.Connections) {
                        $probe.Connections = [System.Collections.Generic.List[hashtable]]::new()
                        $addresses = if ($probe.Lookup.IsCompletedSuccessfully) { $probe.Lookup.Result | Select-Object -First 16 }
                        foreach ($address in $addresses) {
                            try {
                                $probe.Connections.Add((Start-HMADTcpConnection -Address $address -Port $Port))
                            } catch {
                                Write-Verbose "The address $address of $($probe.Name) is not tried: $($_.Exception.GetBaseException().Message)"
                            }
                        }
                        $probe.End = $now + $TimeoutMilliseconds
                    }
                    foreach ($connection in $probe.Connections) {
                        if (-not $connection.Task.IsCompleted) { $pending.Add($connection.Task) }
                        elseif ($connection.Task.IsCompletedSuccessfully) { $open = $true }
                    }
                }
                if ($open) {
                    if (-not $waiting.Count) { return $probe.Name }
                    $last = [Math]::Min($last, $now + $TimeoutMilliseconds)
                    break
                }
                if ($now -lt $probe.End -and $now -lt $last) { $waiting.AddRange($pending) }
            }
            if (-not $waiting.Count) { return }
            # Not the whole time left: the time of one may end before, and PowerShell is stopped between
            # two commands only.
            [void][System.Threading.Tasks.Task]::WaitAny($waiting.ToArray(), 50)
        }
    } finally {
        # The error of a task is read once it ends, now or later, or .NET reports that nobody did: by a
        # method, as a block of PowerShell does not run on the threads of .NET.
        $type = [System.Func[System.Threading.Tasks.Task, System.AggregateException]]
        $readError = [System.Delegate]::CreateDelegate($type, [System.Threading.Tasks.Task].GetProperty('Exception').GetMethod)
        foreach ($probe in $probes) {
            $null = $probe.Lookup.ContinueWith($readError)
            foreach ($connection in $probe.Connections) {
                $connection.Client.Dispose()
                $null = $connection.Task.ContinueWith($readError)
            }
        }
    }
}

# The domain controller to read a domain from, by the name of the domain: its PDC emulator when the
# DNS says which it is and it answers, else the first one that answers. An error that says what to do
# when there is none.
function Resolve-HMADDomainServer {
    [CmdletBinding()]
    [OutputType([string])]
    param(
        [Parameter(Mandatory)] [string]$DomainName,
        [int]$Port,
        [switch]$UseSsl,
        # A password is given to the domain controller found (-Credential).
        [switch]$WithCredential
    )

    $DomainName = Resolve-HMADDnsName -Name $DomainName
    if (-not $Port) { $Port = if ($UseSsl) { 636 } else { 389 } }
    $found = @(Find-HMADDomainController -DomainName $DomainName -Port $Port -UseSsl:$UseSsl | ForEach-Object { $_.Name })
    if (-not $found.Count) {
        $servers = @(Get-HMADDnsServer | ForEach-Object { "$($_.Address)" }) -join ', '
        $hint = if (-not $DomainName.Contains('.')) { Get-PSGPOText 'Give its DNS name (corp.contoso.com), not its short name (CORP).' }
        elseif ($servers) { Get-PSGPOText 'Check the name, and that the DNS servers of this computer ({0}) know this domain.' $servers }
        else { Get-PSGPOText 'Check the name, and that the DNS servers of this computer know this domain.' }
        throw "$(Get-PSGPOText 'No domain controller of {0} is found.' $DomainName) $hint $(Get-HMADServerAdvice)"
    }
    if ($WithCredential) {
        # The DNS can be forged, and the certificate of another domain can be a valid one: a password only
        # goes to a name of the domain typed.
        $outside = @($found | Where-Object { $_ -notlike "*.$DomainName" })
        $found = @($found | Where-Object { $_ -like "*.$DomainName" })
        if (-not $found.Count) {
            $problem = Get-PSGPOText 'The DNS gives {0} for {1}, whose name is not in this domain: a password is not sent there.' ($outside -join ', ') $DomainName
            throw "$problem $(Get-HMADServerAdvice)"
        }
    }
    $server = Select-HMADListeningServer -Name $found -Port $Port
    if (-not $server) {
        $problem = Get-PSGPOText 'No domain controller of {0} answers on port {1}: {2}. Check the network and the firewall.' $DomainName $Port ($found -join ', ')
        throw "$problem $(Get-HMADServerAdvice)"
    }
    Write-Verbose "Domain controller of ${DomainName}: $server"
    $server
}

# An error when the domain read from $Server is not the one asked for: nothing is ever done on another
# domain than the one typed.
function Assert-HMADDomainName {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)] [string]$DomainName,
        # Of the domain read.
        [Parameter(Mandatory)] [string]$DistinguishedName,
        [Parameter(Mandatory)] [string]$Server
    )

    $read = @([regex]::Matches($DistinguishedName, '(?i)(?:^|,)\s*DC=([^,]+)') | ForEach-Object { $_.Groups[1].Value }) -join '.'
    if ($read -ne $DomainName) { throw (Get-PSGPOText '{0} is a domain controller of {1}, not of {2}: the domain is not read.' $Server $read.ToLowerInvariant() $DomainName) }
}
