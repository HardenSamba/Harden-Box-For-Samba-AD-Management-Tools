#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.5.0' }

# The domain controllers of a domain found by its DNS name (HMADLocator.ps1), with DNS servers and
# ports of the test itself, on 127.0.0.1: no other computer is asked anything.
BeforeDiscovery {
    $ModuleManifest = Join-Path $PSScriptRoot '..' '..' 'HMAD' 'HMAD.psd1'
    Get-Module HMAD | Remove-Module -Force
    Import-Module $ModuleManifest -Force
}

InModuleScope -ModuleName HMAD {
    BeforeAll {
        . (Join-Path $PSScriptRoot 'Fixtures' 'HMADDnsServer.ps1')
        $All = '_ldap._tcp.dc._msdcs.contoso.com'
        $Pdc = '_ldap._tcp.pdc._msdcs.contoso.com'
    }

    Describe 'The name of a domain or of a domain controller' {
        It 'Takes <Name>' -ForEach @(
            @{ Name = 'contoso.com'; Expected = 'contoso.com' }
            @{ Name = ' Corp.Contoso.com. '; Expected = 'Corp.Contoso.com' }
            @{ Name = 'CORP'; Expected = 'CORP' }
            @{ Name = 'a_b-c.contoso.com'; Expected = 'a_b-c.contoso.com' }
        ) { Resolve-HMADDnsName -Name $Name | Should -BeExactly $Expected }

        It 'Refuses <Name>' -ForEach @(
            @{ Name = ''; Message = '*is not the DNS name of a domain*' }
            @{ Name = 'contoso .com'; Message = '*is not the DNS name of a domain*' }
            @{ Name = 'contoso..com'; Message = '*is not the DNS name of a domain*' }
            @{ Name = '-contoso.com'; Message = '*is not the DNS name of a domain*' }
            @{ Name = 'contoso.com/x'; Message = '*is not the DNS name of a domain*' }
            @{ Name = "contoso.com`nx"; Message = '*is not the DNS name of a domain*' }
            @{ Name = "$('a' * 64).com"; Message = '*is not the DNS name of a domain*' }
            @{ Name = '192.0.2.10'; Message = "*'192.0.2.10' is an address: give the DNS name of the domain*" }
            @{ Name = '2001:db8::1'; Message = '*is an address*' }
            @{ Name = '[2001:db8::1]'; Message = '*is an address*' }
        ) { { Resolve-HMADDnsName -Name $Name } | Should -Throw -ExpectedMessage $Message }
    }

    Describe 'The DNS servers of the computer' {
        It 'Are those of resolv.conf, each one once' -Skip:$IsWindows {
            $Path = Join-Path $TestDrive 'resolv.conf'
            "# nameserver 192.0.2.9`nsearch contoso.com`nnameserver 192.0.2.1`n  nameserver 2001:db8::1`nnameserver 192.0.2.1`nnameserver nothing" | Set-Content -LiteralPath $Path
            @(Get-HMADDnsServer -Path $Path | ForEach-Object { "$($_.Address) $($_.Port)" }) | Should -Be @('192.0.2.1 53', '2001:db8::1 53')
        }
    }

    Describe 'The name a domain controller gives itself' {
        # The library of LDAP of Windows was not tried with this server.
        It 'Is the one of its rootDSE, read without an account' -Skip:$IsWindows {
            $Controller = [HmadTestRootDse]::new('DC1.contoso.com')
            try {
                Get-HMADRootDseHostName -Server 'localhost' -Port $Controller.Port | Should -BeExactly 'DC1.contoso.com'
                $Controller.Operations | Should -Contain 0x63
            } finally { $Controller.Dispose() }
            # Nobody there any more.
            Get-HMADRootDseHostName -Server 'localhost' -Port $Controller.Port | Should -BeNullOrEmpty
        }

        It 'Is none when it is not a name to connect to' -Skip:$IsWindows {
            $Controller = [HmadTestRootDse]::new('10.0.0.1')
            try { Get-HMADRootDseHostName -Server 'localhost' -Port $Controller.Port | Should -BeNullOrEmpty } finally { $Controller.Dispose() }
        }
    }

    Describe 'A server that listens' {
        It 'Is found by its address as by its name, and its connections are closed' {
            $Listener = [System.Net.Sockets.TcpListener]::new([ipaddress]::Loopback, 0)
            $Listener.Start()
            try {
                $Port = $Listener.LocalEndpoint.Port
                foreach ($Name in '127.0.0.1', 'localhost') {
                    Select-HMADListeningServer -Name $Name -Port $Port | Should -Be $Name
                    $Client = $Listener.AcceptTcpClient()
                    try {
                        $Client.ReceiveTimeout = 5000
                        $Client.GetStream().ReadByte() | Should -Be -1 -Because 'the other side closed it'
                    } finally { $Client.Dispose() }
                }
            } finally { $Listener.Stop() }
            Select-HMADListeningServer -Name '127.0.0.1' -Port $Port | Should -BeNullOrEmpty
        }

        It 'Leaves no error that nobody reads' {
            if (-not ('HmadTestUnobserved' -as [type])) {
                Add-Type -TypeDefinition @'
public static class HmadTestUnobserved {
    public static int Count;
    static HmadTestUnobserved() { System.Threading.Tasks.TaskScheduler.UnobservedTaskException += (sender, e) => System.Threading.Interlocked.Increment(ref Count); }
    public static void Collect() { for (int i = 0; i < 5; i++) { System.GC.Collect(); System.GC.WaitForPendingFinalizers(); } }
}
'@
            }
            [HmadTestUnobserved]::Collect()
            [HmadTestUnobserved]::Count = 0
            # A port nobody listens on, and a name that has no address.
            Mock Start-HMADNameResolution {
                $Source = [System.Threading.Tasks.TaskCompletionSource[ipaddress[]]]::new()
                if ($Server -eq 'nothing.contoso.com') { $Source.SetException([System.Net.Sockets.SocketException]::new(11001)) } else { $Source.SetResult([ipaddress[]]@($Server)) }
                $Source.Task
            }
            foreach ($Number in 1..5) { Select-HMADListeningServer -Name '127.0.0.1', 'nothing.contoso.com' -Port 1 | Should -BeNullOrEmpty }
            [HmadTestUnobserved]::Collect()
            [HmadTestUnobserved]::Count | Should -Be 0
        }
    }

    Describe 'The locator' {
        BeforeEach {
            $script:Servers = [System.Collections.Generic.List[object]]::new()
            $script:Listeners = [System.Collections.Generic.List[object]]::new()
            # By name or address, the port of 127.0.0.1 that stands for a domain controller; none: nobody
            # listens there.
            $script:Ports = @{}
            # The addresses of the names, made when they are asked (192.0.2.1, 192.0.2.2...), or given.
            $script:Addresses = @{}
            function New-TestServer { $Server = New-TestDnsServer; $script:Servers.Add($Server); $Server }
            # A port that accepts connections, for a domain controller that answers.
            function Add-TestListener {
                param([string]$Name)
                $Listener = [System.Net.Sockets.TcpListener]::new([ipaddress]::Loopback, 0)
                $Listener.Start()
                $script:Listeners.Add($Listener)
                $script:Ports[$Name] = $Listener.LocalEndpoint.Port
            }
            Mock Get-HMADDnsServer { $script:Servers | ForEach-Object EndPoint }
            Mock Start-HMADNameResolution {
                if (-not $script:Addresses[$Server]) { $script:Addresses[$Server] = "192.0.2.$($script:Addresses.Count + 1)" }
                [System.Threading.Tasks.Task]::FromResult([ipaddress[]]@($script:Addresses[$Server]))
            }
            Mock Start-HMADTcpConnection {
                $Of = "$Address"
                $Port = $script:Ports[$Of] ?? $script:Ports["$(@($script:Addresses.Keys | Where-Object { $script:Addresses[$_] -contains $Of })[0])"]
                $Client = [System.Net.Sockets.TcpClient]::new()
                # Never answers: a connection that is not opened, as through a firewall.
                if ($Port -eq 'silent') { return @{ Client = $Client; Task = [System.Threading.Tasks.TaskCompletionSource]::new().Task } }
                # A port nobody listens on is refused at once.
                @{ Client = $Client; Task = $Client.ConnectAsync([ipaddress]::Loopback, $(if ($Port) { $Port } else { 1 })) }
            }
            # A name the system gives the address of after some time, as with a DNS server that does not
            # answer before the one that does.
            function Set-TestSlowName {
                param([string]$Name, [int]$Milliseconds)
                $Source = [System.Threading.Tasks.TaskCompletionSource[ipaddress[]]]::new()
                if ($script:Slow) { $script:Slow.Shell.Dispose() }
                $script:Slow = @{ Task = $Source.Task; Shell = [powershell]::Create() }
                $script:Addresses[$Name] = '192.0.2.200'
                Mock Start-HMADNameResolution { $script:Slow.Task } -ParameterFilter ([scriptblock]::Create("`$Server -eq '$Name'"))
                $null = $script:Slow.Shell.AddScript('param($Source, $Time) Start-Sleep -Milliseconds $Time; $Source.SetResult([ipaddress[]]@("192.0.2.200"))').AddArgument($Source).AddArgument($Milliseconds)
                $null = $script:Slow.Shell.BeginInvoke()
            }
        }
        AfterEach {
            foreach ($Server in $script:Servers) { $Server.Dispose() }
            foreach ($Listener in $script:Listeners) { $Listener.Stop() }
            if ($script:Slow) { $script:Slow.Shell.Dispose(); $script:Slow = $null }
        }

        Context 'The domain controllers of a domain, from its name' {
            It 'Are those of its SRV records: the PDC emulator first, then by priority and weight' {
                $Dns = New-TestServer
                Add-TestDnsAnswer $Dns $All '10 100 389 dc3.contoso.com', '0 50 389 dc1.contoso.com', '0 100 389 DC2.contoso.com', '20 100 389 dc4.contoso.com', '0 50 389 dc1.contoso.com'
                Add-TestDnsAnswer $Dns $Pdc '0 100 389 dc3.contoso.com'
                $Found = @(Find-HMADDomainController -DomainName 'contoso.com')
                $Found.Name | Should -Be @('dc3.contoso.com', 'DC2.contoso.com', 'dc1.contoso.com', 'dc4.contoso.com')
                @($Found | Where-Object IsPdcEmulator).Name | Should -Be 'dc3.contoso.com'
                $Found[0].PSTypeNames | Should -Contain 'HMAD.DomainControllerName'
            }

            It 'Are by priority and weight when the DNS does not say which is the PDC emulator' {
                $Dns = New-TestServer
                Add-TestDnsAnswer $Dns $All '10 100 389 dc3.contoso.com', '0 50 389 dc1.contoso.com', '0 100 389 dc2.contoso.com'
                Add-TestDnsAnswer $Dns $Pdc -Code 3
                $Found = @(Find-HMADDomainController -DomainName 'contoso.com.')
                $Found.Name | Should -Be @('dc2.contoso.com', 'dc1.contoso.com', 'dc3.contoso.com')
                $Found.IsPdcEmulator | Should -Not -Contain $true
            }

            It 'Follow an alias, and leave out the records of another name and what is not a name' {
                $Dns = New-TestServer
                $Alias = ConvertTo-TestDnsName 'dcs.contoso.com'
                $Cname = [byte[]](@(0xC0, 12) + @(0, 5, 0, 1, 0, 0, 2, 88) + (ConvertTo-TestDnsNumber $Alias.Length) + $Alias)
                $Dns.Say($All, 'udp', (New-TestDnsMessage -Name $All -Record @(
                            , $Cname
                            , (New-TestDnsRecord '0 0 389 dc1.contoso.com' -Owner $Alias)
                            , (New-TestDnsRecord '0 0 389 evil.example' -Owner (ConvertTo-TestDnsName 'other.contoso.com'))
                            , (New-TestDnsRecord '0 0 389 ' -Owner $Alias)
                            , (New-TestDnsRecord '0 0 389 a;b.contoso.com' -Owner $Alias)
                            , (New-TestDnsRecord '0 0 389 192.0.2.7' -Owner $Alias)
                        )), $false)
                Add-TestDnsAnswer $Dns $Pdc -Code 3
                @(Find-HMADDomainController -DomainName 'contoso.com').Name | Should -Be @('dc1.contoso.com')
            }

            It 'Are read over TCP when the answer is truncated' {
                $Dns = New-TestServer
                $Dns.Say($All, 'udp', (New-TestDnsMessage -Name $All -Truncated -Record @(, (New-TestDnsRecord '0 0 389 dc1.contoso.com'))), $false)
                $Dns.Say($All, 'tcp', (New-TestDnsMessage -Name $All -Record @(foreach ($I in 1..60) { , (New-TestDnsRecord "$I 0 389 dc$I.contoso.com") })), $false)
                Add-TestDnsAnswer $Dns $Pdc -Code 3
                $Found = @(Find-HMADDomainController -DomainName 'contoso.com')
                $Found.Count | Should -Be 60
                $Dns.Queries | Should -Contain "tcp $All"
            }

            It 'Are the beginning of a truncated answer when the server does not say the rest over TCP' {
                $Dns = New-TestServer
                # Two records announced, one and a half sent.
                $Half = [byte[]](New-TestDnsRecord '0 0 389 dc2.contoso.com')[0..13]
                $Dns.Say($All, 'udp', (New-TestDnsMessage -Name $All -Truncated -Count 2 -Record @((New-TestDnsRecord '0 0 389 dc1.contoso.com'), $Half)), $false)
                Add-TestDnsAnswer $Dns $Pdc -Code 3
                $script:HMADLocatorTimeout = 600
                try { @(Find-HMADDomainController -DomainName 'contoso.com').Name | Should -Be @('dc1.contoso.com') } finally { $script:HMADLocatorTimeout = 2500 }
            }

            It 'Come from the DNS server that knows the domain, whatever the others say, or do not say' {
                # One that does not know the domain, one that refuses, one that never answers.
                $Unknown, $Refused, $Silent, $Dns = foreach ($I in 1..4) { New-TestServer }
                Add-TestDnsAnswer $Unknown $All -Code 3
                Add-TestDnsAnswer $Refused $All -Code 5
                Add-TestDnsAnswer $Dns $All '0 0 389 dc1.contoso.com'
                Add-TestDnsAnswer $Dns $Pdc '0 0 389 dc1.contoso.com'
                $Clock = [System.Diagnostics.Stopwatch]::StartNew()
                @(Find-HMADDomainController -DomainName 'contoso.com').Name | Should -Be @('dc1.contoso.com')
                $Clock.Elapsed.TotalSeconds | Should -BeLessThan 2 -Because 'they are asked together, and the first who knows is enough'
                $Unknown.Queries | Should -Not -Contain "udp $Pdc" -Because 'the one that knows the domain is asked the rest'
                $Silent.Queries.Count | Should -BeGreaterThan 0
            }

            It 'Leaves out an answer with another number, or to another question, and waits for the real one' {
                $Dns = New-TestServer
                $Dns.Say($All, 'udp', (New-TestDnsMessage -Name $All -Record @(, (New-TestDnsRecord '0 0 389 forged.contoso.com'))), $true)
                $Dns.Say($All, 'udp', (New-TestDnsMessage -Name $Pdc -Record @(, (New-TestDnsRecord '0 0 389 forged.contoso.com'))), $false)
                $Dns.Say($All, 'udp', [byte[]]@(0, 0, 1), $false)
                $Dns.Say($All, 'udp', (New-TestDnsMessage -Name $All -Record @(, (New-TestDnsRecord '0 0 389 dc1.contoso.com'))), $false)
                Add-TestDnsAnswer $Dns $Pdc -Code 3
                @(Find-HMADDomainController -DomainName 'contoso.com').Name | Should -Be @('dc1.contoso.com')
            }

            It 'Asks a server again when the datagram was lost' {
                $Dns = New-TestServer
                $script:HMADLocatorTimeout = 800
                try { (Invoke-HMADDnsQuery -Name $All -Server $Dns.EndPoint).Answered | Should -BeFalse } finally { $script:HMADLocatorTimeout = 2500 }
                @($Dns.Queries | Where-Object { $_ -eq "udp $All" }).Count | Should -Be 2
            }
        }

        Context 'An answer that cannot be read' {
            It 'Ends with an error, never in a loop: <Name>' -ForEach @(
                # The owner of a record: a pointer to itself, two that refer to each other, one that goes forward.
                @{ Name = 'a pointer to itself'; Owner = { param($At) [byte[]]@((0xC0 -bor ($At -shr 8)), ($At -band 0xFF)) }; Message = '*refers to itself*' }
                @{ Name = 'a label, then a pointer back to it'; Owner = { param($At) [byte[]]@(1, 97, (0xC0 -bor ($At -shr 8)), ($At -band 0xFF)) }; Message = '*refers to itself*' }
                @{ Name = 'a pointer that goes forward'; Owner = { param($At) [byte[]]@((0xC0 -bor ($At -shr 8)), (($At -band 0xFF) + 2)) }; Message = '*refers to itself*' }
                @{ Name = 'a pointer past the end'; Owner = { param($At) [byte[]]@(0xFF, 0xFF) }; Message = '*refers to itself*' }
                @{ Name = 'a label past the end'; Owner = { param($At) [byte[]]@(63, 97) }; Message = '*past the end*' }
                @{ Name = 'an unknown kind of label'; Owner = { param($At) [byte[]]@(0x80, 97) }; Message = '*unknown kind*' }
            ) {
                $Head = New-TestDnsMessage -Name $All
                $Bytes = New-TestDnsMessage -Name $All -Record @(, (New-TestDnsRecord '0 0 389 dc1.contoso.com' -Owner (& $Owner $Head.Length)))
                { Read-HMADDnsAnswer -Bytes $Bytes -Id 0 -Name $All } | Should -Throw -ExpectedMessage $Message
            }

            It 'Ends with an error for a name longer than the DNS allows, made of pointers that all go back' {
                $Long = ConvertTo-TestDnsName ((1..4 | ForEach-Object { 'a' * 60 }) -join '.')
                # The first record has the long name (without its end), the second one adds to it.
                $Head = New-TestDnsMessage -Name $All
                $At = $Head.Length
                $First = New-TestDnsRecord '0 0 389 dc1.contoso.com' -Owner $Long
                $Second = New-TestDnsRecord '0 0 389 dc1.contoso.com' -Owner ([byte[]](@(60) + @(, 98 * 60) + @((0xC0 -bor ($At -shr 8)), ($At -band 0xFF))))
                { Read-HMADDnsAnswer -Bytes (New-TestDnsMessage -Name $All -Record @($First, $Second)) -Id 0 -Name $All } | Should -Throw -ExpectedMessage '*too long*'
            }

            It 'Ends with an error, or is not an answer, wherever it is cut' {
                $Bytes = New-TestDnsMessage -Name $All -Record @((New-TestDnsRecord '0 0 389 dc1.contoso.com'), (New-TestDnsRecord '0 0 389 dc2.contoso.com'))
                (Read-HMADDnsAnswer -Bytes $Bytes -Id 0 -Name $All).Records.Count | Should -Be 2
                foreach ($Length in 0..($Bytes.Length - 1)) {
                    $Cut = [byte[]]@($Bytes | Select-Object -First $Length)
                    $Answer = try { Read-HMADDnsAnswer -Bytes $Cut -Id 0 -Name $All } catch { $null }
                    $Answer | Should -BeNullOrEmpty -Because "it has $Length bytes of $($Bytes.Length)"
                }
            }

            It 'Is the one of a server that is left, for another one' {
                $Broken, $Dns = foreach ($I in 1..2) { New-TestServer }
                $Loop = (New-TestDnsMessage -Name $All).Length
                $Broken.Say($All, 'udp', (New-TestDnsMessage -Name $All -Record @(, (New-TestDnsRecord '0 0 389 dc9.contoso.com' -Target ([byte[]]@(0xC0, ($Loop + 18)))))), $false)
                Add-TestDnsAnswer $Dns $All '0 0 389 dc1.contoso.com'
                Add-TestDnsAnswer $Dns $Pdc -Code 3
                @(Find-HMADDomainController -DomainName 'contoso.com').Name | Should -Be @('dc1.contoso.com')
            }
        }

        Context 'The domain controller a domain is read from' {
            BeforeEach {
                $Dns = New-TestServer
                Add-TestDnsAnswer $Dns $All '0 100 389 dc1.contoso.com', '10 100 389 dc2.contoso.com', '20 100 389 dc3.contoso.com'
                Mock Get-HMADRootDseHostName { }
            }

            It 'Is the PDC emulator when it answers' {
                Add-TestDnsAnswer $Dns $Pdc '0 100 389 dc3.contoso.com'
                foreach ($Name in 'dc1', 'dc2', 'dc3') { Add-TestListener "$Name.contoso.com" }
                Resolve-HMADDomainServer -DomainName 'contoso.com' | Should -Be 'dc3.contoso.com'
            }

            It 'Is the next one that answers when the first ones <Case>' -ForEach @(
                @{ Case = 'refuse the port of LDAP'; Port = $null }
                @{ Case = 'do not answer at all'; Port = 'silent' }
            ) {
                Add-TestDnsAnswer $Dns $Pdc '0 100 389 dc3.contoso.com'
                $script:Ports['dc3.contoso.com'] = $Port
                $script:Ports['dc1.contoso.com'] = $Port
                Add-TestListener 'dc2.contoso.com'
                $script:HMADLocatorTimeout = 700
                $Clock = [System.Diagnostics.Stopwatch]::StartNew()
                try { Resolve-HMADDomainServer -DomainName 'contoso.com' | Should -Be 'dc2.contoso.com' } finally { $script:HMADLocatorTimeout = 2500 }
                $Clock.Elapsed.TotalSeconds | Should -BeLessThan 3 -Because 'they are tried together'
            }

            It 'Is the one whose connection opens between two looks at it' {
                Mock Start-HMADTcpConnection {
                    $Source = [System.Threading.Tasks.TaskCompletionSource]::new()
                    $Task = $Source.Task
                    # Each look says how it was, then the connection is open.
                    foreach ($Property in 'IsCompleted', 'IsCompletedSuccessfully') {
                        $Task | Add-Member -Force -MemberType ScriptProperty -Name $Property -Value { $Was = $this.psbase.$Property; [void]$Source.TrySetResult(); $Was }.GetNewClosure()
                    }
                    @{ Client = [System.Net.Sockets.TcpClient]::new(); Task = $Task }
                }
                Select-HMADListeningServer -Name 'dc1.contoso.com' -Port 389 | Should -Be 'dc1.contoso.com'
                Select-HMADListeningServer -Name 'dc1.contoso.com', 'dc2.contoso.com' -Port 389 | Should -Be 'dc1.contoso.com' -Because 'it is the PDC emulator'
            }

            It 'Is found when its address takes longer to be known than a connection has to be opened' {
                Set-TestSlowName 'dc1.contoso.com' -Milliseconds 1500
                # Open after 200 ms.
                Mock Start-HMADTcpConnection { @{ Client = [System.Net.Sockets.TcpClient]::new(); Task = [System.Threading.Tasks.Task]::Delay(200) } }
                Select-HMADListeningServer -Name 'dc1.contoso.com' -Port 389 -TimeoutMilliseconds 500 | Should -Be 'dc1.contoso.com'
            }

            It 'Is found at any of its addresses, one that does not answer first' {
                $script:Addresses['dc1.contoso.com'] = '192.0.2.101', '192.0.2.102', '192.0.2.103'
                $script:Ports['192.0.2.101'] = 'silent'
                Add-TestListener '192.0.2.103'
                Add-TestListener 'dc2.contoso.com'
                $Clock = [System.Diagnostics.Stopwatch]::StartNew()
                Select-HMADListeningServer -Name 'dc1.contoso.com', 'dc2.contoso.com' -Port 389 | Should -Be 'dc1.contoso.com'
                $Clock.Elapsed.TotalSeconds | Should -BeLessThan 2 -Because 'its addresses are tried together'
            }

            It 'Is the first one in their order, which the others wait for: not longer than a connection takes' {
                foreach ($Name in 'dc1', 'dc2') { Add-TestListener "$Name.contoso.com" }
                Set-TestSlowName 'dc1.contoso.com' -Milliseconds 700
                Select-HMADListeningServer -Name 'dc1.contoso.com', 'dc2.contoso.com' -Port 389 | Should -Be 'dc1.contoso.com'
                Set-TestSlowName 'dc1.contoso.com' -Milliseconds 20000
                $Clock = [System.Diagnostics.Stopwatch]::StartNew()
                Select-HMADListeningServer -Name 'dc1.contoso.com', 'dc2.contoso.com' -Port 389 -TimeoutMilliseconds 700 | Should -Be 'dc2.contoso.com'
                $Clock.Elapsed.TotalSeconds | Should -BeGreaterOrEqual 0.7
                $Clock.Elapsed.TotalSeconds | Should -BeLessThan 4 -Because 'the DNS has more time than that only while nobody answers'
            }

            It 'Is none when its address is not known in time' {
                Set-TestSlowName 'dc1.contoso.com' -Milliseconds 20000
                Select-HMADListeningServer -Name 'dc1.contoso.com' -Port 389 -NameTimeoutMilliseconds 300 | Should -BeNullOrEmpty
                Should -Invoke Start-HMADTcpConnection -Times 0 -Exactly
            }

            It 'Is none when no domain controller answers: the error names them and -Server' {
                Add-TestDnsAnswer $Dns $Pdc -Code 3
                { Resolve-HMADDomainServer -DomainName 'contoso.com' -UseSsl } | Should -Throw -ExpectedMessage 'No domain controller of contoso.com answers on port 636: dc1.contoso.com, dc2.contoso.com, dc3.contoso.com.*-Server*'
            }

            It 'Is none when the DNS does not know the domain: the error says what to type' {
                Add-TestDnsAnswer $Dns '_ldap._tcp.dc._msdcs.nothing.example' -Code 3
                Add-TestDnsAnswer $Dns '_ldap._tcp.dc._msdcs.CONTOSO' -Code 3
                { Resolve-HMADDomainServer -DomainName 'nothing.example' } | Should -Throw -ExpectedMessage 'No domain controller of nothing.example is found. Check the name, and that the DNS servers of this computer (127.0.0.1)*-Server*'
                { Resolve-HMADDomainServer -DomainName 'CONTOSO' } | Should -Throw -ExpectedMessage '*Give its DNS name (corp.contoso.com), not its short name*'
                Should -Invoke Get-HMADRootDseHostName -Times 1 -Exactly -ParameterFilter { $Server -eq 'nothing.example' }
                { Resolve-HMADDomainServer -DomainName '127.0.0.1' } | Should -Throw -ExpectedMessage '*is an address*'
            }

            It 'Is the one that answers at the address of the domain, by its full name, without SRV records' {
                Add-TestDnsAnswer $Dns '_ldap._tcp.dc._msdcs.small.example' -Code 3
                Mock Get-HMADRootDseHostName { 'dc1.small.example' }
                Add-TestListener 'dc1.small.example'
                Resolve-HMADDomainServer -DomainName 'small.example' | Should -Be 'dc1.small.example'
            }

            It 'Is never one out of the domain typed when a password goes to it' {
                $Forged = '_ldap._tcp.dc._msdcs.fabrikam.com'
                Add-TestDnsAnswer $Dns $Forged '0 100 389 dc1.evil.example', '10 100 389 dc1.fabrikam.com'
                Add-TestDnsAnswer $Dns '_ldap._tcp.pdc._msdcs.fabrikam.com' '0 100 389 dc1.evil.example'
                Add-TestListener 'dc1.evil.example'
                Add-TestListener 'dc1.fabrikam.com'
                Resolve-HMADDomainServer -DomainName 'fabrikam.com' -UseSsl -WithCredential | Should -Be 'dc1.fabrikam.com'
                Add-TestDnsAnswer $Dns '_ldap._tcp.dc._msdcs.other.example' '0 100 389 dc1.evil.example'
                Add-TestDnsAnswer $Dns '_ldap._tcp.pdc._msdcs.other.example' -Code 3
                { Resolve-HMADDomainServer -DomainName 'other.example' -UseSsl -WithCredential } | Should -Throw -ExpectedMessage '*dc1.evil.example*a password is not sent there*-Server*'
                Resolve-HMADDomainServer -DomainName 'other.example' | Should -Be 'dc1.evil.example' -Because 'the computers of a domain can have another suffix, and Kerberos checks the name'
            }

            It 'Is of the domain asked for, or nothing is read' {
                Assert-HMADDomainName -DomainName 'Contoso.com' -DistinguishedName 'DC=contoso,DC=com' -Server 'dc1.contoso.com'
                { Assert-HMADDomainName -DomainName 'contoso.com' -DistinguishedName 'DC=CORP,DC=contoso,DC=com' -Server 'dc1.corp.contoso.com' } |
                    Should -Throw -ExpectedMessage 'dc1.corp.contoso.com is a domain controller of corp.contoso.com, not of contoso.com*'
            }

            It 'Is refused, or not found, in the language of the window' {
                Add-TestDnsAnswer $Dns '_ldap._tcp.dc._msdcs.nothing.example' -Code 3
                Add-TestDnsAnswer $Dns '_ldap._tcp.dc._msdcs.CONTOSO' -Code 3
                Add-TestDnsAnswer $Dns '_ldap._tcp.dc._msdcs.other.example' '0 100 389 dc1.evil.example'
                Add-TestDnsAnswer $Dns '_ldap._tcp.pdc._msdcs.other.example' -Code 3
                Add-TestDnsAnswer $Dns $Pdc -Code 3
                $Advice = 'Pour utiliser un contrôleur de domaine que vous connaissez, donnez-le avec -Server.'
                try {
                    $null = Set-PSGPOLanguage -Language 'fr-FR'
                    { Resolve-HMADDomainServer -DomainName 'nothing.example' } | Should -Throw -ExpectedMessage "Aucun contrôleur de domaine de nothing.example n'est trouvé. Vérifiez le nom, et que les serveurs DNS de cet ordinateur (127.0.0.1) connaissent ce domaine. $Advice"
                    { Resolve-HMADDomainServer -DomainName 'CONTOSO' } | Should -Throw -ExpectedMessage "*Donnez son nom DNS (corp.contoso.com), pas son nom court (CORP). $Advice"
                    { Resolve-HMADDomainServer -DomainName 'contoso.com' } | Should -Throw -ExpectedMessage "Aucun contrôleur de domaine de contoso.com ne répond sur le port 389 : dc1.contoso.com, *. Vérifiez le réseau et le pare-feu. $Advice"
                    { Resolve-HMADDomainServer -DomainName 'other.example' -WithCredential } | Should -Throw -ExpectedMessage "Le DNS donne dc1.evil.example pour other.example, *. $Advice"
                    { Assert-HMADDomainName -DomainName 'contoso.com' -DistinguishedName 'DC=fabrikam,DC=com' -Server 'dc1.fabrikam.com' } |
                        Should -Throw -ExpectedMessage "dc1.fabrikam.com est un contrôleur de domaine de fabrikam.com, pas de contoso.com : le domaine n'est pas lu."
                    { Resolve-HMADDnsName -Name '10.0.0.1' } | Should -Throw -ExpectedMessage '« 10.0.0.1 » est une adresse : donnez le nom DNS du domaine (corp.contoso.com)*'
                    { Resolve-HMADDnsName -Name '10.0.0.1' -Kind 'domain controller' } | Should -Throw -ExpectedMessage '« 10.0.0.1 » est une adresse : donnez le nom DNS du contrôleur de domaine*'
                    { Resolve-HMADDnsName -Name 'two words' } | Should -Throw -ExpectedMessage "« two words » n'est pas le nom DNS d'un domaine*"
                    { Resolve-HMADDnsName -Name 'two words' -Kind 'domain controller' } | Should -Throw -ExpectedMessage "« two words » n'est pas le nom DNS d'un contrôleur de domaine*"
                } finally { $null = Set-PSGPOLanguage -Language 'en-US' }
            }
        }
    }
}
