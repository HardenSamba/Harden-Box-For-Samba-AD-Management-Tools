#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.5.0' }

# How a console is opened on a domain given by its name, and reads it again or another one: the same
# account, LDAPS and port. Nothing is read: the directories are mocked.
BeforeDiscovery {
    $ModuleManifest = Join-Path $PSScriptRoot '..' '..' 'HMAD' 'HMAD.psd1'
    Get-Module HMAD | Remove-Module -Force
    Import-Module $ModuleManifest -Force
}

InModuleScope -ModuleName HMAD {
    # Every command that opens a console, the tools of Start-HMAD and the others.
    $Commands = @((Get-Module HMAD).ExportedFunctions.Keys | Where-Object { $_ -like 'Show-*' } | Sort-Object | ForEach-Object { @{ Command = $_ } })

    BeforeAll {
        $script:Secret = [pscredential]::new('CONTOSO\admin', [securestring]::new())
        function New-TestDirectory {
            param([string]$Domain = 'contoso.com', [switch]$Gpo)
            $Dn = 'DC=' + ($Domain -replace '\.', ',DC=')
            if ($Gpo) { [GPOToolsLdapDirectory]::new($Domain, $Dn, "dc1.$Domain", 'Samba AD') } else { [OADUCLdapDirectory]::new($Domain, $Dn, "dc1.$Domain", 'Samba AD') }
        }
        # A table as text, its keys sorted.
        function Get-TestText { param([hashtable]$Table) @($Table.Keys | Sort-Object | ForEach-Object { "$_=$(if ($Table[$_] -is [pscredential]) { $Table[$_].UserName } else { $Table[$_] })" }) -join ' ' }
    }

    Describe 'The parameters a console reads its domain with' {
        It 'Keeps the account, LDAPS and the port, for the same domain controller, another one or another domain: <Side>' -ForEach @(@{ Side = 'GPO console'; Gpo = $true }, @{ Side = 'AD editor'; Gpo = $false }) {
            $Directory = New-TestDirectory -Gpo:$Gpo
            Get-TestText (Get-HMADConnectionParameter -Directory $Directory) | Should -Be 'Server=dc1.contoso.com'
            $Directory.Credential = $script:Secret
            $Directory.UseSsl = $true
            $Directory.Port = 1636
            $Account = 'Credential=CONTOSO\admin {0} UseSsl=True'
            Get-TestText (Get-HMADConnectionParameter -Directory $Directory) | Should -Be ($Account -f 'Port=1636 Server=dc1.contoso.com')
            Get-TestText (Get-HMADConnectionParameter -Directory $Directory -Server 'dc2.contoso.com') | Should -Be ($Account -f 'Port=1636 Server=dc2.contoso.com')
            Get-TestText (Get-HMADConnectionParameter -Directory $Directory -DomainName 'fabrikam.com') | Should -Be ('Credential=CONTOSO\admin DomainName=fabrikam.com Port=1636 UseSsl=True')
            Get-TestText (Get-HMADConnectionParameter -Directory $Directory -DomainName 'fabrikam.com' -Server 'dc9.fabrikam.com') | Should -Be 'Credential=CONTOSO\admin DomainName=fabrikam.com Port=1636 Server=dc9.fabrikam.com UseSsl=True'
        }

        It 'Uses what the console was opened with, when it has no domain yet or the sample directory' {
            $Opened = @{ DomainName = 'contoso.com'; Credential = $script:Secret; UseSsl = [switch]$true }
            Get-TestText (Get-HMADConnectionParameter -DomainParameters $Opened) | Should -Be 'Credential=CONTOSO\admin DomainName=contoso.com UseSsl=True'
            Get-TestText (Get-HMADConnectionParameter -Directory ([OADUCDirectory]::new('sample.labo')) -DomainParameters $Opened -Server 'dc2.contoso.com') | Should -Be 'Credential=CONTOSO\admin Server=dc2.contoso.com UseSsl=True'
            Get-TestText (Get-HMADConnectionParameter -DomainParameters $Opened -DomainName 'fabrikam.com') | Should -Be 'Credential=CONTOSO\admin DomainName=fabrikam.com UseSsl=True'
            (Get-HMADConnectionParameter).Count | Should -Be 0
            $Opened.Count | Should -Be 3 -Because 'the table of the console is not changed'
        }

        It 'Names the domain: the one given, else the domain controller, else the one of the computer' {
            Mock Get-PSGPOPlatform { [pscustomobject]@{ DomainName = 'corp.contoso.com' } }
            Get-HMADConnectionName -DomainParameters @{ DomainName = 'fabrikam.com.'; Server = 'dc9.fabrikam.com' } | Should -Be 'fabrikam.com'
            Get-HMADConnectionName -DomainParameters @{ Server = 'dc9.fabrikam.com' } | Should -Be 'dc9.fabrikam.com'
            Get-HMADConnectionName -DomainParameters @{} | Should -Be 'corp.contoso.com'
            Get-HMADConnectionName | Should -Be 'corp.contoso.com'
        }

        It 'Puts the configuration of the page shown in use, whichever side it is of' {
            Mock Read-PSGPOSysvolItem { [System.Text.Encoding]::UTF8.GetBytes("@{ NewGpo = @{ Status = 'UserOnly' } }") | Write-Output -NoEnumerate }
            Mock Read-OADUCSysvolItem { [System.Text.Encoding]::UTF8.GetBytes("@{ Log = @{ Level = 'Error' } }") | Write-Output -NoEnumerate }
            try {
                Use-HMADDirectoryConfiguration -Directory (New-TestDirectory -Gpo)
                (Get-PSGPOConfigurationData).NewGpo.Status | Should -Be 'UserOnly'
                (Get-OADUCConfigurationData).Log.Level | Should -Be 'Warning'
                Use-HMADDirectoryConfiguration -Directory (New-TestDirectory)
                (Get-OADUCConfigurationData).Log.Level | Should -Be 'Error'
                Use-HMADDirectoryConfiguration -Directory $null
                (Get-OADUCConfigurationData).Log.Level | Should -Be 'Error' -Because 'a page without a domain changes nothing'
            } finally {
                Use-PSGPODomainConfiguration -Directory $null
                Use-OADUCDomainConfiguration -Directory $null
            }
        }

        It 'Reads another domain for the GPO console, with its account, and leaves its directory as it is' {
            Mock Get-PSGPODirectory { $script:Asked = @{} + $PesterBoundParameters; New-TestDirectory -Domain 'fabrikam.com' -Gpo }
            $Directory = New-TestDirectory -Gpo
            $Directory.Credential = $script:Secret
            $Directory.UseSsl = $true
            (Read-PSGPODirectoryFromDomain -Directory $Directory -DomainName 'fabrikam.com').DomainName | Should -Be 'fabrikam.com'
            $script:Asked.DomainName | Should -Be 'fabrikam.com'
            $script:Asked.ContainsKey('Server') | Should -BeFalse
            $script:Asked.Credential.UserName | Should -Be 'CONTOSO\admin'
            $Directory.DomainName | Should -Be 'contoso.com'
        }
    }

    Describe 'A tool opened on a domain given by its name' {
        BeforeEach {
            $script:Asked = [System.Collections.Generic.List[string]]::new()
            $script:Opened = $null
            Mock Open-HMADConsole { $script:Opened = $Parameter }
            # Not in a domain: nothing but -DomainName says what to open.
            foreach ($Each in 'PSGPO', 'OADUC') { Mock "Get-${Each}Platform" { [pscustomobject]@{ DomainName = $null } } }
            Mock Get-PSGPODirectory { $script:Asked.Add("$DomainName|$Server|$UseSsl"); New-TestDirectory -Domain 'fabrikam.com' -Gpo }
            Mock Get-OADUCDirectory { $script:Asked.Add("$DomainName|$Server|$UseSsl"); New-TestDirectory -Domain 'fabrikam.com' }
            Mock Connect-PSGPOPasswordPolicyStore { $script:Asked.Add("$DomainName|$Server|$UseSsl"); [GPOToolsPasswordPolicyStore]::new('fabrikam.com') }
            Mock Import-PSGPOPasswordPolicyStore { throw 'The sample is not for a domain given.' }
            Mock Import-OADUCDirectory { throw 'The sample is not for a domain given.' }
            Mock Import-PSGPODirectory { throw 'The sample is not for a domain given.' }
            Mock Initialize-PSGPODomainConfiguration { }
            Mock Get-PSGPOAdmxStartSource { @{ Path = $null; UICulture = $null; CentralStore = $null; StoreProblem = $null } }
            Mock Get-HMADCentralStoreState { 'Propose' }
            Mock Get-HMADComputerAdmxSource { }
        }

        It '<Command> -DomainName' -ForEach $Commands {
            & $Command -DomainName 'fabrikam.com' -UseSsl -Language 'en-US' -WarningAction SilentlyContinue
            $script:Opened | Should -Not -BeNullOrEmpty
            # Read now, or by the window later with the same parameters.
            if ($script:Asked.Count) { $script:Asked | Should -Be 'fabrikam.com||True' } else { $script:Opened.DomainParameters.DomainName | Should -Be 'fabrikam.com' }
            if ($script:Opened.ContainsKey('DomainParameters')) { Get-TestText $script:Opened.DomainParameters | Should -Be 'DomainName=fabrikam.com UseSsl=True' }
        }

        It 'Start-HMAD -DomainName gives it to the tools, and refuses an address before a window opens' {
            Mock Start-HMADWindow { $script:Opened = $DomainParameters }
            Start-HMAD -DomainName 'fabrikam.com' -Credential $script:Secret -UseSsl
            Get-TestText $script:Opened | Should -Be 'Credential=CONTOSO\admin DomainName=fabrikam.com UseSsl=True'
            $script:Opened = $null
            { Start-HMAD -DomainName '10.0.0.51' } | Should -Throw -ExpectedMessage "'10.0.0.51' is an address*"
            $script:Opened | Should -BeNullOrEmpty
        }
    }
}
