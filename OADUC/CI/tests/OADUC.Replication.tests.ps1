#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.5.0' }

# The replication forced between two domain controllers, one object replicated, and a DNS zone moved
# to another partition while both answer its names. Against a throwaway domain only
# (CI/Start-SambaReplicationLab.sh makes one): OADUC_TEST_REPLICATION_SERVERS has the names of its two
# domain controllers, 'dc1.repl.test,dc2.repl.test', and the account has a Kerberos ticket of its
# administrator. These tests make and delete objects and zones at the root of the domain.
BeforeDiscovery {
    $ModuleManifest = Join-Path $PSScriptRoot '..' '..' '..' 'HMAD' 'HMAD.psd1'
    Get-Module HMAD | Remove-Module -Force
    Import-Module $ModuleManifest -Force
    $Run = @("$env:OADUC_TEST_REPLICATION_SERVERS" -split ',' | Where-Object { $_ }).Count -eq 2
}

Describe 'Replication between two domain controllers' -Skip:(-not $Run) {
    BeforeAll {
        $First, $Second = "$env:OADUC_TEST_REPLICATION_SERVERS" -split ',' | ForEach-Object Trim
        $FirstName, $SecondName = $First, $Second | ForEach-Object { ($_ -split '\.')[0].ToUpperInvariant() }
        $Read = Get-OADUCDirectory -Server $First
        $Domain = $Read.Domain.DistinguishedName
        $Unit = "OADUC-Replication-$PID"
        $ZoneName = "oaduc-moved.$($Read.DomainName)"
        # The answer of the DNS server of a domain controller
        function Get-TestDnsAnswer {
            param([string]$Server, [string]$Name, [string]$Type = 'A')
            @(dig +short +time=2 +tries=1 $Type $Name "@$Server" | Where-Object { $_ -and $_ -notlike ';*' } | Sort-Object)
        }
        function Get-TestPartition {
            param([string]$Server)
            @(Get-OADUCDnsZone -Directory (Get-OADUCDirectory -Server $Server) -Name $ZoneName | ForEach-Object { $_.Partition })
        }
    }
    AfterAll {
        if ($Read) {
            Get-ADOrganizationalUnit -Filter "Name -like 'OADUC-Replication-*'" -Server $First | Remove-ADOrganizationalUnit -Recursive -Confirm:$false
            foreach ($Left in Get-OADUCDnsZone -Directory (Get-OADUCDirectory -Server $First) -Name $ZoneName) { Remove-OADUCDnsZone -Directory (Get-OADUCDirectory -Server $First) -Zone $Left -Confirm:$false }
        }
    }

    It 'Replicates every naming context of every domain controller' {
        $Result = @(Sync-OADUCReplication -Directory $Read)
        @($Result | Where-Object Status -NE 'Success' | ForEach-Object { "$_ $($_.Message)" }) | Should -BeNullOrEmpty
        @($Result | ForEach-Object { "$($_.Source)>$($_.Destination)" } | Sort-Object -Unique) | Should -Be @("$FirstName>$SecondName", "$SecondName>$FirstName")
        @($Result.Partition | Sort-Object -Unique).Count | Should -BeGreaterOrEqual 5 -Because 'the schema, the configuration, the domain and the two partitions of the DNS'
    }

    It 'Brings a change to the other domain controller at once' {
        New-ADOrganizationalUnit -Name $Unit -Path $Domain -ProtectedFromAccidentalDeletion $false -Server $First
        $Result = @(Sync-OADUCReplication -Directory $Read -DomainController $Second -Source $First -Partition $Domain)
        @($Result.Status) | Should -Be @('Success')
        (Get-ADOrganizationalUnit -Identity "OU=$Unit,$Domain" -Server $Second).Name | Should -Be $Unit
    }

    It 'Replicates one object with Sync-ADObject, by its name or from the pipeline' {
        New-ADUser -Name 'repl1' -SamAccountName 'repl1' -Path "OU=$Unit,$Domain" -Server $First
        Sync-ADObject -Object "CN=repl1,OU=$Unit,$Domain" -Source $First -Destination $Second
        (Get-ADUser -Identity 'repl1' -Server $Second).Name | Should -Be 'repl1'
        Set-ADUser -Identity 'repl1' -Description 'changed' -Server $First
        (Get-ADUser -Identity 'repl1' -Server $First | Sync-ADObject -Destination $Second -PassThru).DistinguishedName | Should -Be "CN=repl1,OU=$Unit,$Domain"
        (Get-ADUser -Identity 'repl1' -Properties Description -Server $Second).Description | Should -Be 'changed'
        { Sync-ADObject -Object "CN=repl1,OU=$Unit,$Domain" -Source 'nowhere' -Destination $Second -ErrorAction Stop } | Should -Throw "*'nowhere' is not a domain controller*"
    }

    It 'Moves a DNS zone to each partition, with its records: both domain controllers answer it, neither has it twice' {
        $null = New-OADUCDnsZone -Directory $Read -Name $ZoneName -DynamicUpdate None
        $null = Add-OADUCDnsRecord -Directory $Read -Zone $ZoneName -Name 'www' -Type A -Data '10.99.7.1' -TimeToLive 1
        $null = Add-OADUCDnsRecord -Directory $Read -Zone $ZoneName -Name '_sip._tcp' -Type SRV -Data "sip.$ZoneName" -Port 5060 -TimeToLive 1
        $Before = @(Get-OADUCDnsRecord -Directory $Read -Zone $ZoneName | ForEach-Object { "$($_.Name) $($_.Type) $($_.Data) $($_.TimeToLive)" } | Sort-Object)
        foreach ($Partition in 'Forest', 'Legacy', 'Domain') {
            $Directory = Get-OADUCDirectory -Server $First
            $Moved = Move-OADUCDnsZone -Directory $Directory -Zone $ZoneName -Partition $Partition -PassThru -Confirm:$false -WarningAction SilentlyContinue
            $Moved.Partition | Should -Be $Partition
            foreach ($Server in $First, $Second) {
                Get-TestPartition $Server | Should -Be @($Partition) -Because "$Server has the zone in its new partition only"
                Get-TestDnsAnswer $Server "www.$ZoneName" | Should -Be @('10.99.7.1') -Because "$Server answers it after its move to $Partition"
            }
            @(Get-OADUCDnsRecord -Directory (Get-OADUCDirectory -Server $Second) -Zone $ZoneName | ForEach-Object { "$($_.Name) $($_.Type) $($_.Data) $($_.TimeToLive)" } | Sort-Object) | Should -Be $Before
        }
        # Written where it is now
        $null = Add-OADUCDnsRecord -Directory (Get-OADUCDirectory -Server $First) -Zone $ZoneName -Name 'after' -Type A -Data '10.99.7.2' -TimeToLive 1
        Get-TestDnsAnswer $First "after.$ZoneName" | Should -Be @('10.99.7.2')
    }

    It 'Does not convert a zone of a DNS server of Samba, and changes nothing' {
        { Convert-OADUCDnsZone -Directory (Get-OADUCDirectory -Server $First) -Zone $ZoneName -ZoneFile 'moved.dns' -Confirm:$false -ErrorAction Stop } | Should -Throw '*domain controller of Samba*Nothing was changed*'
        Get-TestPartition $First | Should -Be @('Domain')
        Get-TestDnsAnswer $First "www.$ZoneName" | Should -Be @('10.99.7.1')
    }
}
