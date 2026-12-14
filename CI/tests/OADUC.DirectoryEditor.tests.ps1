#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.5.0' }

# The Directory Editor (Show-OADUCDirectoryEditor, Get-OADUCDirectoryEntry), the equivalent of ADSI
# Edit: the entries of every naming context of a directory in memory, the tree of its naming
# contexts read as it is opened, the changes of its entries and their guards (the schema never
# written, the objects the system protects).
BeforeDiscovery {
    $ModuleManifest = Join-Path $PSScriptRoot '..' '..' 'OADUC' 'OADUC.psd1'
    Get-Module OADUC | Remove-Module -Force
    Import-Module $ModuleManifest -Force
}

InModuleScope -ModuleName OADUC {
    BeforeAll {
        $SamplePath = Join-Path $PSScriptRoot '..' '..' 'OADUC' 'Samples' 'Directory.sample.json'
        $Domain = 'DC=corp,DC=contoso,DC=com'
        $Configuration = "CN=Configuration,$Domain"
        $Schema = "CN=Schema,$Configuration"
    }

    Describe 'Entries of every naming context of a directory in memory' {
        BeforeEach { $Directory = Import-OADUCDirectory -Path $SamplePath }

        It 'Gives the containers and the objects of the domain as entries, not the other naming contexts below it' {
            $Children = @(Get-OADUCDirectoryEntry -Directory $Directory -SearchBase Default -Scope OneLevel -Property name, objectClass)
            @($Children.DistinguishedName) | Should -Contain "CN=Users,$Domain"
            @($Children.DistinguishedName) | Should -Not -Contain $Configuration -Because 'the configuration is a naming context of its own'
            @($Children.DistinguishedName) | Should -Not -Contain "DC=DomainDnsZones,$Domain"
            @($Children | Where-Object DistinguishedName -EQ "CN=Users,$Domain").ObjectClass | Should -Be 'container'
            $Alice = @(Get-OADUCDirectoryEntry -Directory $Directory -SearchBase Default -Scope Subtree -Filter '(&(objectClass=user)(sAMAccountName=Administrator))')
            $Alice.Count | Should -Be 1
            $Alice[0].GetValue('sAMAccountName') | Should -Be 'Administrator'
        }

        It 'Makes the schema when it is first searched: the classes and attributes OADUC knows' {
            $Directory.MemoryEntries.ContainsKey($Schema) | Should -BeFalse -Because 'the sample imports faster without it'
            $User = @(Get-OADUCDirectoryEntry -Directory $Directory -SearchBase Schema -Scope OneLevel -Filter '(lDAPDisplayName=user)')
            $User.Count | Should -Be 1
            $User[0].ObjectClass | Should -Be 'classSchema'
            [guid]::new([byte[]]$User[0].GetValue('schemaIDGUID')) | Should -Be ([guid]'bf967aba-0de6-11d0-a285-00aa003049e2')
            (Get-OADUCDirectoryEntry -Directory $Directory -SearchBase Schema).ObjectClass | Should -Be 'dMD'
        }

        It 'Searches the configuration by its name; refuses a base that is not there' {
            @(Get-OADUCDirectoryEntry -Directory $Directory -SearchBase Configuration -Scope OneLevel).Name | Should -Contain 'Sites'
            Get-OADUCDirectoryEntry -Directory $Directory -SearchBase "CN=Nowhere,$Configuration" -ErrorAction SilentlyContinue -ErrorVariable Missing
            "$Missing" | Should -BeLike '*is not in the directory*'
        }
    }

    Describe 'The tree of the Directory Editor' {
        BeforeEach { $Directory = Import-OADUCDirectory -Path $SamplePath }

        It 'Has the naming contexts as its roots, those ADSI Edit names first' {
            $Roots = New-OADUCDirectoryEditorTree -NamingContexts $Directory.GetNamingContexts() -Server 'dc01'
            @($Roots.Header) | Should -Be @('Default naming context [dc01]', 'Configuration [dc01]', 'Schema [dc01]', "DC=DomainDnsZones,$Domain", "DC=ForestDnsZones,$Domain")
            @($Roots[0].Children.Tag.Kind) | Should -Be @('Placeholder') -Because 'a node is read when it is opened'
        }

        It 'Reads the children of a node once, its placeholder replaced; its rows by name' {
            $Root = (New-OADUCDirectoryEditorTree -NamingContexts $Directory.GetNamingContexts())[1]
            $Entries = Read-OADUCDirectoryEditorNode -Directory $Directory -Node $Root
            @($Root.Children.Header) | Should -Be @('CN=Sites')
            $Root.Tag.Loaded | Should -BeTrue
            $Rows = @(Get-OADUCDirectoryEditorRow -Entry $Entries -Context 'Configuration')
            @($Rows[0].Name, $Rows[0].Class, $Rows[0].DistinguishedName) | Should -Be @('CN=Sites', 'sitesContainer', "CN=Sites,$Configuration")
            $Sites = $Root.Children[0]
            $null = Read-OADUCDirectoryEditorNode -Directory $Directory -Node $Sites
            @($Sites.Children.Header) | Should -Be @('CN=Default-First-Site-Name', 'CN=Inter-Site Transports', 'CN=Lyon', 'CN=Paris', 'CN=Subnets')
            Get-OADUCDirectoryEntryIcon -ObjectClass 'site' | Should -Be 'location'
        }

        It 'Gives the Attribute Editor and the Security of an entry of the configuration' {
            $Sheet = New-OADUCDirectoryEntrySheet -Directory $Directory -DistinguishedName "CN=Lyon,CN=Sites,$Configuration"
            @($Sheet.Pages.Name) | Should -Be @('Attributes', 'Security')
            $Sheet.ObjectClass | Should -Be 'site'
            @($Sheet.Pages[0].Fields | Where-Object Label -EQ 'location').Value | Should -Be 'FR/Lyon'
        }

        It 'Changes an attribute of an entry of the configuration in memory, and writes it to the audit log' {
            Mock Write-OADUCAuditEntry { }
            $Item = $Directory.FindObject("CN=Lyon,CN=Sites,$Configuration")
            $Directory.SetAttributes($Item, @{ location = 'FR/Lyon/Part-Dieu' }, @{}, @{})
            (Get-OADUCReplicationSite -Directory $Directory -Name Lyon).Location | Should -Be 'FR/Lyon/Part-Dieu'
            Should -Invoke Write-OADUCAuditEntry -Times 1 -Exactly -ParameterFilter { $Action -eq 'SetAttributes' -and $Target -eq "CN=Lyon,CN=Sites,$Configuration" }
        }
    }
}
