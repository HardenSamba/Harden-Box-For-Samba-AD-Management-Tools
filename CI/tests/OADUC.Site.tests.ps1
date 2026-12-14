#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.5.0' }

# The topology of the replication of a forest (OADUCSite.ps1, Get-OADUCReplication*), as Active
# Directory Sites and Services shows it: the schedules of replication ([MS-ADTS] 6.1.4.5), the LDAP
# filters evaluated in memory, the subnets, the topology of the sample in memory and over LDAP
# mocked (OADUC.Ldap.tests.ps1 reads the one of the lab).
BeforeDiscovery {
    $ModuleManifest = Join-Path $PSScriptRoot '..' '..' 'OADUC' 'OADUC.psd1'
    Get-Module OADUC | Remove-Module -Force
    Import-Module $ModuleManifest -Force
}

InModuleScope -ModuleName OADUC {
    BeforeAll {
        $SamplePath = Join-Path $PSScriptRoot '..' '..' 'OADUC' 'Samples' 'Directory.sample.json'
        $Sample = Import-OADUCDirectory -Path $SamplePath
        $Configuration = 'CN=Configuration,DC=corp,DC=contoso,DC=com'
        $Sites = "CN=Sites,$Configuration"
    }

    Describe 'Schedules of replication' {
        It 'Writes the attribute schedule as a domain controller does: 188 bytes, one SCHEDULE_INTERVAL at 20, the hours after' {
            $Schedule = [OADUCReplicationSchedule]::new()
            $Schedule.SetHour(1, 8, 0)
            $Bytes = $Schedule.ToBytes()
            $Bytes.Length | Should -Be 188
            @([BitConverter]::ToUInt32($Bytes, 0), [BitConverter]::ToUInt32($Bytes, 4), [BitConverter]::ToUInt32($Bytes, 8), [BitConverter]::ToUInt32($Bytes, 12), [BitConverter]::ToUInt32($Bytes, 16)) | Should -Be @(188, 0, 1, 0, 20)
            $Bytes[20] | Should -Be 0xF
            $Bytes[20 + 24 + 8] | Should -Be 0 -Because 'Monday 8:00 UTC is the hour 32 of the week'
            $Read = [OADUCReplicationSchedule]::FromBytes($Bytes)
            $Read.GetHour(1, 8) | Should -Be 0
            $Read.CountHours() | Should -Be 167
            "$Read" | Should -Be '167 hours of 168'
        }

        It 'Names a schedule: <Shown>' -ForEach @(
            @{ Value = 15; Shown = 'Always' }
            @{ Value = 0; Shown = 'Never' }
            @{ Value = 1; Shown = 'Once per hour' }
            @{ Value = 5; Shown = 'Twice per hour' }
            @{ Value = 7; Shown = '3 times per hour' }
        ) {
            "$([OADUCReplicationSchedule]::new([byte]$Value))" | Should -Be $Shown
        }

        It 'Reads the hours at the offset the header gives, and refuses <Case>' -ForEach @(
            @{ Case = 'fewer than 20 bytes'; Bytes = [byte[]]::new(10); Message = '*fewer than 20 bytes*' }
            @{ Case = 'hours past its end'; Bytes = ([BitConverter]::GetBytes([uint32]100) + [BitConverter]::GetBytes([uint32]0) + [BitConverter]::GetBytes([uint32]1) + [BitConverter]::GetBytes([uint32]0) + [BitConverter]::GetBytes([uint32]20) + [byte[]]::new(80)); Message = '*run past*' }
            @{ Case = 'no SCHEDULE_INTERVAL'; Bytes = ([BitConverter]::GetBytes([uint32]188) + [BitConverter]::GetBytes([uint32]0) + [BitConverter]::GetBytes([uint32]1) + [BitConverter]::GetBytes([uint32]1) + [BitConverter]::GetBytes([uint32]20) + [byte[]]::new(168)); Message = '*no SCHEDULE_INTERVAL*' }
        ) {
            { [OADUCReplicationSchedule]::FromBytes([byte[]]$Bytes) } | Should -Throw $Message
            $Offset = [byte[]]::new(196)
            [BitConverter]::GetBytes([uint32]196).CopyTo($Offset, 0)
            [BitConverter]::GetBytes([uint32]1).CopyTo($Offset, 8)
            [BitConverter]::GetBytes([uint32]28).CopyTo($Offset, 16)
            $Offset[28] = 0x3
            ([OADUCReplicationSchedule]::FromBytes($Offset)).GetHour(0, 0) | Should -Be 3
        }

        It 'Reads a schedule of the JSON description: a default, ranges of days and hours' {
            $Schedule = ConvertFrom-OADUCScheduleData -Data @{ default = 1; hours = @(@{ days = @(6, 0); from = 0; to = 24; value = 15 }) }
            $Schedule.GetHour(6, 12) | Should -Be 15
            $Schedule.GetHour(3, 12) | Should -Be 1
            ConvertFrom-OADUCScheduleData -Data $null | Should -BeNullOrEmpty
            { ConvertFrom-OADUCScheduleData -Data @{ hours = @(@{ from = 9; to = 8 }) } } | Should -Throw '*from 9 to 8*'
            { ConvertFrom-OADUCScheduleData -Data @{ hours = @(@{ days = @(7) }) } } | Should -Throw '*0 (Sunday) to 6 (Saturday)*'
        }
    }

    Describe 'LDAP filters in memory' {
        BeforeAll {
            $Attributes = [System.Collections.Generic.Dictionary[string, object[]]]::new([System.StringComparer]::OrdinalIgnoreCase)
            $Attributes['objectClass'] = [object[]]@('top', 'siteLink')
            $Attributes['name'] = [object[]]@('Datacenter-Lyon')
            $Attributes['cost'] = [object[]]@('200')
            $Attributes['objectCategory'] = [object[]]@('CN=Site-Link,CN=Schema,CN=Configuration,DC=corp,DC=contoso,DC=com')
            $Attributes['schedule'] = [object[]]@(, [byte[]](1, 2, 255))
        }

        It '<Filter> is <Expected>' -ForEach @(
            @{ Filter = '(objectClass=siteLink)'; Expected = $true }
            @{ Filter = '(OBJECTCLASS=SITELINK)'; Expected = $true }
            @{ Filter = '(objectClass=site)'; Expected = $false }
            @{ Filter = '(|(objectClass=site)(objectClass=siteLink))'; Expected = $true }
            @{ Filter = '(&(objectClass=siteLink)(cost>=150)(cost<=200))'; Expected = $true }
            @{ Filter = '(&(objectClass=siteLink)(cost>=201))'; Expected = $false }
            @{ Filter = '(!(name=Datacenter-Lyon))'; Expected = $false }
            @{ Filter = '(name=Data*Ly*)'; Expected = $true }
            @{ Filter = '(name=*lyon)'; Expected = $true }
            @{ Filter = '(name=*Paris*)'; Expected = $false }
            @{ Filter = '(description=*)'; Expected = $false }
            @{ Filter = '(objectCategory=siteLink)'; Expected = $true }
            @{ Filter = '(schedule=\01\02\ff)'; Expected = $true }
            @{ Filter = '(name=Datacenter\2dLyon)'; Expected = $true }
        ) {
            ([OADUCLdapFilter]::Parse($Filter)).Test($Attributes) | Should -Be $Expected
        }

        It 'Says where <Filter> is wrong' -ForEach @(
            @{ Filter = 'objectClass=site'; Message = '*needs a ( at 0*' }
            @{ Filter = '(objectClass=site'; Message = '*without its )*' }
            @{ Filter = '(objectClass=site))'; Message = '*text after its end*' }
            @{ Filter = '(=site)'; Message = '*not one*' }
            @{ Filter = '(name=a\zz)'; Message = '*two hexadecimal digits*' }
        ) {
            { [OADUCLdapFilter]::Parse($Filter) } | Should -Throw $Message
        }
    }

    Describe 'Subnets' {
        It 'Names <Name> as <Expected>' -ForEach @(
            @{ Name = '10.1.0.0/16'; Expected = '10.1.0.0/16' }
            @{ Name = ' 192.0.2.0/24 '; Expected = '192.0.2.0/24' }
            @{ Name = '2001:DB8:0::/48'; Expected = '2001:db8::/48' }
            @{ Name = '10.0.0.10/32'; Expected = '10.0.0.10/32' }
        ) {
            ConvertTo-OADUCSubnetName -Name $Name | Should -Be $Expected
        }

        It 'Refuses <Name>' -ForEach @(
            @{ Name = '10.1.0.0'; Message = '*is not a subnet*' }
            @{ Name = '10.1.0/16'; Message = '*is not a subnet*' }
            @{ Name = 'paris/24'; Message = '*is not a subnet*' }
            @{ Name = '10.1.0.0/33'; Message = '*from 1 to 32*' }
            @{ Name = '10.1.2.0/16'; Message = '*not the address of its network*' }
            @{ Name = '2001:db8::1/64'; Message = '*not the address of its network*' }
        ) {
            { ConvertTo-OADUCSubnetName -Name $Name } | Should -Throw $Message
        }
    }

    Describe 'Topology of a directory in memory' {
        It 'Gives the naming contexts of the forest: the domain is its root' {
            $Contexts = $Sample.GetNamingContexts()
            $Contexts.Configuration | Should -Be $Configuration
            $Contexts.Schema | Should -Be "CN=Schema,$Configuration"
            $Contexts.All | Should -Contain 'DC=ForestDnsZones,DC=corp,DC=contoso,DC=com'
        }

        It 'Gives the sites of the sample, by name, their subnets, servers, site links and NTDS Site Settings' {
            $Read = @(Get-OADUCReplicationSite -Directory $Sample)
            @($Read.Name) | Should -Be @('Default-First-Site-Name', 'Lyon', 'Paris')
            $Read[0].DistinguishedName | Should -Be "CN=Default-First-Site-Name,$Sites"
            $Read[0].Subnets | Should -Be @('10.0.0.0/24', 'fd00:10::/64') -Because 'IPv4 first'
            $Read[0].Servers | Should -Be @('DC01', 'DC02')
            $Read[0].SiteLinks | Should -Be @('Datacenter-Lyon', 'DEFAULTIPSITELINK')
            $Read[0].InterSiteTopologyGenerator | Should -Be 'DC01'
            $Read[1].UniversalGroupCaching | Should -BeTrue
            $Read[1].SiteSettingsOptions | Should -Be 0x20
            $Read[1].SiteSettingsDistinguishedName | Should -Be "CN=NTDS Site Settings,CN=Lyon,$Sites"
            $Read[2].Description | Should -Be 'Paris - offices'
            $Read[2].WhenCreated | Should -Be ([datetime]::new(2026, 10, 1, 8, 0, 0, [DateTimeKind]::Utc))
            @(Get-OADUCReplicationSite -Directory $Sample -Name 'L*', 'paris').Name | Should -Be @('Lyon', 'Paris')
        }

        It 'Gives the subnets by address, the IPv6 ones last, one in no site' {
            $Read = @(Get-OADUCReplicationSubnet -Directory $Sample)
            @($Read.Name) | Should -Be @('10.0.0.0/24', '10.0.1.0/24', '10.0.2.0/24', '10.0.3.0/24', '10.0.9.0/24', 'fd00:10::/64')
            $Read[4].Site | Should -BeNullOrEmpty
            $Read[1].SiteDistinguishedName | Should -Be "CN=Paris,$Sites"
            @(Get-OADUCReplicationSubnet -Directory $Sample -Site Paris).Name | Should -Be @('10.0.1.0/24', '10.0.2.0/24')
            @(Get-OADUCReplicationSubnet -Directory $Sample -Name '10.0.3.*').Name | Should -Be @('10.0.3.0/24')
        }

        It 'Gives the transports, the site links with their schedule, and the bridges' {
            $Transports = @(Get-OADUCReplicationTransport -Directory $Sample)
            @($Transports | ForEach-Object { "$($_.Name) $($_.BridgeAllSiteLinks) $($_.IgnoreSchedules)" }) | Should -Be @('IP False False', 'SMTP True False')
            $Links = @(Get-OADUCReplicationSiteLink -Directory $Sample)
            @($Links.Name) | Should -Be @('Datacenter-Lyon', 'DEFAULTIPSITELINK')
            $Links[0].Sites | Should -Be @('Default-First-Site-Name', 'Lyon')
            @($Links[0].Cost, $Links[0].ReplicationInterval, $Links[0].Transport) | Should -Be @(200, 60, 'IP')
            $Links[0].Schedule.CountHours() | Should -Be 118 -Because 'ten hours of five days are not available'
            $Links[0].Schedule.GetHour(1, 7) | Should -Be 0
            $Links[0].Schedule.GetHour(1, 17) | Should -Be 15
            $Links[1].Schedule | Should -BeNullOrEmpty -Because 'without a schedule, a site link replicates at any time'
            @(Get-OADUCReplicationSiteLink -Directory $Sample -Site Paris).Name | Should -Be @('DEFAULTIPSITELINK')
            @(Get-OADUCReplicationSiteLink -Directory $Sample -Transport SMTP).Count | Should -Be 0
            $Bridge = @(Get-OADUCReplicationSiteLinkBridge -Directory $Sample)
            $Bridge.Name | Should -Be 'Paris-Lyon'
            $Bridge.SiteLinks | Should -Be @('Datacenter-Lyon', 'DEFAULTIPSITELINK')
        }

        It 'Gives the servers and their NTDS Settings, and the connections, by hand or of the KCC' {
            $Servers = @(Get-OADUCReplicationServer -Directory $Sample)
            @($Servers.Name) | Should -Be @('DC01', 'DC02')
            $Servers[0].Computer | Should -Be 'CN=DC01,OU=Domain Controllers,DC=corp,DC=contoso,DC=com'
            $Servers[0].DnsHostName | Should -Be 'dc01.corp.contoso.com'
            @($Servers[0].IsDomainController, $Servers[0].IsGlobalCatalog, $Servers[0].IsReadOnly) | Should -Be @($true, $true, $false)
            $Servers[0].BridgeheadTransports | Should -Be @('IP')
            $Servers[0].NtdsSettingsDistinguishedName | Should -Be "CN=NTDS Settings,CN=DC01,CN=Servers,CN=Default-First-Site-Name,$Sites"
            $Connections = @(Get-OADUCReplicationConnection -Directory $Sample)
            @($Connections | ForEach-Object { "$($_.Server)<$($_.FromServer) $($_.IsGenerated) $($_.Transport)" }) | Should -Be @('DC01<DC02 True ', 'DC02<DC01 False ')
            "$($Connections[0].Schedule)" | Should -Be 'Once per hour'
            $Connections[1].Name | Should -Be 'From DC01 (by hand)'
            "$($Connections[1].Schedule)" | Should -Be 'Always'
            $Connections[1].FromSite | Should -Be 'Default-First-Site-Name'
            @(Get-OADUCReplicationConnection -Directory $Sample -ReplicatingServer DC02).Name | Should -Be @('From DC01 (by hand)')
            @(Get-OADUCReplicationConnection -Directory $Sample -FromServer DC02).Count | Should -Be 1
        }

        It 'Reads the topology once; ReadReplicationTopology reads it again' {
            $Directory = Import-OADUCDirectory -Path $SamplePath
            $First = $Directory.GetReplicationTopology()
            [object]::ReferenceEquals($First, $Directory.GetReplicationTopology()) | Should -BeTrue
            [object]::ReferenceEquals($First, $Directory.ReadReplicationTopology()) | Should -BeFalse
        }

        It 'Searches the entries of the configuration partition as a domain controller: by scope, filter and attributes' {
            @($Sample.SearchEntries($Sites, 'OneLevel', '(objectClass=*)', @('name'), @()).Name | Sort-Object) | Should -Be @('Default-First-Site-Name', 'Inter-Site Transports', 'Lyon', 'Paris', 'Subnets')
            $Lyon = @($Sample.SearchEntries("CN=Lyon,$Sites", 'Base', '', @('name', 'location'), @()))
            $Lyon.Count | Should -Be 1
            @($Lyon[0].Attributes.Keys | Sort-Object) | Should -Be @('location', 'name')
            $Lyon[0].ObjectClass | Should -BeNullOrEmpty -Because 'objectClass was not asked for'
            @($Sample.SearchEntries($Sites, 'Subtree', '(objectClass=nTDSConnection)', @(), @())).Count | Should -Be 2
            { $Sample.SearchEntries("CN=Nowhere,$Sites", 'Base', '', @(), @()) } | Should -Throw '*is not in the directory*'
            { $Sample.SearchEntries($Sites, 'Children', '', @(), @()) } | Should -Throw '*Base, OneLevel or Subtree*'
        }

        It 'Makes one site, Default-First-Site-Name, with the domain controllers, when the description has no sites' {
            $Path = Join-Path $TestDrive 'nosites.json'
            @{ domain = 'lab.example'; organizationalUnits = @(@{ name = 'Domain Controllers'; objects = @(@{ class = 'computer'; name = 'DC1'; domainController = $true; dnsHostName = 'dc1.lab.example' }, @{ class = 'computer'; name = 'WS1' }) }) } |
                ConvertTo-Json -Depth 6 | Set-Content -LiteralPath $Path
            $Directory = Import-OADUCDirectory -Path $Path
            $Topology = $Directory.GetReplicationTopology()
            @($Topology.Sites.Name) | Should -Be @('Default-First-Site-Name')
            @($Topology.Servers.Name) | Should -Be @('DC1')
            $Topology.Servers[0].DnsHostName | Should -Be 'dc1.lab.example'
            $Topology.Servers[0].IsGlobalCatalog | Should -BeTrue
            @($Topology.SiteLinks.Name) | Should -Be @('DEFAULTIPSITELINK')
            @($Topology.Transports.Name) | Should -Be @('IP', 'SMTP')
        }

        It 'Says what is wrong in the sites of a description: <Case>' -ForEach @(
            @{ Case = 'a subnet of a site it does not have'; Sites = @{ sites = @(@{ name = 'A' }); subnets = @(@{ name = '10.0.0.0/8'; site = 'B' }) }; Message = "*names the site 'B'*" }
            @{ Case = 'a wrong subnet'; Sites = @{ sites = @(@{ name = 'A' }); subnets = @(@{ name = '10.0.0.1/8' }) }; Message = '*not the address of its network*' }
            @{ Case = 'a bridge of a site link it does not have'; Sites = @{ sites = @(@{ name = 'A' }); siteLinks = @(@{ name = 'L'; sites = @('A') }); siteLinkBridges = @(@{ name = 'B'; siteLinks = @('M') }) }; Message = "*names the site link 'M'*" }
            @{ Case = 'a connection from a server that is not a domain controller'; Sites = @{ sites = @(@{ name = 'A'; servers = @(@{ name = 'S1'; connections = @(@{ from = 'S2' }) }) }) }; Message = "*from 'S2'*" }
            @{ Case = 'a site link of another transport'; Sites = @{ sites = @(@{ name = 'A' }); siteLinks = @(@{ name = 'L'; transport = 'RPC'; sites = @('A') }) }; Message = '*IP or SMTP*' }
        ) {
            $Path = Join-Path $TestDrive 'wrong.json'
            @{ domain = 'lab.example'; sites = $Sites } | ConvertTo-Json -Depth 8 | Set-Content -LiteralPath $Path
            { Import-OADUCDirectory -Path $Path } | Should -Throw $Message
        }
    }

    Describe 'Topology over LDAP' {
        BeforeAll {
            $Domain = 'DC=hardenbox,DC=labo'
            $Ldap = [OADUCLdapDirectory]::new('hardenbox.labo', $Domain, 'dc.hardenbox.labo', 'Samba AD')
            $LabSites = 'CN=Sites,CN=Configuration,DC=hardenbox,DC=labo'
            function New-TestEntry {
                param([string]$Dn, [hashtable]$Attributes)
                [pscustomobject]@{ DistinguishedName = $Dn; Attributes = $Attributes }
            }
        }
        BeforeEach {
            Mock New-OADUCDirectoryConnection { [pscustomobject]@{} | Add-Member -MemberType ScriptMethod -Name Dispose -Value { } -PassThru }
            Mock Write-OADUCLogEntry { }
            Mock Invoke-OADUCLdapSearch -ParameterFilter { $SearchBase -eq '' } {
                [pscustomobject]@{ DistinguishedName = ''; Attributes = @{
                        defaultnamingcontext = @('DC=hardenbox,DC=labo'); configurationnamingcontext = @('CN=Configuration,DC=hardenbox,DC=labo'); schemanamingcontext = @('CN=Schema,CN=Configuration,DC=hardenbox,DC=labo')
                        rootdomainnamingcontext = @('DC=hardenbox,DC=labo'); namingcontexts = @('DC=hardenbox,DC=labo', 'CN=Configuration,DC=hardenbox,DC=labo', 'CN=Schema,CN=Configuration,DC=hardenbox,DC=labo', 'DC=DomainDnsZones,DC=hardenbox,DC=labo', 'DC=ForestDnsZones,DC=hardenbox,DC=labo')
                    } }
            }
            # As Samba gives them: the names of the attributes in lower case.
            Mock Invoke-OADUCLdapSearch -ParameterFilter { $SearchBase -eq $LabSites } {
                $Site = "CN=Default-First-Site-Name,$LabSites"
                $Ntds = "CN=NTDS Settings,CN=DC,CN=Servers,$Site"
                $Link = (New-Object OADUCReplicationSchedule).ToBytes()
                $Link[20 + 24 + 9] = 0
                New-TestEntry $Site @{ objectclass = @('top', 'site'); name = @('Default-First-Site-Name'); whencreated = @('20261019080000.0Z') }
                New-TestEntry "CN=NTDS Site Settings,$Site" @{ objectclass = @('top', 'applicationSiteSettings', 'nTDSSiteSettings'); name = @('NTDS Site Settings'); intersitetopologygenerator = @($Ntds) }
                New-TestEntry "CN=DC,CN=Servers,$Site" @{ objectclass = @('top', 'server'); name = @('DC'); dnshostname = @('dc.hardenbox.labo'); serverreference = @('CN=DC,OU=Domain Controllers,DC=hardenbox,DC=labo') }
                New-TestEntry $Ntds @{ objectclass = @('top', 'applicationSettings', 'nTDSDSA'); name = @('NTDS Settings'); options = @('1') }
                New-TestEntry "CN=IP,CN=Inter-Site Transports,$LabSites" @{ objectclass = @('top', 'interSiteTransport'); name = @('IP') }
                New-TestEntry "CN=SMTP,CN=Inter-Site Transports,$LabSites" @{ objectclass = @('top', 'interSiteTransport'); name = @('SMTP'); options = @('1') }
                New-TestEntry "CN=DEFAULTIPSITELINK,CN=IP,CN=Inter-Site Transports,$LabSites" @{ objectclass = @('top', 'siteLink'); name = @('DEFAULTIPSITELINK'); sitelist = @($Site); cost = @('100'); replinterval = @('180'); schedule = @(, $Link) }
                New-TestEntry "CN=10.0.0.0/24,CN=Subnets,$LabSites" @{ objectclass = @('top', 'subnet'); name = @('10.0.0.0/24'); siteobject = @($Site) }
            }
        }

        It 'Reads the topology of a Samba AD forest in one search below CN=Sites, the schedules as bytes' {
            $Topology = $Ldap.GetReplicationTopology()
            $Topology.SitesDistinguishedName | Should -Be $LabSites
            @($Topology.Sites.Name) | Should -Be @('Default-First-Site-Name')
            $Topology.Sites[0].InterSiteTopologyGenerator | Should -Be 'DC'
            $Topology.Sites[0].Subnets | Should -Be @('10.0.0.0/24')
            $Topology.Sites[0].WhenCreated | Should -Be ([datetime]::new(2026, 10, 19, 8, 0, 0, [DateTimeKind]::Utc))
            $Topology.Servers[0].IsGlobalCatalog | Should -BeTrue
            $Topology.Servers[0].Computer | Should -Be 'CN=DC,OU=Domain Controllers,DC=hardenbox,DC=labo'
            $Topology.SiteLinks[0].Schedule.GetHour(1, 9) | Should -Be 0
            $Topology.SiteLinks[0].Sites | Should -Be @('Default-First-Site-Name')
            $Topology.Transports[1].IgnoreSchedules | Should -BeTrue
            @($Topology.Connections).Count | Should -Be 0 -Because 'a forest of one domain controller has no connection'
            Should -Invoke Invoke-OADUCLdapSearch -Times 1 -Exactly -ParameterFilter { $SearchBase -eq $LabSites -and $Scope -eq 'Subtree' -and $BinaryAttribute -contains 'schedule' -and $Attribute -contains 'siteList' }
            $null = $Ldap.GetNamingContexts()
            Should -Invoke Invoke-OADUCLdapSearch -Times 1 -Exactly -ParameterFilter { $SearchBase -eq '' } -Because 'the naming contexts are read once'
        }
    }
}
