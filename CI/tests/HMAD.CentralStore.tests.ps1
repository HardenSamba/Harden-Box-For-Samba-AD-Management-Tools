#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.5.0' }

# The central store proposed when the GPO console opens on a domain that has none: when it is
# proposed, and the window that creates it (GUI, skipped without the Avalonia runtime). Nothing is
# downloaded nor written: the commands that install the ADMX files are mocked.
BeforeDiscovery {
    $ModuleManifest = Join-Path $PSScriptRoot '..' '..' 'HMAD' 'HMAD.psd1'
    Get-Module HMAD | Remove-Module -Force
    Import-Module $ModuleManifest -Force
}

InModuleScope -ModuleName HMAD {
    $Rid = Get-PSGPOAvaloniaRid
    $AvaloniaMissing = -not (Get-PSGPOAvaloniaPath -Rid $Rid)

    BeforeAll {
        . (Join-Path $PSScriptRoot 'Fixtures' 'LdapDirectory.ps1')

        # A domain the account administers.
        function New-TestAdministeredDirectory {
            $Directory = New-TestLdapDirectory
            $Directory.IsReadOnly = $false
            $Directory.IsDomainAdministrator = $true
            $Directory
        }
        function Reset-TestCentralStore {
            Remove-Item -LiteralPath $env:PSGPOTOOLS_SETTINGS_PATH -ErrorAction Ignore
            $script:HMADCentralStoreLater.Clear()
            [GPOToolsUtility]::RemoveAll()
        }
        $script:TestSettings = $env:PSGPOTOOLS_SETTINGS_PATH
        $env:PSGPOTOOLS_SETTINGS_PATH = Join-Path $TestDrive 'settings.json'
        $NoStore = @{ Path = $null; UICulture = $null; CentralStore = @(); StoreProblem = $null }
    }
    AfterAll { $env:PSGPOTOOLS_SETTINGS_PATH = $script:TestSettings }
    Describe 'When the central store is proposed' {
        BeforeEach {
            Reset-TestCentralStore
            Mock Test-PSGPOAdmxCentralStore { $false }
        }

        It 'Proposes it to an administrator of a domain without one' {
            Get-HMADCentralStoreState -Directory (New-TestAdministeredDirectory) -Source $NoStore | Should -Be 'Propose'
            Should -Invoke Test-PSGPOAdmxCentralStore -Times 1 -Exactly
        }

        It 'Proposes it even when this computer has ADMX files of its own' {
            Get-HMADCentralStoreState -Directory (New-TestAdministeredDirectory) -Source @{ Path = '/x/PolicyDefinitions'; UICulture = 'en-US'; CentralStore = @(); StoreProblem = $null } | Should -Be 'Propose'
        }

        It 'Proposes nothing to an account that cannot create it, nor without a domain' {
            $Directory = New-TestAdministeredDirectory
            $Directory.IsDomainAdministrator = $false
            Get-HMADCentralStoreState -Directory $Directory -Source $NoStore | Should -Be 'None'
            $Directory = New-TestAdministeredDirectory
            $Directory.IsReadOnly = $true
            Get-HMADCentralStoreState -Directory $Directory -Source $NoStore | Should -Be 'None'
            Get-HMADCentralStoreState -Directory $null -Source $NoStore | Should -Be 'None'
            $Sample = Import-PSGPODirectory -Path (Join-Path $PSScriptRoot '..' '..' 'HMAD' 'Samples' 'Directory.sample.json')
            Get-HMADCentralStoreState -Directory $Sample -Source $NoStore | Should -Be 'None'
            Should -Invoke Test-PSGPOAdmxCentralStore -Times 0 -Exactly
        }

        It 'Proposes nothing when there is a store, or when SYSVOL cannot tell' {
            $Directory = New-TestAdministeredDirectory
            Get-HMADCentralStoreState -Directory $Directory -Source @{ Path = '/s'; UICulture = 'en-US'; CentralStore = @('/s'); StoreProblem = $null } | Should -Be 'None'
            Get-HMADCentralStoreState -Directory $Directory -Source @{ Path = $null; UICulture = $null; CentralStore = @(); StoreProblem = @{ Reason = 'NT_STATUS_ACCESS_DENIED' } } | Should -Be 'None'
            Mock Test-PSGPOAdmxCentralStore { $true }
            Get-HMADCentralStoreState -Directory $Directory -Source $NoStore | Should -Be 'None'
            Mock Test-PSGPOAdmxCentralStore { throw 'NT_STATUS_IO_TIMEOUT' }
            Get-HMADCentralStoreState -Directory $Directory -Source $NoStore | Should -Be 'None'
        }

        It 'Does not propose it again: until the module is imported again with Later, never when asked so, for that domain only' {
            $Directory = New-TestAdministeredDirectory
            Set-HMADCentralStoreLater -DomainName $Directory.DomainName
            Get-HMADCentralStoreState -Directory $Directory -Source $NoStore | Should -Be 'Later'
            $script:HMADCentralStoreLater.Clear()
            Get-HMADCentralStoreState -Directory $Directory -Source $NoStore | Should -Be 'Propose'
            Set-HMADCentralStoreLater -DomainName 'other.labo' -Never
            Get-HMADCentralStoreState -Directory $Directory -Source $NoStore | Should -Be 'Propose'
            Set-HMADCentralStoreLater -DomainName $Directory.DomainName.ToUpperInvariant() -Never
            $script:HMADCentralStoreLater.Clear()
            Get-HMADCentralStoreState -Directory $Directory -Source $NoStore | Should -Be 'None'
            @((Get-PSGPOUserSetting).CentralStoreDeclined).Count | Should -Be 2
        }

        It 'Lists Windows first, then the products of the module, those in the store marked' {
            $Products = @(Get-HMADCentralStoreProduct)
            $Products[0].Name | Should -Be 'Windows'
            @($Products | Select-Object -Skip 1).Name | Should -Be @((Get-PSGPOProductAdmx).Name)
            @($Products | Where-Object { $_.Size -le 0 -or $_.Installed }) | Should -BeNullOrEmpty
            $Products = @(Get-HMADCentralStoreProduct -Present 'Windows.admx', 'firefox.admx', 'mozilla.admx')
            @($Products | Where-Object Installed).Name | Should -Be @('Windows', 'Firefox')
        }

        It 'Opens the console with the proposal, without asking for a folder when this computer has no ADMX file' {
            Mock Show-PSGPOAdmxWindow { $false }
            Mock Initialize-PSGPODomainConfiguration { $false }
            Mock Get-PSGPOAdmxStartSource { $NoStore }
            Mock Start-PSGPOManagerWindow { $script:Given = @{ Propose = [bool]$ProposeCentralStore; Admx = $AdmxSource } }
            $Directory = New-TestAdministeredDirectory
            Show-GPOManagerAvalonia -Directory $Directory -Language 'en-US'
            $script:Given.Propose | Should -BeTrue
            $script:Given.Admx | Should -BeNullOrEmpty
            # Later, then the console opened again (another language): it opens, nothing asked.
            Set-HMADCentralStoreLater -DomainName $Directory.DomainName
            Show-GPOManagerAvalonia -Directory $Directory -Language 'en-US'
            $script:Given.Propose | Should -BeFalse
            Should -Invoke Show-PSGPOAdmxWindow -Times 0 -Exactly
            # The files of this computer meanwhile.
            $script:HMADCentralStoreLater.Clear()
            Mock Get-PSGPOAdmxStartSource { @{ Path = '/x/PolicyDefinitions'; UICulture = 'fr-FR'; CentralStore = @(); StoreProblem = $null } }
            Show-GPOManagerAvalonia -Directory $Directory -Language 'en-US'
            $script:Given.Propose | Should -BeTrue
            $script:Given.Admx.Path | Should -Be '/x/PolicyDefinitions'
            # An account that cannot create it: the window that asks for a folder, as before.
            Mock Get-PSGPOAdmxStartSource { $NoStore }
            $Directory.IsDomainAdministrator = $false
            Show-GPOManagerAvalonia -Directory $Directory -Language 'en-US' 3>$null
            Should -Invoke Show-PSGPOAdmxWindow -Times 1 -Exactly
        }
    }

    Describe 'Window of the central store' -Skip:$AvaloniaMissing {
        BeforeAll {
            # Runs the Avalonia loop until $Until is true or the timeout.
            function Invoke-UiLoop {
                param([scriptblock]$Until = { $false }, [int]$TimeoutMilliseconds = 10000)
                $Frame = [Avalonia.Threading.DispatcherFrame]::new()
                $Timer = [Avalonia.Threading.DispatcherTimer]::new()
                $Timer.Interval = [TimeSpan]::FromMilliseconds(20)
                $Deadline = [DateTime]::UtcNow.AddMilliseconds($TimeoutMilliseconds)
                $Timer.Add_Tick({
                        if ((& $Until) -or [DateTime]::UtcNow -gt $Deadline) { $Timer.Stop(); $Frame.Continue = $false }
                    }.GetNewClosure())
                $Timer.Start()
                [Avalonia.Threading.Dispatcher]::UIThread.PushFrame($Frame)
            }
            function Invoke-Click {
                param($Control)
                $Control.RaiseEvent([Avalonia.Interactivity.RoutedEventArgs]::new([Avalonia.Controls.Button]::ClickEvent))
            }
            function Get-Product {
                param($Store, [string]$Name)
                $Store.Products | Where-Object { $_.Tag.Name -eq $Name }
            }

            # A store with one policy, as the console finds it once written.
            $script:Store = Join-Path $TestDrive 'Store'
            $null = New-Item -ItemType Directory -Path (Join-Path $script:Store 'en-US') -Force
            Set-Content -LiteralPath (Join-Path $script:Store 'hmadtest.admx') -Value @'
<?xml version="1.0" encoding="utf-8"?>
<policyDefinitions revision="1.0" schemaVersion="1.0" xmlns="http://schemas.microsoft.com/GroupPolicy/2006/07/PolicyDefinitions">
  <policyNamespaces><target prefix="hmadtest" namespace="HMAD.Policies.Test"/></policyNamespaces>
  <resources minRequiredRevision="1.0"/>
  <categories><category name="Cat" displayName="$(string.Cat)"/></categories>
  <policies>
    <policy name="P1" class="Machine" displayName="$(string.P1)" explainText="$(string.P1)" key="Software\Policies\HMADTest" valueName="P1">
      <parentCategory ref="Cat"/><supportedOn ref="hmadtest:None"/>
      <enabledValue><decimal value="1"/></enabledValue><disabledValue><decimal value="0"/></disabledValue>
    </policy>
  </policies>
</policyDefinitions>
'@
            Set-Content -LiteralPath (Join-Path $script:Store 'en-US' 'hmadtest.adml') -Value @'
<?xml version="1.0" encoding="utf-8"?>
<policyDefinitionResources revision="1.0" schemaVersion="1.0" xmlns="http://schemas.microsoft.com/GroupPolicy/2006/07/PolicyDefinitions">
  <displayName>Test</displayName><description>Test</description>
  <resources><stringTable><string id="Cat">Test category</string><string id="P1">Test policy</string></stringTable></resources>
</policyDefinitionResources>
'@
            Mock Use-PSGPODomainConfiguration { }
            Mock Install-PSGPOAdmx { [pscustomobject]@{ Path = '\\dc\SYSVOL'; Languages = $UICulture; Files = 540; Package = 'Windows' } }
            Mock Install-PSGPOProductAdmx { [pscustomobject]@{ Path = '\\dc\SYSVOL'; Languages = $UICulture; Files = 4; Package = "$Name" } }
            Mock Get-PSGPOAdmxStartSource { @{ Path = $script:Store; UICulture = 'en-US'; CentralStore = @($script:Store); StoreProblem = $null } }
        }

        BeforeEach { Reset-TestCentralStore }

        It 'Opens over the console, Windows and the language of the interface chosen, and creates the store with the products chosen' {
            Start-PSGPOManagerWindow -Directory (New-TestAdministeredDirectory) -Language 'fr-FR' -ProposeCentralStore -OnShown {
                param($Ui)
                Invoke-UiLoop -Until { $centralStore.Ui.Window.IsVisible }
                $StoreUi = $centralStore.Ui
                $StoreUi.Window.IsVisible | Should -BeTrue
                $Ui.admxMissingBanner.IsVisible | Should -BeTrue -Because 'no ADMX file is loaded'
                @($centralStore.Products | Where-Object IsChecked).Tag.Name | Should -Be 'Windows'
                (Get-Product $centralStore 'Windows').IsEnabled | Should -BeFalse -Because 'the other templates need it'
                @($centralStore.Languages | Where-Object IsChecked).Tag | Should -Be @('en-US', 'fr-FR')
                $StoreUi.storeCreateButton.Content | Should -Be 'Créer le magasin central'
                $Before = $StoreUi.storeSizeTextBlock.Text
                (Get-Product $centralStore 'Edge').IsChecked = $true
                $StoreUi.storeSizeTextBlock.Text | Should -Not -Be $Before
                Should -Invoke Install-PSGPOAdmx -Times 0 -Exactly

                Invoke-Click $StoreUi.storeCreateButton
                Invoke-UiLoop -Until { -not $centralStore.Running }
                Should -Invoke Install-PSGPOAdmx -Times 1 -Exactly -ParameterFilter { $CentralStore -and $Directory.DomainName -eq 'hardenbox.labo' -and "$UICulture" -eq 'en-US fr-FR' -and -not $Force }
                Should -Invoke Install-PSGPOProductAdmx -Times 1 -Exactly -ParameterFilter { $CentralStore -and "$Name" -eq 'Edge' -and "$UICulture" -eq 'en-US fr-FR' }
                @($StoreUi.storeStepPanel.Children).Count | Should -Be 2
                $StoreUi.storeStepPanel.Children[0].Text | Should -BeLike '*540 fichiers*'
                $StoreUi.storeCreateButton.IsVisible | Should -BeFalse
                # The console reads its templates from the store now.
                $Ui.admxMissingBanner.IsVisible | Should -BeFalse
                $admx.Source.Path | Should -Be $script:Store
                Open-GpoEditor -Gpo $null
                Invoke-UiLoop -Until { -not $admx.Loading -and -not $admx.Source }
                @([GPOToolsUtility]::Policies).Count | Should -Be 1
                $Ui.breadcrumbTextBlock.Text | Should -Not -BeLike '*Initialize-PSGPOAdmx*' -Because 'they are loaded now'
                Invoke-Click $StoreUi.storeLaterButton
                $StoreUi.Window.IsVisible | Should -BeFalse
                $script:HMADCentralStoreLater.Count | Should -Be 0 -Because 'it was created'
            }
        }

        It 'Says what failed, goes on with the others, and tries again what failed only' {
            $script:Broken = $true
            Mock Install-PSGPOProductAdmx { throw 'The remote server returned an error: (404) Not Found.' } -ParameterFilter { $script:Broken -and "$Name" -eq 'Office' }
            Start-PSGPOManagerWindow -Directory (New-TestAdministeredDirectory) -ProposeCentralStore -OnShown {
                param($Ui)
                Invoke-UiLoop -Until { $centralStore.Ui.Window.IsVisible }
                foreach ($Name in 'Office', 'Firefox') { (Get-Product $centralStore $Name).IsChecked = $true }
                Invoke-Click $centralStore.Ui.storeCreateButton
                Invoke-UiLoop -Until { -not $centralStore.Running }
                $centralStore.Failed.Product.Name | Should -Be 'Office'
                Should -Invoke Install-PSGPOProductAdmx -Times 1 -Exactly -ParameterFilter { "$Name" -eq 'Firefox' }
                @($centralStore.Ui.storeStepPanel.Children.Text) -like '*404*' | Should -HaveCount 1
                $centralStore.Ui.storeCreateButton.Content | Should -Be 'Try again'

                $script:Broken = $false
                Invoke-Click $centralStore.Ui.storeCreateButton
                Invoke-UiLoop -Until { -not $centralStore.Running }
                $centralStore.Failed.Count | Should -Be 0
                Should -Invoke Install-PSGPOAdmx -Times 1 -Exactly
                Should -Invoke Install-PSGPOProductAdmx -Times 1 -Exactly -ParameterFilter { "$Name" -eq 'Office' -and $Force }
                $centralStore.Ui.storeCreateButton.IsVisible | Should -BeFalse
            }
        }

        It 'Installs nothing without the templates of Windows' {
            Mock Install-PSGPOAdmx { throw 'No such host is known.' }
            Start-PSGPOManagerWindow -Directory (New-TestAdministeredDirectory) -ProposeCentralStore -OnShown {
                param($Ui)
                Invoke-UiLoop -Until { $centralStore.Ui.Window.IsVisible }
                (Get-Product $centralStore 'Edge').IsChecked = $true
                Invoke-Click $centralStore.Ui.storeCreateButton
                Invoke-UiLoop -Until { -not $centralStore.Running }
                Should -Invoke Install-PSGPOProductAdmx -Times 0 -Exactly
                $centralStore.Failed.Product.Name | Should -Be @('Windows', 'Edge')
                $centralStore.Ui.storeStatusTextBlock.Text | Should -BeLike '*-MsiPath*'
                $Ui.admxMissingBanner.IsVisible | Should -BeTrue
                $admx.Source | Should -BeNullOrEmpty
            }
        }

        It 'Closes with Later, kept for this domain when asked so; the menu of the domain opens it again' {
            Mock Get-PSGPOAdmxCentralStoreFile { 'windows.admx', 'firefox.admx', 'mozilla.admx' }
            Start-PSGPOManagerWindow -Directory (New-TestAdministeredDirectory) -ProposeCentralStore -OnShown {
                param($Ui)
                Invoke-UiLoop -Until { $centralStore.Ui.Window.IsVisible }
                $centralStore.Ui.storeNeverCheckBox.IsChecked = $true
                Invoke-Click $centralStore.Ui.storeLaterButton
                (Get-PSGPOUserSetting).CentralStoreDeclined | Should -Be 'hardenbox.labo'

                # In the menu of the domain, on a store that is there now.
                $Ui.domainTreeView.SelectedItem = @($Ui.domainTreeView.Items)[0]
                $Item = $Ui.centralStoreMenuItem
                $Item.IsEnabled | Should -BeTrue
                $Item.RaiseEvent([Avalonia.Interactivity.RoutedEventArgs]::new([Avalonia.Controls.MenuItem]::ClickEvent))
                $centralStore.Ui.Window.IsVisible | Should -BeTrue
                $centralStore.Ui.storeCreateButton.IsEnabled | Should -BeFalse -Because 'nothing is chosen'
                (Get-Product $centralStore 'Windows').IsEnabled | Should -BeTrue
                $centralStore.Ui.storeNeverCheckBox.IsVisible | Should -BeFalse
                (Get-Product $centralStore 'Chrome').IsChecked = $true
                Invoke-Click $centralStore.Ui.storeCreateButton
                Invoke-UiLoop -Until { -not $centralStore.Running }
                Should -Invoke Install-PSGPOAdmx -Times 0 -Exactly
                Should -Invoke Install-PSGPOProductAdmx -Times 1 -Exactly -ParameterFilter { "$Name" -eq 'Chrome' -and $Force }
            }
        }

        It 'Keeps the console open while the store is written' {
            Start-PSGPOManagerWindow -Directory (New-TestAdministeredDirectory) -ProposeCentralStore -OnShown {
                param($Ui)
                Invoke-UiLoop -Until { $centralStore.Ui.Window.IsVisible }
                $centralStore.Running = $true
                $Ui.Window.Close()
                $Ui.Window.IsVisible | Should -BeTrue
                $centralStore.Ui.Window.IsVisible | Should -BeTrue
                $centralStore.Running = $false
            }
        }

        It 'Does not open without -ProposeCentralStore, and its menu is for the administrators of the domain' {
            $Directory = New-TestAdministeredDirectory
            $Directory.IsDomainAdministrator = $false
            Start-PSGPOManagerWindow -Directory $Directory -OnShown {
                param($Ui)
                Invoke-UiLoop -TimeoutMilliseconds 300
                $centralStore.Ui | Should -BeNullOrEmpty
                $Ui.centralStoreMenuItem.IsEnabled | Should -BeFalse
                $Ui.admxMissingButton.IsVisible | Should -BeFalse
            }
        }
    }
}
