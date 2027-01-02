# What the tests of the forms share (HMAD.FormWindow, HMAD.FormValue, HMAD.FormCatalog, HMAD.FormOpening, HMAD.FormTab,
# HMAD.FormMove, HMAD.FormDefault):
# the sample directory with a Forms.json, its windows, and the loop of Avalonia. Dot-sourced in the scope of the module.
$script:SamplePath = Join-Path $PSScriptRoot '..' '..' '..' 'HMAD' 'OADUC' 'Samples' 'Directory.sample.json'
$script:Paris = 'OU=Users,OU=Paris,OU=Sites,DC=corp,DC=contoso,DC=com'
$script:GpoSample = Join-Path $PSScriptRoot '..' '..' '..' 'HMAD' 'Samples'

# The window of each form, as its console makes it. Its controls, its form and its window.
$script:Maker = @{
    NewUser = { param($Directory) New-OADUCNewObjectWindow -Directory $Directory -Kind User -Container $script:Paris }
    NewGroup = { param($Directory) New-OADUCNewObjectWindow -Directory $Directory -Kind Group -Container $script:Paris }
    NewComputer = { param($Directory) New-OADUCNewObjectWindow -Directory $Directory -Kind Computer -Container $script:Paris }
    NewContact = { param($Directory) New-OADUCNewObjectWindow -Directory $Directory -Kind Contact -Container $script:Paris }
    NewOrganizationalUnit = { param($Directory) New-OADUCNewObjectWindow -Directory $Directory -Kind OrganizationalUnit -Container $script:Paris }
    ResetPassword = { param($Directory) New-OADUCResetPasswordWindow -Directory $Directory -Account @($Directory.FindObjects('DC=corp,DC=contoso,DC=com', '', @('User'), $false, 500) | Where-Object { $_ -is [OADUCUser] })[0] }
    NewDirectoryEntry = { param($Directory) New-OADUCDirectoryEntryWindow -Directory $Directory -Parent $script:Paris -OnCreated {} }
    DelegationRole = { param($Directory) New-OADUCDelegationRoleWindow -Directory $Directory }
    PasswordSettings = { param($Directory) New-OADUCPasswordPolicyEditorWindow -Store (New-OADUCMemoryPasswordPolicyStore -Directory $Directory) }
    DnsRecord = { param($Directory) New-OADUCDnsRecordWindow -Directory $Directory -Zone @($Directory.GetDnsZones() | Where-Object Kind -EQ 'Forward')[0] }
    DnsZone = { param($Directory) New-OADUCDnsZoneWindow -Directory $Directory }
    DhcpScope = { param($Directory) New-OADUCDhcpScopeWindow -DhcpServer @(Get-OADUCDhcpServer -Directory $Directory)[0] }
    DhcpReservation = { param($Directory) New-OADUCDhcpReservationWindow -Scope @(@(Get-OADUCDhcpServer -Directory $Directory)[0].GetScopes())[0] }
    DhcpExclusion = { param($Directory) New-OADUCDhcpFieldWindow -Title 'T' -Message 'M' -Field @{ Label = 'First:'; Value = '' }, @{ Label = 'Second:'; Value = '' } -OnAccept {} -FormName 'DhcpExclusion' -Directory $Directory }
    DhcpOption = { param($Directory) New-OADUCDhcpOptionWindow -DhcpServer @(Get-OADUCDhcpServer -Directory $Directory)[0] }
    DhcpPolicy = { param($Directory) $Server = @(Get-OADUCDhcpServer -Directory $Directory)[0]; New-OADUCDhcpPolicyWindow -DhcpServer $Server -Scope @($Server.GetScopes())[0] }
    DhcpClass = { param($Directory) New-OADUCDhcpClassWindow -DhcpServer @(Get-OADUCDhcpServer -Directory $Directory)[0] }
    DhcpDefinition = { param($Directory) New-OADUCDhcpDefinitionWindow -DhcpServer @(Get-OADUCDhcpServer -Directory $Directory)[0] }
    Site = { param($Directory) New-OADUCSiteObjectWindow -Directory $Directory -Kind Site }
    Subnet = { param($Directory) New-OADUCSiteObjectWindow -Directory $Directory -Kind Subnet }
    SiteLink = { param($Directory) New-OADUCSiteObjectWindow -Directory $Directory -Kind SiteLink -Context 'IP' }
    GpoPasswordSettings = {
        param($Directory)
        $Store = Import-PSGPOPasswordPolicyStore -Path (Join-Path $script:GpoSample 'PasswordPolicy.sample.json')
        # As the one of a domain, read by LDAP.
        $Store | Add-Member -NotePropertyName Directory -NotePropertyValue $Directory
        $Made = New-PSGPOPasswordPolicyEditorWindow -Store $Store
        $Made.Window.Tag = @{ Ui = $Made.Controls; Form = $Made.State.Form }
        $Made.Window
    }
}

