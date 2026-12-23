#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.5.0' }

# The Directory Editor (Show-OADUCDirectoryEditor, Get-OADUCDirectoryEntry), the equivalent of ADSI
# Edit: the entries of every naming context of a directory in memory, the tree of its naming
# contexts read as it is opened, the changes of its entries and their guards (the schema never
# written, the objects the system protects).
BeforeDiscovery {
    $ModuleManifest = Join-Path $PSScriptRoot '..' '..' '..' 'HMAD' 'HMAD.psd1'
    Get-Module HMAD | Remove-Module -Force
    Import-Module $ModuleManifest -Force
}

InModuleScope -ModuleName HMAD {
    BeforeAll {
        $SamplePath = Join-Path $PSScriptRoot '..' '..' '..' 'HMAD' 'OADUC' 'Samples' 'Directory.sample.json'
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

    Describe 'Changes of the Directory Editor in memory' {
        BeforeEach {
            $Directory = Import-OADUCDirectory -Path $SamplePath
            Mock Write-OADUCAuditEntry { }
        }

        It 'Never writes the schema; leaves the heads of the naming contexts as they are' {
            $null = @(Get-OADUCDirectoryEntry -Directory $Directory -SearchBase Schema -Scope OneLevel)
            $Guard = Get-OADUCDirectoryEntryGuard -Directory $Directory -DistinguishedName "CN=user,$Schema"
            @($Guard.Delete, $Guard.Rename, $Guard.Move) | Should -Be @($false, $false, $false)
            $Guard.Reason | Should -Be 'The schema is read only here.'
            { New-OADUCDirectoryEditorEntry -Directory $Directory -Parent $Schema -ObjectClass container -Name Nope } | Should -Throw 'The schema is read only here.'
            { $Directory.ChangeEntries('SetAttributes', "CN=user,$Schema", 'classSchema', 'user', [hashtable[]]@(New-OADUCEntryChange -Kind Delete -DistinguishedName "CN=user,$Schema"), @{}) } | Should -Throw '*schema is read only*'
            @(Get-OADUCDirectoryEntryChildClass -Directory $Directory -Parent $Schema) | Should -BeNullOrEmpty
            $Head = Get-OADUCDirectoryEntryGuard -Directory $Directory -DistinguishedName $Configuration
            @($Head.Delete, $Head.Rename, $Head.Move) | Should -Be @($false, $false, $false)
            Should -Invoke Write-OADUCAuditEntry -Times 0 -Exactly
        }

        It 'Offers no delete nor move of an entry the system protects (systemFlags, isCriticalSystemObject)' {
            $Lyon = "CN=Lyon,CN=Sites,$Configuration"
            $Guard = Get-OADUCDirectoryEntryGuard -Directory $Directory -DistinguishedName $Lyon
            @($Guard.Delete, $Guard.Rename, $Guard.Move) | Should -Be @($true, $true, $true)
            # FLAG_DISALLOW_DELETE and FLAG_CONFIG_ALLOW_RENAME (0xC0000000, as the directory keeps it): renamed, neither deleted nor moved.
            $Directory.MemoryEntries[$Lyon].Attributes['systemFlags'] = [object[]]@('-1073741824')
            $Guard = Get-OADUCDirectoryEntryGuard -Directory $Directory -DistinguishedName $Lyon
            @($Guard.Delete, $Guard.Rename, $Guard.Move) | Should -Be @($false, $true, $false)
            { Remove-OADUCDirectoryEditorEntry -Directory $Directory -DistinguishedName $Lyon } | Should -Throw 'The system protects this entry (systemFlags).'
            $null = $Directory.MemoryEntries[$Lyon].Attributes.Remove('systemFlags')
            $Directory.MemoryEntries[$Lyon].Attributes['isCriticalSystemObject'] = [object[]]@('TRUE')
            $Guard = Get-OADUCDirectoryEntryGuard -Directory $Directory -DistinguishedName $Lyon
            @($Guard.Delete, $Guard.Rename, $Guard.Move) | Should -Be @($false, $false, $false)
            { Move-OADUCDirectoryEditorEntry -Directory $Directory -DistinguishedName $Lyon -Target $Configuration } | Should -Throw '*isCriticalSystemObject*'
        }

        It 'Creates, renames, moves and deletes entries of the configuration; a tree delete with what is below it' {
            @(Get-OADUCDirectoryEntryChildClass -Directory $Directory -Parent $Configuration) | Should -Contain 'container'
            $Box = New-OADUCDirectoryEditorEntry -Directory $Directory -Parent $Configuration -ObjectClass container -Name 'OADUC Box'
            $Box | Should -Be "CN=OADUC Box,$Configuration"
            $Child = New-OADUCDirectoryEditorEntry -Directory $Directory -Parent $Configuration -ObjectClass container -Name 'OADUC Child'
            { New-OADUCDirectoryEditorEntry -Directory $Directory -Parent $Configuration -ObjectClass container -Name 'OADUC Box' } | Should -Throw
            $Renamed = Rename-OADUCDirectoryEditorEntry -Directory $Directory -DistinguishedName $Box -NewName 'OADUC Boxes'
            $Renamed | Should -Be "CN=OADUC Boxes,$Configuration"
            $Moved = Move-OADUCDirectoryEditorEntry -Directory $Directory -DistinguishedName $Child -Target $Renamed
            $Moved | Should -Be "CN=OADUC Child,CN=OADUC Boxes,$Configuration"
            { Move-OADUCDirectoryEditorEntry -Directory $Directory -DistinguishedName $Renamed -Target $Moved } | Should -Throw '*cannot be moved to itself, nor below itself.'
            { Move-OADUCDirectoryEditorEntry -Directory $Directory -DistinguishedName $Renamed -Target $Domain } | Should -Throw 'An entry is moved within its naming context only.'
            Get-OADUCDirectoryEntryChildCount -Directory $Directory -DistinguishedName $Renamed | Should -Be 1
            Remove-OADUCDirectoryEditorEntry -Directory $Directory -DistinguishedName $Renamed
            $Directory.MemoryEntries.ContainsKey($Renamed) | Should -BeFalse
            $Directory.MemoryEntries.ContainsKey($Moved) | Should -BeFalse -Because 'a tree delete deletes what is below it'
            Should -Invoke Write-OADUCAuditEntry -Times 2 -Exactly -ParameterFilter { $Action -eq 'NewDirectoryObject' }
            Should -Invoke Write-OADUCAuditEntry -Times 1 -Exactly -ParameterFilter { $Action -eq 'RenameObject' -and $Details.To -eq "CN=OADUC Boxes,$Configuration" }
            Should -Invoke Write-OADUCAuditEntry -Times 1 -Exactly -ParameterFilter { $Action -eq 'MoveObject' }
            Should -Invoke Write-OADUCAuditEntry -Times 1 -Exactly -ParameterFilter { $Action -eq 'RemoveObject' -and $Details.Below -eq 1 }
        }

        It 'Changes the containers and objects of the domain as the console of the users and computers' {
            $Ou = @(Get-OADUCDirectoryEntry -Directory $Directory -SearchBase Default -Scope OneLevel -Filter '(objectClass=organizationalUnit)')[0].DistinguishedName
            $New = Rename-OADUCDirectoryEditorEntry -Directory $Directory -DistinguishedName $Ou -NewName 'OADUC Renamed'
            $New | Should -Be "OU=OADUC Renamed,$Domain"
            $Directory.FindContainer($New) | Should -Not -BeNullOrEmpty
            { New-OADUCDirectoryEditorEntry -Directory $Directory -Parent $Domain -ObjectClass container -Name Nope } | Should -Throw 'In memory, the objects of the domain are made from the console of the users and computers.'
        }
    }

    Describe 'Changes of the Directory Editor over LDAP' {
        BeforeAll {
            $Ldap = [OADUCLdapDirectory]::new('hardenbox.labo', 'DC=hardenbox,DC=labo', 'dc.hardenbox.labo', 'Samba AD')
            $LabConfiguration = 'CN=Configuration,DC=hardenbox,DC=labo'
            function New-TestConnection {
                [pscustomobject]@{} | Add-Member -MemberType ScriptMethod -Name Dispose -Value { } -PassThru |
                    Add-Member -MemberType ScriptMethod -Name SendRequest -Value { param($Request) $script:Requests.Add($Request) } -PassThru
            }
        }
        BeforeEach {
            $script:Requests = [System.Collections.Generic.List[object]]::new()
            Mock New-OADUCDirectoryConnection { New-TestConnection }
            Mock Write-OADUCAuditEntry { }
            Mock Write-OADUCLogEntry { }
            Mock Invoke-OADUCLdapSearch -ParameterFilter { $SearchBase -eq '' } {
                [pscustomobject]@{ DistinguishedName = ''; Attributes = @{
                        defaultnamingcontext = @('DC=hardenbox,DC=labo'); configurationnamingcontext = @('CN=Configuration,DC=hardenbox,DC=labo'); schemanamingcontext = @('CN=Schema,CN=Configuration,DC=hardenbox,DC=labo')
                        namingcontexts = @('DC=hardenbox,DC=labo', 'CN=Configuration,DC=hardenbox,DC=labo', 'CN=Schema,CN=Configuration,DC=hardenbox,DC=labo')
                    } }
            }
            # The schema: container (cn, must have cn), its parent top.
            Mock Invoke-OADUCLdapSearch -ParameterFilter { $SearchBase -eq 'CN=Schema,CN=Configuration,DC=hardenbox,DC=labo' -and $Filter -like '*lDAPDisplayName=container*' } {
                [pscustomobject]@{ DistinguishedName = 'CN=Container,CN=Schema,CN=Configuration,DC=hardenbox,DC=labo'; Attributes = @{ objectclass = @('top', 'classSchema'); rdnattid = @('cn'); systemmustcontain = @('cn'); subclassof = @('top') } }
            }
            # A test container of the configuration, with one entry below it.
            Mock Invoke-OADUCLdapSearch -ParameterFilter { $SearchBase -eq 'CN=OADUC Test,CN=Configuration,DC=hardenbox,DC=labo' } {
                [pscustomobject]@{ DistinguishedName = 'CN=OADUC Test,CN=Configuration,DC=hardenbox,DC=labo'; Attributes = @{ objectclass = @('top', 'container') } }
                if ($Scope -eq 'Subtree') { [pscustomobject]@{ DistinguishedName = 'CN=Child,CN=OADUC Test,CN=Configuration,DC=hardenbox,DC=labo'; Attributes = @{ objectclass = @('top', 'container') } } }
            }
            Mock Invoke-OADUCLdapSearch -ParameterFilter { $SearchBase -eq 'CN=Configuration,DC=hardenbox,DC=labo' } {
                [pscustomobject]@{ DistinguishedName = 'CN=Configuration,DC=hardenbox,DC=labo'; Attributes = @{ objectclass = @('top', 'configuration'); allowedchildclasseseffective = @('container', 'site') } }
            }
        }

        It 'Creates an entry of the class the domain controller allows, with what its schema says it must have' {
            @(Get-OADUCDirectoryEntryChildClass -Directory $Ldap -Parent $LabConfiguration) | Should -Be @('container', 'site')
            (Get-OADUCDirectoryEntryMandatory -Directory $Ldap -ObjectClass container).RdnAttribute | Should -Be 'cn'
            New-OADUCDirectoryEditorEntry -Directory $Ldap -Parent $LabConfiguration -ObjectClass container -Name 'OADUC Test' | Should -Be "CN=OADUC Test,$LabConfiguration"
            @($script:Requests | ForEach-Object { $_.GetType().Name }) | Should -Be @('AddRequest')
            $script:Requests[0].DistinguishedName | Should -Be "CN=OADUC Test,$LabConfiguration"
            Should -Invoke Write-OADUCAuditEntry -Times 1 -Exactly -ParameterFilter { $Action -eq 'NewDirectoryObject' -and $ObjectClass -eq 'container' }
        }

        It 'Renames with a ModifyDN request; deletes with the tree delete control what holds entries' {
            Rename-OADUCDirectoryEditorEntry -Directory $Ldap -DistinguishedName "CN=OADUC Test,$LabConfiguration" -NewName 'OADUC Tests' | Should -Be "CN=OADUC Tests,$LabConfiguration"
            $script:Requests[0].GetType().Name | Should -Be 'ModifyDNRequest'
            $script:Requests[0].NewName | Should -Be 'CN=OADUC Tests'
            Remove-OADUCDirectoryEditorEntry -Directory $Ldap -DistinguishedName "CN=OADUC Test,$LabConfiguration"
            $script:Requests[1].GetType().Name | Should -Be 'DeleteRequest'
            @($script:Requests[1].Controls | ForEach-Object { $_.GetType().Name }) | Should -Contain 'TreeDeleteControl'
            Should -Invoke Write-OADUCAuditEntry -Times 1 -Exactly -ParameterFilter { $Action -eq 'RemoveObject' -and $Details.Below -eq 1 }
        }

        It 'Refuses to write the schema before any request' {
            { New-OADUCDirectoryEditorEntry -Directory $Ldap -Parent "CN=Schema,$LabConfiguration" -ObjectClass container -Name Nope } | Should -Throw 'The schema is read only here.'
            $script:Requests.Count | Should -Be 0
        }
    }
}