# Runs the Avalonia loop until $Until is true or the timeout.
function Invoke-UiLoop {
    param([scriptblock]$Until = { $false }, [int]$TimeoutMilliseconds = 30000)
    $Frame = [Avalonia.Threading.DispatcherFrame]::new()
    $Timer = [Avalonia.Threading.DispatcherTimer]::new()
    $Timer.Interval = [TimeSpan]::FromMilliseconds(20)
    $Deadline = [DateTime]::UtcNow.AddMilliseconds($TimeoutMilliseconds)
    $Timer.Add_Tick({
            if ((& $Until) -or [DateTime]::UtcNow -gt $Deadline) {
                $Timer.Stop()
                $Frame.Continue = $false
            }
        }.GetNewClosure())
    $Timer.Start()
    Restore-HMADDispatcherTimer
    [Avalonia.Threading.Dispatcher]::UIThread.PushFrame($Frame)
}

function Invoke-Click {
    param($Control)
    $Control.RaiseEvent([Avalonia.Interactivity.RoutedEventArgs]::new([Avalonia.Controls.Button]::ClickEvent))
}

# The sample directory with the fields of one form, and its tabs.
function New-TestDirectory {
    param([string]$Form, [string]$Fields, [string]$Tabs)
    $Directory = Import-OADUCDirectory -Path $script:SamplePath
    if ($Form) { Set-TestDirectoryForm -Directory $Directory -Form $Form -Fields $Fields -Tabs $Tabs }
    $Directory
}

# Another Forms.json for a directory: the fields of one form, and its tabs.
function Set-TestDirectoryForm {
    param($Directory, [string]$Form, [string]$Fields, [string]$Tabs)
    $Order = if ($Tabs) { "`"tabs`": [ $Tabs ], " }
    $Directory.WriteFormFile([System.Text.Encoding]::UTF8.GetBytes("{ `"version`": 1, `"forms`": { `"$Form`": { $Order`"fields`": [ $Fields ] } } }"))
    Clear-HMADFormState
}

# The window New Object shown; its state.
function Show-TestNewObject {
    param($Directory, [string]$Kind = 'User')
    $Window = New-OADUCNewObjectWindow -Directory $Directory -Kind $Kind -Container $script:Paris
    $Window.Show()
    Invoke-UiLoop -TimeoutMilliseconds 30
    $script:Shown.Add($Window)
    $Window.Tag
}

function Close-TestWindow {
    foreach ($Window in $script:Shown) { if ($Window.IsVisible) { $Window.Close() } }
    $script:Shown.Clear()
}

# The texts of a drop-down list of a field.
function Get-TestList {
    param($Field)
    @($Field.Link.Box.ItemsSource)
}

# A control and everything it is in is shown, whatever the tab selected: those of the other tabs are not in the
# window, and do not know what they are in is hidden (IsEffectivelyVisible).
function Test-TestVisible {
    param($Control)
    for ($Element = $Control; $Element; $Element = $Element.Parent) { if (-not $Element.IsVisible) { return $false } }
    $true
}
