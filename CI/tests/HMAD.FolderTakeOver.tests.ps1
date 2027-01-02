#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.5.0' }

# The folders of the user of HMAD until 1.0.0-preview4, HGPM and OADUC (PSGPOTools, OADUC) taken over in
# the folder HMAD: everything in a temporary folder (HMAD_USER_PATH stands for the places of the system).
BeforeDiscovery {
    $ModuleManifest = Join-Path $PSScriptRoot '..' '..' 'HMAD' 'HMAD.psd1'
    Get-Module HMAD | Remove-Module -Force
    Import-Module $ModuleManifest -Force
}

InModuleScope -ModuleName HMAD {
    BeforeAll {
        # Every variable of HMAD that gives a path: none is set but HMAD_USER_PATH.
        $Variables = @('PSGPOTOOLS_SETTINGS_PATH', 'PSGPOTOOLS_LOG_PATH', 'PSGPOTOOLS_CACHE_PATH', 'PSGPOTOOLS_BACKUP_PATH',
            'OADUC_SETTINGS_PATH', 'OADUC_LOG_PATH', 'OADUC_DATA_PATH', 'HMAD_USER_PATH')
        $Before = @{}
        foreach ($Name in $Variables) { $Before[$Name] = [Environment]::GetEnvironmentVariable($Name) }

        function New-TestUser {
            foreach ($Name in $Variables) { [Environment]::SetEnvironmentVariable($Name, $null) }
            $env:HMAD_USER_PATH = Join-Path $TestDrive "user-$([guid]::NewGuid().ToString('N').Substring(0, 8))"
            $env:HMAD_USER_PATH
        }
        # A file of the user, by its path below HMAD_USER_PATH, with /.
        function Set-TestFile {
            param([string]$Path, [string]$Text)
            $File = Join-Path $env:HMAD_USER_PATH $Path
            $null = New-Item -ItemType Directory -Path (Split-Path -Parent $File) -Force
            [System.IO.File]::WriteAllText($File, $Text)
        }
        function Get-TestFile {
            param([string]$Path)
            $File = Join-Path $env:HMAD_USER_PATH $Path
            if (Test-Path -LiteralPath $File -PathType Leaf) { [System.IO.File]::ReadAllText($File) }
        }
        # Every file of the user, with /, without the lock.
        function Get-TestTree {
            param([string]$Path = '')
            $Root = Join-Path $env:HMAD_USER_PATH $Path
            @(Get-ChildItem -LiteralPath $Root -Recurse -File -Force | Where-Object Name -NE '.lock' | ForEach-Object { [System.IO.Path]::GetRelativePath($env:HMAD_USER_PATH, $_.FullName).Replace('\', '/') } | Sort-Object)
        }
        function Test-TestFolder { param([string]$Path) Test-Path -LiteralPath (Join-Path $env:HMAD_USER_PATH $Path) -PathType Container }
        # The next session of the user.
        function Start-TestSession { [AppDomain]::CurrentDomain.SetData('HMAD.FolderTakeOver', $null); Invoke-HMADFolderTakeOver }
        # The mode of a folder, for an account that has no right to write there.
        function Set-TestMode { param([string]$Path, [string]$Mode) chmod $Mode (Join-Path $env:HMAD_USER_PATH $Path) }

        $AvaloniaVersion = (Get-PSGPOAvaloniaPackage | Where-Object Id -EQ 'Avalonia').Version
        $IsRoot = [Environment]::IsPrivilegedProcess
    }
    AfterAll {
        foreach ($Name in $Variables) { [Environment]::SetEnvironmentVariable($Name, $Before[$Name]) }
        [AppDomain]::CurrentDomain.SetData('HMAD.FolderTakeOver', $null)
    }

    Describe 'The folder HMAD of the user' {
        BeforeEach { $null = New-TestUser }

        It 'Holds everything, in each place of the system, and is not created before it is needed' {
            $Root = $env:HMAD_USER_PATH
            Get-PSGPOUserSettingPath | Should -Be (Join-Path $Root 'config' 'HMAD' 'settings.json')
            Get-OADUCUserSettingPath | Should -Be (Join-Path $Root 'config' 'HMAD' 'settings.json')
            Get-PSGPOLogPath | Should -Be (Join-Path $Root 'data' 'HMAD' 'Logs')
            Get-OADUCLogPath | Should -Be (Join-Path $Root 'data' 'HMAD' 'Logs')
            Get-PSGPOAuditSpoolPath | Should -Be (Join-Path $Root 'data' 'HMAD' 'Logs' 'hgpm-audit-waiting.jsonl')
            Get-OADUCAuditSpoolPath | Should -Be (Join-Path $Root 'data' 'HMAD' 'Logs' 'oaduc-audit-waiting.jsonl')
            Get-OADUCAuditPath | Should -Be (Join-Path $Root 'data' 'HMAD' 'Audit')
            @(Get-PSGPOAdmxInstallFolder)[-1] | Should -Be (Join-Path $Root 'data' 'HMAD' 'PolicyDefinitions')
            @(Get-PSGPOAvaloniaFolder -Rid 'linux-x64')[-1] | Should -Be (Join-Path $Root 'data' 'HMAD' 'Avalonia' $AvaloniaVersion 'linux-x64')
            @(Get-OADUCAvaloniaFolder -Rid 'linux-x64')[-1] | Should -Be (Join-Path $Root 'data' 'HMAD' 'Avalonia' $AvaloniaVersion 'linux-x64')
            Get-PSGPOAdmxCacheFolder | Should -Be (Join-Path $Root 'cache' 'HMAD' 'Admx')
            (Get-PSGPOAdmxStoreCopyPath -DomainName 'contoso.com').Root | Should -Be (Join-Path $Root 'cache' 'HMAD' 'CentralStore' 'contoso.com')
            Test-Path -LiteralPath $Root | Should -BeFalse -Because 'asking for a path creates nothing'
        }

        It 'Names the local audit log of the AD editor apart from the one of the GPO console' {
            $Directory = Import-OADUCDirectory -Path (Join-Path $PSScriptRoot '..' '..' 'HMAD' 'OADUC' 'Samples' 'Directory.sample.json')
            Use-OADUCDomainConfiguration -Directory $null
            Get-OADUCAuditFileName -Directory $Directory -Time ([datetime]'2027-01-02') | Should -Be 'corp.contoso.com-2027-01-oaduc.jsonl'
            $env:OADUC_DATA_PATH = Join-Path $TestDrive 'oaduc-data'
            Get-OADUCAuditFileName -Directory $Directory -Time ([datetime]'2027-01-02') | Should -Be 'corp.contoso.com-2027-01.jsonl' -Because 'the folder of a variable keeps its names'
            Get-OADUCAuditSpoolPath | Should -Be (Join-Path $TestDrive 'oaduc-data' 'Logs' 'audit-waiting.jsonl')
        }

        It 'Keeps the backups in the folder they are in: documents are not moved' {
            Get-PSGPOLocalBackupPath | Should -Be (Join-Path $env:HMAD_USER_PATH 'documents' 'HMAD Backups')
            Set-TestFile 'documents/PSGPOTools Backups/Audit/contoso.com-2026-12.jsonl' '{}'
            Get-PSGPOLocalBackupPath | Should -Be (Join-Path $env:HMAD_USER_PATH 'documents' 'PSGPOTools Backups')
            Start-TestSession
            Get-TestFile 'documents/PSGPOTools Backups/Audit/contoso.com-2026-12.jsonl' | Should -Be '{}'
            # Once the user has the new one, it is the one in use.
            Set-TestFile 'documents/HMAD Backups/x' ''
            Get-PSGPOLocalBackupPath | Should -Be (Join-Path $env:HMAD_USER_PATH 'documents' 'HMAD Backups')
        }

        It 'Has commands in the documentation that find the backups in the folder in use: <Folder>' -Skip:(-not $IsLinux) -ForEach @(
            @{ Folder = 'Documents/PSGPOTools Backups' }
            @{ Folder = 'Documents/HMAD Backups' }
            # An account without a folder Documents.
            @{ Folder = 'HMAD Backups' }
        ) {
            Set-TestFile "home/$Folder/Audit/contoso.com-2026-12.jsonl" '{}'
            Set-TestFile "home/$Folder/GPO {1}/manifest.json" '{}'
            # The blocks of both languages, run without a domain nor a share: what each command gets.
            $Blocks = foreach ($Language in 'en', 'fr') {
                foreach ($Page in @{ Name = 'audit-log'; Command = 'Import-PSGPOAuditLog' }, @{ Name = 'backup-history'; Command = 'Copy-Item' }) {
                    $Text = Get-Content -Raw -LiteralPath (Join-Path $PSScriptRoot '..' '..' 'docs' $Language 'features' "$($Page.Name).md")
                    @([regex]::Matches($Text, '(?s)```powershell\r?\n(.*?)```') | ForEach-Object { $_.Groups[1].Value } | Where-Object { $_ -match "$($Page.Command) -" })[0]
                }
            }
            $Script = Join-Path $TestDrive 'docs.ps1'
            Set-Content -LiteralPath $Script -Value (@(
                    'function Import-PSGPOAuditLog { param([string]$Path, [switch]$WhatIf, [switch]$Remove) if ($Remove) { $Path } }'
                    'function Copy-Item { param([Parameter(ValueFromPipeline)]$InputObject, $Destination, [switch]$Recurse) process { "$InputObject" } }') + $Blocks)
            $User = Join-Path $env:HMAD_USER_PATH 'home'
            $Found = @(env -u XDG_CONFIG_HOME "HOME=$User" pwsh -NoProfile -NonInteractive -File $Script)
            $Found | Should -Be @("$User/$Folder/Audit", "$User/$Folder/GPO {1}", "$User/$Folder/Audit", "$User/$Folder/GPO {1}")
        }
    }

    Describe 'The settings of both sides in one file' {
        BeforeEach { $null = New-TestUser }

        It 'Reads the path a variable names as PowerShell does: ~ and the current location (<Variable>)' -ForEach @(
            @{ Variable = 'PSGPOTOOLS_SETTINGS_PATH'; Name = 'PSGPO' }
            @{ Variable = 'OADUC_SETTINGS_PATH'; Name = 'OADUC' }
        ) {
            [Environment]::SetEnvironmentVariable($Variable, '~/hmad-test-settings.json')
            & "Get-${Name}UserSettingPath" | Should -Be (Join-Path (Resolve-Path -LiteralPath '~').ProviderPath 'hmad-test-settings.json')
            $Folder = (New-Item -ItemType Directory -Path (Join-Path $TestDrive "relative-$Name")).FullName
            [Environment]::SetEnvironmentVariable($Variable, 'settings.json')
            Push-Location -LiteralPath $Folder
            try {
                & "Set-${Name}UserSetting" -Values @{ Theme = 'Dark' }
                (& "Get-${Name}UserSetting").Theme | Should -Be 'Dark'
                # Another location than one of the file system: the current folder, as before.
                Set-Location -LiteralPath 'Env:'
                (& "Get-${Name}UserSetting").Theme | Should -Be 'Dark'
                [Environment]::SetEnvironmentVariable($Variable, '~/hmad-test-settings.json')
                & "Get-${Name}UserSettingPath" | Should -Be (Join-Path (Get-PSProvider -PSProvider FileSystem).Home 'hmad-test-settings.json')
            } finally { Pop-Location }
            Join-Path $Folder 'settings.json' | Should -Exist
            foreach ($Path in (Join-Path $TestDrive 'a[1].json'), (Join-Path $TestDrive 'no such' '*.json')) {
                [Environment]::SetEnvironmentVariable($Variable, $Path)
                & "Get-${Name}UserSettingPath" | Should -Be $Path
            }
        }

        It 'Keeps the settings of the other side, and leaves no other file' {
            Set-PSGPOUserSetting -Values @{ Theme = 'Dark'; CentralStoreDeclined = @('contoso.com', 'fabrikam.com') }
            Set-OADUCUserSetting -Values @{ ManagedOnly = $true }
            Set-PSGPOUserSetting -Values @{ Language = 'fr-FR' }
            (Get-PSGPOUserSetting).Theme | Should -Be 'Dark'
            @((Get-PSGPOUserSetting).CentralStoreDeclined) | Should -Be @('contoso.com', 'fabrikam.com')
            (Get-OADUCUserSetting).ManagedOnly | Should -BeTrue
            (Get-PSGPOUserSetting).Language | Should -Be 'fr-FR'
            Get-TestTree | Should -Be @('config/HMAD/settings.json')
        }

        It 'Does not write over settings it cannot read: unreadable is not absent' -Skip:($IsWindows -or [Environment]::IsPrivilegedProcess) {
            Set-TestFile 'config/HMAD/settings.json' '{"Theme":"Dark"}'
            Set-TestMode 'config/HMAD/settings.json' '000'
            (Read-HMADSettingFile -Path (Get-PSGPOUserSettingPath)).State | Should -Be 'Unreadable'
            Set-PSGPOUserSetting -Values @{ Language = 'fr-FR' }
            Set-TestMode 'config/HMAD/settings.json' '600'
            Get-TestFile 'config/HMAD/settings.json' | Should -Be '{"Theme":"Dark"}'
            Get-TestTree | Should -Be @('config/HMAD/settings.json') -Because 'nothing is left aside'
        }

        It 'Writes the file a link leads to, and keeps its mode' -Skip:$IsWindows {
            Set-TestFile 'dotfiles/hmad.json' '{"Theme":"Dark"}'
            Set-TestMode 'dotfiles/hmad.json' '600'
            $null = New-Item -ItemType Directory -Path (Join-Path $env:HMAD_USER_PATH 'config' 'HMAD') -Force
            $null = New-Item -ItemType SymbolicLink -Path (Get-PSGPOUserSettingPath) -Target (Join-Path $env:HMAD_USER_PATH 'dotfiles' 'hmad.json')
            Set-PSGPOUserSetting -Values @{ Language = 'fr-FR' }
            (Get-Item -LiteralPath (Get-PSGPOUserSettingPath)).LinkTarget | Should -Not -BeNullOrEmpty
            Get-TestFile 'dotfiles/hmad.json' | Should -BeLike '*fr-FR*'
            [System.IO.File]::GetUnixFileMode((Join-Path $env:HMAD_USER_PATH 'dotfiles' 'hmad.json')) | Should -Be ([System.IO.UnixFileMode]'UserRead, UserWrite')
        }

        It 'Loses no setting when several consoles write at once' {
            # Only the files of the settings, in processes of their own: no window, no domain.
            $Private = Join-Path $PSScriptRoot '..' '..' 'Code' 'HMAD' 'Private'
            $Script = Join-Path $TestDrive 'write.ps1'
            Set-Content -LiteralPath $Script -Value @'
param([string]$Private, [string]$Path, [string]$Name)
foreach ($File in 'HMADUserFolder', 'HMADFolderTakeOver', 'HMADUserSetting') { . (Join-Path $Private "$File.ps1") }
foreach ($Number in 1..20) { Set-HMADSetting -Path $Path -Values @{ "$Name$Number" = $Number } -Shared }
'@
            $Path = Get-PSGPOUserSettingPath
            $Processes = foreach ($Name in 'a', 'b', 'c') { Start-Process -FilePath (Get-Process -Id $PID).Path -ArgumentList '-NoProfile', '-File', "`"$Script`"", "`"$Private`"", "`"$Path`"", $Name -PassThru -NoNewWindow }
            $Processes | Wait-Process -Timeout 60
            (Read-HMADSettingFile -Path $Path).Values.Count | Should -Be 60
            Get-TestTree | Should -Be @('config/HMAD/settings.json')
        }
    }

    Describe 'The former folders taken over' {
        BeforeEach { $null = New-TestUser }

        It 'Moves everything to the folder HMAD, once, and deletes the former folders' {
            $Store = Join-Path $env:HMAD_USER_PATH 'cache' 'PSGPOTools' 'CentralStore' 'contoso.com' 'Policies' 'PolicyDefinitions'
            Set-TestFile 'config/PSGPOTools/settings.json' (@{ Theme = 'Dark'; PolicyDefinitions = $Store; AdmxFallback = (Join-Path $env:HMAD_USER_PATH 'data' 'PSGPOTools' 'PolicyDefinitions'); BackupPath = (Join-Path $env:HMAD_USER_PATH 'my backups') } | ConvertTo-Json)
            Set-TestFile 'config/OADUC/settings.json' '{"ManagedOnly":true}'
            Set-TestFile 'data/PSGPOTools/Logs/hgpm-2026-12-31.log' 'hgpm'
            Set-TestFile 'data/PSGPOTools/PolicyDefinitions/a.admx' 'admx'
            Set-TestFile 'data/PSGPOTools/PolicyDefinitions/en-US/a.adml' 'adml'
            Set-TestFile "data/PSGPOTools/Avalonia/$AvaloniaVersion/linux-x64/Avalonia.dll" 'dll'
            Set-TestFile 'data/OADUC/Logs/oaduc-2026-12-31.log' 'oaduc'
            Set-TestFile 'data/OADUC/Audit/contoso.com-2026-12.jsonl' "{`"Seq`":1}`n{`"Seq`":2}`n"
            Set-TestFile "data/OADUC/Avalonia/$AvaloniaVersion/linux-x64/Avalonia.dll" 'dll'
            Set-TestFile 'data/HMAD/UpdateCheck.json' '{}'
            Set-TestFile 'cache/PSGPOTools/Admx/0123.json' 'cache'
            Set-TestFile 'cache/PSGPOTools/CentralStore/contoso.com/Policies/PolicyDefinitions/b.admx' 'store'

            # The first path asked does it.
            $null = Get-OADUCLogPath
            Get-TestTree | Should -Be @(@(
                    'cache/HMAD/Admx/0123.json'
                    'cache/HMAD/CentralStore/contoso.com/Policies/PolicyDefinitions/b.admx'
                    'config/HMAD/settings.json'
                    'data/HMAD/Audit/contoso.com-2026-12-oaduc.jsonl'
                    "data/HMAD/Avalonia/$AvaloniaVersion/linux-x64/Avalonia.dll"
                    'data/HMAD/Logs/hgpm-2026-12-31.log'
                    'data/HMAD/Logs/oaduc-2026-12-31.log'
                    'data/HMAD/PolicyDefinitions/a.admx'
                    'data/HMAD/PolicyDefinitions/en-US/a.adml'
                    'data/HMAD/UpdateCheck.json') | Sort-Object)
            foreach ($Folder in 'config/PSGPOTools', 'config/OADUC', 'data/PSGPOTools', 'data/OADUC', 'cache/PSGPOTools') { Test-TestFolder $Folder | Should -BeFalse -Because $Folder }
            Get-TestFile 'data/HMAD/Audit/contoso.com-2026-12-oaduc.jsonl' | Should -Be "{`"Seq`":1}`n{`"Seq`":2}`n"

            $Settings = Get-PSGPOUserSetting
            $Settings.Theme | Should -Be 'Dark'
            (Get-OADUCUserSetting).ManagedOnly | Should -BeTrue
            $Settings.BackupPath | Should -Be (Join-Path $env:HMAD_USER_PATH 'my backups')
            # What they name was moved.
            $Written = (Read-HMADSettingFile -Path (Get-PSGPOUserSettingPath)).Values
            $Written.PolicyDefinitions | Should -Be (Join-Path $env:HMAD_USER_PATH 'cache' 'HMAD' 'CentralStore' 'contoso.com' 'Policies' 'PolicyDefinitions')
            $Written.AdmxFallback | Should -Be (Join-Path $env:HMAD_USER_PATH 'data' 'HMAD' 'PolicyDefinitions')

            # Once by session: a folder an older console makes again waits for the next one.
            Set-TestFile 'data/PSGPOTools/Logs/hgpm-2027-01-01.log' 'again'
            $null = Get-PSGPOLogPath
            Test-TestFolder 'data/PSGPOTools' | Should -BeTrue
            Start-TestSession
            Get-TestFile 'data/HMAD/Logs/hgpm-2027-01-01.log' | Should -Be 'again'
            Test-TestFolder 'data/PSGPOTools' | Should -BeFalse
        }

        It 'Writes over nothing when both are there: the new one stays, a log and an audit file get a name of their own, any other stays' {
            Set-TestFile 'data/HMAD/Logs/hgpm-2026-12-31.log' 'new'
            Set-TestFile 'data/PSGPOTools/Logs/hgpm-2026-12-31.log' 'former'
            Set-TestFile 'data/HMAD/Logs/hgpm-2026-12-30.log' 'same'
            Set-TestFile 'data/PSGPOTools/Logs/hgpm-2026-12-30.log' 'same'
            Set-TestFile 'data/HMAD/Audit/contoso.com-2026-12-oaduc.jsonl' '{"new":1}'
            Set-TestFile 'data/OADUC/Audit/contoso.com-2026-12.jsonl' '{"former":1}'
            Set-TestFile 'data/HMAD/notes.txt' 'new'
            Set-TestFile 'data/PSGPOTools/notes.txt' 'former'
            Set-TestFile 'data/HMAD/PolicyDefinitions/a.admx' 'new'
            Set-TestFile 'data/PSGPOTools/PolicyDefinitions/a.admx' 'former'
            Set-TestFile 'data/PSGPOTools/PolicyDefinitions/b.admx' 'former'
            Set-TestFile 'cache/HMAD/Admx/1.json' 'new'
            Set-TestFile 'cache/PSGPOTools/Admx/1.json' 'former'
            Start-TestSession
            Get-TestFile 'data/HMAD/Logs/hgpm-2026-12-31.log' | Should -Be 'new'
            $Logs = @(Get-ChildItem -LiteralPath (Get-PSGPOLogPath) -Filter 'hgpm-*.log' | ForEach-Object Name)
            $Logs.Count | Should -Be 3 -Because 'the one with the same content is there once'
            $Logs = @($Logs -match '^hgpm-2026-12-31-[0-9a-f]{8}\.log$')
            $Logs.Count | Should -Be 1
            Get-TestFile "data/HMAD/Logs/$($Logs[0])" | Should -Be 'former'
            Get-TestFile 'data/HMAD/Audit/contoso.com-2026-12-oaduc.jsonl' | Should -Be '{"new":1}'
            $Audit = @(Get-ChildItem -LiteralPath (Get-OADUCAuditPath) | Where-Object Name -Match '^contoso\.com-2026-12-oaduc-[0-9a-f]{8}\.jsonl$')
            $Audit.Count | Should -Be 1
            Get-TestFile "data/HMAD/Audit/$($Audit[0].Name)" | Should -Be '{"former":1}'
            Get-TestFile 'data/HMAD/notes.txt' | Should -Be 'new'
            Get-TestFile 'data/PSGPOTools/notes.txt' | Should -Be 'former'
            # One thing: not mixed with the other.
            Get-TestTree 'data/HMAD/PolicyDefinitions' | Should -Be @('data/HMAD/PolicyDefinitions/a.admx')
            Get-TestTree 'data/PSGPOTools/PolicyDefinitions' | Should -Be @('data/PSGPOTools/PolicyDefinitions/a.admx', 'data/PSGPOTools/PolicyDefinitions/b.admx')
            Get-PSGPOAdmxCandidate -CentralStore @() | Should -Contain (Join-Path $env:HMAD_USER_PATH 'data' 'PSGPOTools' 'PolicyDefinitions') -Because 'it is still read'
            # A cache is made again.
            Get-TestFile 'cache/HMAD/Admx/1.json' | Should -Be 'new'
            Test-TestFolder 'cache/PSGPOTools' | Should -BeFalse
        }

        It 'Deletes the second of two identical runtimes, and leaves one that differs' {
            foreach ($Former in 'PSGPOTools', 'OADUC') {
                Set-TestFile "data/$Former/Avalonia/1.0.0/linux-x64/Avalonia.dll" 'dll'
                Set-TestFile "data/$Former/Avalonia/1.0.0/linux-x64/sub/native.so" 'so'
                Set-TestFile "data/$Former/Avalonia/2.0.0/linux-x64/Avalonia.dll" "dll of $Former"
            }
            Start-TestSession
            Get-TestTree | Should -Be @('data/HMAD/Avalonia/1.0.0/linux-x64/Avalonia.dll', 'data/HMAD/Avalonia/1.0.0/linux-x64/sub/native.so',
                'data/HMAD/Avalonia/2.0.0/linux-x64/Avalonia.dll', 'data/OADUC/Avalonia/2.0.0/linux-x64/Avalonia.dll')
            Get-TestFile 'data/HMAD/Avalonia/2.0.0/linux-x64/Avalonia.dll' | Should -Be 'dll of PSGPOTools'
        }

        It 'Merges the settings of both folders under those of HMAD, and keeps beside them a file with another value' {
            Set-TestFile 'config/HMAD/settings.json' '{"Theme":"Light"}'
            Set-TestFile 'config/PSGPOTools/settings.json' '{"Theme":"Dark","Language":"fr-FR"}'
            Set-TestFile 'config/OADUC/settings.json' '{"ManagedOnly":true,"Theme":"Light"}'
            Start-TestSession
            $Settings = Get-PSGPOUserSetting
            $Settings.Theme | Should -Be 'Light'
            $Settings.Language | Should -Be 'fr-FR'
            (Get-OADUCUserSetting).ManagedOnly | Should -BeTrue
            Get-TestFile 'config/HMAD/settings.PSGPOTools.json' | Should -Be '{"Theme":"Dark","Language":"fr-FR"}'
            Get-TestTree | Should -Be @('config/HMAD/settings.json', 'config/HMAD/settings.PSGPOTools.json')
        }

        It 'Leaves settings that are not valid where they are, and reads the others' {
            Set-TestFile 'config/PSGPOTools/settings.json' '{ not json'
            Set-TestFile 'config/OADUC/settings.json' '{"ManagedOnly":true}'
            Start-TestSession
            Get-TestFile 'config/PSGPOTools/settings.json' | Should -Be '{ not json'
            (Get-OADUCUserSetting).ManagedOnly | Should -BeTrue
            (Get-PSGPOUserSetting).Theme | Should -BeNullOrEmpty

            # Those of HMAD are not valid: the former ones are used, and not lost.
            $null = New-TestUser
            Set-TestFile 'config/HMAD/settings.json' '{ not json'
            Set-TestFile 'config/PSGPOTools/settings.json' '{"Theme":"Dark"}'
            Start-TestSession
            (Get-PSGPOUserSetting).Theme | Should -Be 'Dark'
            Get-TestFile 'config/PSGPOTools/settings.json' | Should -Be '{"Theme":"Dark"}'
        }

        It 'Reads the former folders when it has no right to take them over, and does it once it has' -Skip:($IsWindows -or [Environment]::IsPrivilegedProcess) {
            Set-TestFile 'config/PSGPOTools/settings.json' (@{ Theme = 'Dark'; PolicyDefinitions = (Join-Path $env:HMAD_USER_PATH 'data' 'PSGPOTools' 'PolicyDefinitions') } | ConvertTo-Json)
            Set-TestFile 'data/PSGPOTools/PolicyDefinitions/a.admx' 'admx'
            Set-TestFile "data/OADUC/Avalonia/$AvaloniaVersion/linux-x64/Avalonia.dll" 'dll'
            Set-TestFile 'data/PSGPOTools/Logs/audit-waiting.jsonl' '{"Folder":"/x","Name":"a.jsonl","Line":"{}"}'
            $Folders = 'config/PSGPOTools', 'data/PSGPOTools', 'data/PSGPOTools/Logs', 'data/OADUC'
            try {
                foreach ($Folder in $Folders) { Set-TestMode $Folder '500' }
                Start-TestSession
                (Get-PSGPOUserSetting).Theme | Should -Be 'Dark'
                (Get-PSGPOUserSetting).PolicyDefinitions | Should -Be (Join-Path $env:HMAD_USER_PATH 'data' 'PSGPOTools' 'PolicyDefinitions')
                Resolve-PSGPOAdmxInstallPath -PreferExisting | Should -Not -BeNullOrEmpty
                Get-PSGPOAdmxCandidate -CentralStore @() | Should -Contain (Join-Path $env:HMAD_USER_PATH 'data' 'PSGPOTools' 'PolicyDefinitions')
                @(Get-HMADFormerPath -Kind Install -Path "Avalonia/$AvaloniaVersion/linux-x64") | Should -Be @(Join-Path $env:HMAD_USER_PATH 'data' 'OADUC' 'Avalonia' $AvaloniaVersion 'linux-x64')
                Mock Get-PSGPOAvaloniaFolder { Join-Path $TestDrive 'no runtime' }
                Get-PSGPOAvaloniaPath -Rid 'linux-x64' | Should -Be (Join-Path $env:HMAD_USER_PATH 'data' 'OADUC' 'Avalonia' $AvaloniaVersion 'linux-x64')
                @(Read-PSGPOAuditSpool).Count | Should -Be 0 -Because 'lines that cannot be taken out would be written again with each change'
                Get-TestTree 'data/HMAD' | Should -BeNullOrEmpty -Because 'nothing is there twice'
                # A setting changed meanwhile goes to the new file, and wins.
                Set-PSGPOUserSetting -Values @{ Theme = 'Light' }
                (Get-PSGPOUserSetting).Theme | Should -Be 'Light'
                (Get-PSGPOUserSetting).PolicyDefinitions | Should -Not -BeNullOrEmpty
            } finally {
                foreach ($Folder in $Folders) { Set-TestMode $Folder '700' }
            }
            # The lines are taken as soon as they can be.
            @(Read-PSGPOAuditSpool).Count | Should -Be 1
            Start-TestSession
            (Get-PSGPOUserSetting).Theme | Should -Be 'Light'
            (Get-PSGPOUserSetting).PolicyDefinitions | Should -Be (Join-Path $env:HMAD_USER_PATH 'data' 'HMAD' 'PolicyDefinitions')
            foreach ($Folder in 'config/PSGPOTools', 'data/PSGPOTools', 'data/OADUC') { Test-TestFolder $Folder | Should -BeFalse -Because $Folder }
        }

        It 'Reads the local audit log of the former folder while it cannot be taken over' -Skip:($IsWindows -or [Environment]::IsPrivilegedProcess) {
            Use-OADUCDomainConfiguration -Directory $null
            $Entry = {
                param([int]$Day, [string]$Target)
                Add-OADUCAuditChain -Line (ConvertTo-Json -Compress -InputObject ([ordered]@{ Format = 'OADUC.Audit/1'; Time = "2026-12-0${Day}T00:00:00Z"
                            Domain = 'corp.contoso.com'; Account = 'CONTOSO\user'; Action = 'SaveConfiguration'; Target = $Target; Details = @{} }))
            }
            Set-TestFile 'data/OADUC/Audit/corp.contoso.com-2026-12.jsonl' "$(& $Entry 2 'former')`n"
            Set-TestMode 'data/OADUC/Audit' '555'
            try {
                Start-TestSession
                Test-OADUCAuditFolder -Path (Get-OADUCAuditPath) | Should -BeTrue -Because 'the window reads the log then'
                @(Get-OADUCAuditLog).Target | Should -Be 'former'
                Set-TestFile 'data/HMAD/Audit/corp.contoso.com-2026-12-oaduc.jsonl' "$(& $Entry 1 'older')`n"
                Set-TestFile 'data/HMAD/Audit/corp.contoso.com-2027-01-oaduc.jsonl' "$(& $Entry 3 'newer')`n"
                @(Get-OADUCAuditLog).Target | Should -Be @('newer', 'former', 'older')
                @(Get-OADUCAuditLog -Path (Join-Path $env:HMAD_USER_PATH 'data' 'HMAD')).Target | Should -Be @('newer', 'older') -Because 'another folder is read alone'
                $env:OADUC_DATA_PATH = Join-Path $env:HMAD_USER_PATH 'data' 'HMAD'
                @(Get-OADUCAuditLog).Target | Should -Be @('newer', 'older') -Because 'the folder of a variable too'
                $env:OADUC_DATA_PATH = $null
            } finally { Set-TestMode 'data/OADUC/Audit' '755' }
            Start-TestSession
            @(Get-OADUCAuditLog).Target | Should -Be @('newer', 'former', 'older') -Because 'each is there once'
        }

        It 'Leaves no part of a file when the disk is full, and nothing taken from another file system is lost' -Skip:(-not $IsLinux) {
            $Other = "/dev/shm/hmad-test-$([guid]::NewGuid().ToString('N'))"
            try {
                $null = New-Item -ItemType Directory -Path "$Other/Audit", (Join-Path $env:HMAD_USER_PATH 'data') -Force
                [System.IO.File]::WriteAllText("$Other/Audit/contoso.com-2026-12.jsonl", 'x' * 2000000)
                $null = New-Item -ItemType SymbolicLink -Path (Join-Path $env:HMAD_USER_PATH 'data' 'OADUC') -Target $Other
                $Script = Join-Path $TestDrive 'full.ps1'
                Set-Content -LiteralPath $Script -Value @'
param([string]$Private)
foreach ($File in 'HMADUserFolder', 'HMADFolderTakeOver', 'HMADUserSetting') { . (Join-Path $Private "$File.ps1") }
# No file of more than 500 KB from now on: the copy stops there, as on a full disk.
$null = prlimit --pid $PID --fsize=500000
Invoke-HMADFolderTakeOver
'@
                # Past the limit, a signal stops the process unless it is ignored; without the variable, .NET
                # has files of its own in memory, over the limit.
                $env:DOTNET_EnableWriteXorExecute = '0'
                bash -c 'trap "" XFSZ; exec pwsh -NoProfile -NonInteractive -File "$1" "$2"' _ $Script (Join-Path $PSScriptRoot '..' '..' 'Code' 'HMAD' 'Private')
                (Get-Item -LiteralPath "$Other/Audit/contoso.com-2026-12.jsonl").Length | Should -Be 2000000
                Test-TestFolder 'data/HMAD/Audit' | Should -BeTrue -Because 'the take-over began'
                Get-TestTree 'data/HMAD' | Should -BeNullOrEmpty
                Start-TestSession
                Get-TestTree 'data/HMAD' | Should -Be @('data/HMAD/Audit/contoso.com-2026-12-oaduc.jsonl')
                (Get-TestFile 'data/HMAD/Audit/contoso.com-2026-12-oaduc.jsonl').Length | Should -Be 2000000
            } finally {
                $env:DOTNET_EnableWriteXorExecute = $null
                Remove-Item -LiteralPath $Other -Recurse -Force
            }
        }

        It 'Says once in the session that root made a folder HMAD of the user, and how to have it back' -Skip:($IsWindows -or [Environment]::IsPrivilegedProcess) {
            Set-TestFile 'data/HMAD/UpdateCheck.json' '{}'
            Set-TestFile 'config/HMAD/settings.json' '{}'
            Set-TestFile 'data/PSGPOTools/Logs/hgpm-2026-12-31.log' 'x'
            Mock Test-HMADRootOwner { $Path -like '*HMAD' }
            try {
                foreach ($Folder in 'data/HMAD', 'config/HMAD') { Set-TestMode $Folder '555' }
                # A command that says no warning asks first, as Show-PolicyAnalyzerAvalonia does.
                & { $WarningPreference = 'SilentlyContinue'; Start-TestSession; Get-OADUCLogPath } 3>&1 |
                    Should -Be (Join-Path $env:HMAD_USER_PATH 'data' 'HMAD' 'Logs')
                $Said = @(Invoke-HMADFolderTakeOver 3>&1)
                $Said.Count | Should -Be 1
                $Folders = foreach ($Folder in 'data', 'config') { Join-Path $env:HMAD_USER_PATH $Folder 'HMAD' }
                "$Said" | Should -BeLike "*sudo chown -R '$([Environment]::UserName)' '$($Folders[0])' '$($Folders[1])'*"
                # A path asked again, and with another variable.
                $env:OADUC_LOG_PATH = Join-Path $TestDrive 'other'
                @(Get-PSGPOUserSettingPath 3>&1) | Should -Be (Join-Path $Folders[1] 'settings.json')
            } finally {
                foreach ($Folder in 'data/HMAD', 'config/HMAD') { Set-TestMode $Folder '755' }
            }
            # Nothing to say of one of root where the account can write.
            $env:OADUC_LOG_PATH = $null
            Start-TestSession 3>&1 | Should -BeNullOrEmpty
            Get-TestFile 'data/HMAD/Logs/hgpm-2026-12-31.log' | Should -Be 'x'
        }

        It 'Names the former folders root made too: nothing of them can be taken over (<Owned>)' -Skip:($IsWindows -or [Environment]::IsPrivilegedProcess) -ForEach @(
            @{ Owned = 'data/PSGPOTools' }
            @{ Owned = 'data/PSGPOTools/Logs' }
        ) {
            Set-TestFile 'data/PSGPOTools/Logs/audit-waiting.jsonl' '{"Folder":"/x","Name":"a.jsonl","Line":"{}"}'
            Set-TestFile 'data/OADUC/Logs/oaduc-2026-12-31.log' 'x'
            $script:OwnedPath = Join-Path $env:HMAD_USER_PATH $Owned
            Mock Test-HMADRootOwner { $Path -eq $script:OwnedPath }
            try {
                foreach ($Folder in 'data/PSGPOTools/Logs', 'data/PSGPOTools') { Set-TestMode $Folder '555' }
                $Said = @(Start-TestSession 3>&1)
                $Said.Count | Should -Be 1
                $Former = Join-Path $env:HMAD_USER_PATH 'data' 'PSGPOTools'
                "$Said" | Should -BeLike "$Former is root's: HMAD cannot take over what a former version left in $Former (*changes that wait for the audit log*sudo chown -R '$([Environment]::UserName)' '$Former'"
                @(Invoke-HMADFolderTakeOver 3>&1) | Should -BeNullOrEmpty -Because 'it is said once in the session'
                Test-TestFolder 'data/OADUC' | Should -BeFalse -Because 'the folder of the user is taken over'
            } finally {
                foreach ($Folder in 'data/PSGPOTools', 'data/PSGPOTools/Logs') { if (Test-TestFolder $Folder) { Set-TestMode $Folder '755' } }
            }
            # Root's, but this account can write there: taken over by the next session, and nothing to say.
            Start-TestSession 3>&1 | Should -BeNullOrEmpty
            Test-TestFolder 'data/PSGPOTools' | Should -BeFalse
            @(Read-PSGPOAuditSpool).Count | Should -Be 1
        }

        It 'Names the folder above too when root made it: without it, the folder HMAD cannot be made (<Former> root''s)' -Skip:($IsWindows -or [Environment]::IsPrivilegedProcess) -ForEach @(
            @{ Former = 'The former folder is' }
            @{ Former = 'The former folder is not' }
        ) {
            Set-TestFile 'data/PSGPOTools/Logs/audit-waiting.jsonl' '{"Folder":"/x","Name":"a.jsonl","Line":"{}"}'
            $Place = Join-Path $env:HMAD_USER_PATH 'data'
            $script:OwnedPath = @($Place) + @(if ($Former -notlike '*not') { Join-Path $Place 'PSGPOTools' })
            Mock Test-HMADRootOwner { $Path -in $script:OwnedPath }
            $User = [Environment]::UserName
            try {
                foreach ($Folder in 'data/PSGPOTools', 'data') { Set-TestMode $Folder '555' }
                $Said = @(Start-TestSession 3>&1)
                $Said.Count | Should -Be 1
                "$Said" | Should -BeLike "*HMAD cannot make its folder in $Place*open a new session: sudo chown '$User' '$Place'$(if ($Former -notlike '*not') { " && sudo chown -R '$User' '$(Join-Path $Place 'PSGPOTools')'" })"
            } finally { foreach ($Folder in 'data', 'data/PSGPOTools') { Set-TestMode $Folder '755' } }
            Start-TestSession 3>&1 | Should -BeNullOrEmpty
            @(Read-PSGPOAuditSpool).Count | Should -Be 1
        }

        It 'Leaves a file another process has open where it is, and takes the others over' -Skip:(-not $IsWindows) {
            Set-TestFile 'data/PSGPOTools/Logs/hgpm-2026-12-31.log' 'open'
            Set-TestFile 'data/PSGPOTools/Logs/hgpm-2026-12-30.log' 'closed'
            $Stream = [System.IO.File]::Open((Join-Path $env:HMAD_USER_PATH 'data' 'PSGPOTools' 'Logs' 'hgpm-2026-12-31.log'), 'Open', 'Read', 'ReadWrite')
            try { Start-TestSession } finally { $Stream.Dispose() }
            Get-TestFile 'data/PSGPOTools/Logs/hgpm-2026-12-31.log' | Should -Be 'open'
            Get-TestFile 'data/HMAD/Logs/hgpm-2026-12-30.log' | Should -Be 'closed'
            Start-TestSession
            Get-TestFile 'data/HMAD/Logs/hgpm-2026-12-31.log' | Should -Be 'open'
            Test-TestFolder 'data/PSGPOTools' | Should -BeFalse
        }

        It 'Leaves what a variable replaces as it is, and takes over the rest: <Variable>' -ForEach @(
            @{ Variable = 'PSGPOTOOLS_SETTINGS_PATH'; Kept = @('config/PSGPOTools/settings.json') }
            @{ Variable = 'PSGPOTOOLS_LOG_PATH'; Kept = @('data/PSGPOTools/Logs/audit-waiting.jsonl', 'data/PSGPOTools/Logs/hgpm-2026-12-31.log') }
            @{ Variable = 'PSGPOTOOLS_CACHE_PATH'; Kept = @('cache/PSGPOTools/Admx/1.json') }
            @{ Variable = 'OADUC_SETTINGS_PATH'; Kept = @('config/OADUC/settings.json') }
            @{ Variable = 'OADUC_LOG_PATH'; Kept = @('data/OADUC/Logs/oaduc-2026-12-31.log') }
            @{ Variable = 'OADUC_DATA_PATH'; Kept = @('data/OADUC/Audit/contoso.com-2026-12.jsonl', 'data/OADUC/Logs/oaduc-2026-12-31.log') }
            @{ Variable = 'PSGPOTOOLS_BACKUP_PATH'; Kept = @() }
        ) {
            Set-TestFile 'config/PSGPOTools/settings.json' '{"Theme":"Dark"}'
            Set-TestFile 'config/OADUC/settings.json' '{"ManagedOnly":true}'
            Set-TestFile 'data/PSGPOTools/Logs/hgpm-2026-12-31.log' 'x'
            Set-TestFile 'data/PSGPOTools/Logs/audit-waiting.jsonl' '{"Folder":"/x","Name":"a.jsonl","Line":"{}"}'
            Set-TestFile 'data/OADUC/Logs/oaduc-2026-12-31.log' 'x'
            Set-TestFile 'data/OADUC/Audit/contoso.com-2026-12.jsonl' '{}'
            Set-TestFile 'cache/PSGPOTools/Admx/1.json' 'x'
            $Other = Join-Path $TestDrive "other-$([guid]::NewGuid())"
            [Environment]::SetEnvironmentVariable($Variable, $Other)
            Start-TestSession
            @(Get-TestTree | Where-Object { $_ -notlike '*/HMAD/*' }) | Should -Be $Kept
            # The two files of settings become one.
            $Taken = 7 - $Kept.Count - [int](-not ($Kept -like '*settings.json'))
            @(Get-TestTree | Where-Object { $_ -like '*/HMAD/*' }).Count | Should -Be $Taken
            Test-Path -LiteralPath $Other | Should -BeFalse
            if ($Variable -eq 'PSGPOTOOLS_SETTINGS_PATH') { (Get-PSGPOUserSetting).Theme | Should -BeNullOrEmpty -Because 'the file of the variable only' }
        }

        It 'Leaves a file of settings a variable names in a former folder with ~ (<Variable>)' -ForEach @(
            @{ Variable = 'PSGPOTOOLS_SETTINGS_PATH'; Name = 'PSGPO' }
            @{ Variable = 'OADUC_SETTINGS_PATH'; Name = 'OADUC' }
        ) {
            Set-TestFile 'config/PSGPOTools/server1.json' '{"Theme":"Dark"}'
            # The home folder is not the one of the tests: the path above it, then down.
            $HomeFolder = (Get-PSProvider -PSProvider FileSystem).Home
            $Relative = [System.IO.Path]::GetRelativePath($HomeFolder, (Join-Path $env:HMAD_USER_PATH 'config' 'PSGPOTools' 'server1.json'))
            if ([System.IO.Path]::IsPathFullyQualified($Relative)) { Set-ItResult -Skipped -Because 'the home folder is on another drive'; return }
            [Environment]::SetEnvironmentVariable($Variable, "~/$($Relative.Replace('\', '/'))")
            Start-TestSession
            Get-TestTree 'config' | Should -Be 'config/PSGPOTools/server1.json'
            (& "Get-${Name}UserSetting").Theme | Should -Be 'Dark'
        }

        It 'Leaves a path a variable names inside a former folder' {
            Set-TestFile 'data/PSGPOTools/Logs/hgpm-2026-12-31.log' 'hgpm'
            Set-TestFile 'data/PSGPOTools/shared/oaduc/oaduc-2026-12-31.log' 'oaduc'
            Set-TestFile 'data/PSGPOTools/shared/other.txt' 'other'
            $env:OADUC_LOG_PATH = Join-Path $env:HMAD_USER_PATH 'data' 'PSGPOTools' 'shared' 'oaduc'
            Start-TestSession
            Get-TestTree | Should -Be @('data/HMAD/Logs/hgpm-2026-12-31.log', 'data/HMAD/shared/other.txt', 'data/PSGPOTools/shared/oaduc/oaduc-2026-12-31.log')
        }

        It 'Changes nothing for a command run with -WhatIf, which still reads the former folders' {
            Set-TestFile 'config/PSGPOTools/settings.json' '{"Theme":"Dark"}'
            & { $WhatIfPreference = $true; (Get-PSGPOUserSetting).Theme } | Should -Be 'Dark'
            Get-TestTree | Should -Be @('config/PSGPOTools/settings.json')
            $null = Get-PSGPOUserSetting
            Get-TestTree | Should -Be @('config/HMAD/settings.json')
        }

        It 'Deletes nothing when a former folder is the folder HMAD by another name' -Skip:$IsWindows {
            Set-TestFile 'data/HMAD/Logs/hgpm-2026-12-31.log' 'x'
            Set-TestFile 'data/HMAD/PolicyDefinitions/a.admx' 'x'
            $null = New-Item -ItemType SymbolicLink -Path (Join-Path $env:HMAD_USER_PATH 'data' 'PSGPOTools') -Target (Join-Path $env:HMAD_USER_PATH 'data' 'HMAD')
            # And one of its folders only.
            Set-TestFile 'data/OADUC/Logs/oaduc-2026-12-31.log' 'y'
            $null = New-Item -ItemType SymbolicLink -Path (Join-Path $env:HMAD_USER_PATH 'data' 'OADUC' 'PolicyDefinitions') -Target (Join-Path $env:HMAD_USER_PATH 'data' 'HMAD' 'PolicyDefinitions')
            Start-TestSession
            Get-TestFile 'data/HMAD/Logs/hgpm-2026-12-31.log' | Should -Be 'x'
            Get-TestFile 'data/HMAD/PolicyDefinitions/a.admx' | Should -Be 'x'
            Get-TestFile 'data/HMAD/Logs/oaduc-2026-12-31.log' | Should -Be 'y'
        }

        It 'Deletes nothing a link of the folder HMAD leads to' -Skip:$IsWindows {
            Set-TestFile 'config/PSGPOTools/settings.json' '{"Theme":"Dark"}'
            Set-TestFile 'data/PSGPOTools/Logs/hgpm-2026-12-31.log' 'x'
            foreach ($Path in 'config/{0}/settings.json', 'data/{0}/Logs/hgpm-2026-12-31.log') {
                $Link = Join-Path $env:HMAD_USER_PATH ($Path -f 'HMAD')
                $null = New-Item -ItemType Directory -Path (Split-Path -Parent $Link) -Force
                $null = New-Item -ItemType SymbolicLink -Path $Link -Target (Join-Path $env:HMAD_USER_PATH ($Path -f 'PSGPOTools'))
            }
            Start-TestSession
            Get-TestFile 'config/PSGPOTools/settings.json' | Should -Be '{"Theme":"Dark"}'
            (Get-PSGPOUserSetting).Theme | Should -Be 'Dark'
            Get-TestFile 'data/HMAD/Logs/hgpm-2026-12-31.log' | Should -Be 'x'
        }

        It 'Loses nothing when several consoles begin at once' {
            # The start of several processes, each with the files of the take-over only.
            foreach ($Number in 1..40) {
                Set-TestFile "data/PSGPOTools/Logs/hgpm-2026-11-$('{0:00}' -f $Number).log" "hgpm $Number"
                Set-TestFile "data/OADUC/Logs/oaduc-2026-11-$('{0:00}' -f $Number).log" "oaduc $Number"
                Set-TestFile "data/OADUC/Audit/domain$Number-2026-11.jsonl" "{`"n`":$Number}"
            }
            Set-TestFile 'data/PSGPOTools/Logs/audit-waiting.jsonl' 'hgpm'
            Set-TestFile 'data/OADUC/Logs/audit-waiting.jsonl' 'oaduc'
            Set-TestFile 'config/PSGPOTools/settings.json' '{"Theme":"Dark"}'
            Set-TestFile 'config/OADUC/settings.json' '{"ManagedOnly":true}'
            $Private = Join-Path $PSScriptRoot '..' '..' 'Code' 'HMAD' 'Private'
            $Script = Join-Path $TestDrive 'begin.ps1'
            Set-Content -LiteralPath $Script -Value @'
param([string]$Private, [string]$Go)
foreach ($File in 'HMADUserFolder', 'HMADFolderTakeOver', 'HMADUserSetting') { . (Join-Path $Private "$File.ps1") }
[System.IO.File]::WriteAllText("$Go.$PID", '')
while (-not [System.IO.File]::Exists($Go)) { [System.Threading.Thread]::Sleep(2) }
Invoke-HMADFolderTakeOver
'@
            $Go = Join-Path $TestDrive 'go'
            $Processes = @(foreach ($Number in 1..4) { Start-Process -FilePath (Get-Process -Id $PID).Path -ArgumentList '-NoProfile', '-File', "`"$Script`"", "`"$Private`"", "`"$Go`"" -PassThru -NoNewWindow })
            $Until = [datetime]::UtcNow.AddSeconds(60)
            while (@(Get-ChildItem -Path "$Go.*").Count -lt 4 -and [datetime]::UtcNow -lt $Until) { Start-Sleep -Milliseconds 50 }
            Set-Content -LiteralPath $Go -Value ''
            $Processes | Wait-Process -Timeout 60
            @(Get-TestTree | Where-Object { $_ -notlike '*/HMAD/*' }) | Should -BeNullOrEmpty
            @(Get-TestTree 'data/HMAD/Logs').Count | Should -Be 82
            @(Get-TestTree 'data/HMAD/Audit').Count | Should -Be 40
            foreach ($Number in 1..40) {
                Get-TestFile "data/HMAD/Logs/hgpm-2026-11-$('{0:00}' -f $Number).log" | Should -Be "hgpm $Number"
                Get-TestFile "data/HMAD/Audit/domain$Number-2026-11-oaduc.jsonl" | Should -Be "{`"n`":$Number}"
            }
            $Settings = (Read-HMADSettingFile -Path (Join-Path $env:HMAD_USER_PATH 'config' 'HMAD' 'settings.json')).Values
            "$($Settings.Theme) $($Settings.ManagedOnly)" | Should -Be 'Dark True'
        }
    }

    Describe 'The changes that wait for the audit log, of a former folder' {
        BeforeEach {
            $null = New-TestUser
            Use-PSGPODomainConfiguration -Directory $null
            Use-OADUCDomainConfiguration -Directory $null
            Mock Write-PSGPOSystemLog { }
            Mock Write-OADUCSystemLog { }
        }

        It 'Are written with the next change, before it, then deleted (GPO console)' {
            $Directory = Import-PSGPODirectory -Path (Join-Path $PSScriptRoot '..' '..' 'HMAD' 'Samples' 'Directory.sample.json')
            $Folder = Join-Path $env:HMAD_USER_PATH 'share'
            $Line = { param($Text) ConvertTo-Json -InputObject @{ Folder = $Folder; Name = 'x-2026-12.jsonl'; Line = "{`"Text`":`"$Text`"}" } -Compress }
            Set-TestFile 'data/PSGPOTools/Logs/audit-waiting.jsonl' "$(& $Line 'one')`n$(& $Line 'two')`n"
            Set-TestFile 'data/HMAD/Logs/hgpm-audit-waiting.jsonl' "$(& $Line 'three')`n"
            @(Read-PSGPOAuditSpool | ForEach-Object { ($_.Line | ConvertFrom-Json).Text }) | Should -Be @('one', 'two', 'three')
            Write-PSGPOAuditEntry -Directory $Directory -Action 'SaveConfiguration' -Target 'here'
            @((Get-TestFile 'share/x-2026-12.jsonl') -split "`n" | Where-Object { $_ } | ForEach-Object { ($_ | ConvertFrom-Json).Text }) | Should -Be @('one', 'two', 'three')
            @(Get-TestTree 'data') | Should -BeNullOrEmpty -Because 'nothing waits any more'
            Write-PSGPOAuditEntry -Directory $Directory -Action 'SaveConfiguration' -Target 'here'
            @((Get-TestFile 'share/x-2026-12.jsonl') -split "`n" | Where-Object { $_ }).Count | Should -Be 3 -Because 'each is written once'
        }

        It 'Go on waiting in the file of the console when they cannot be written' {
            $Directory = Import-PSGPODirectory -Path (Join-Path $PSScriptRoot '..' '..' 'HMAD' 'Samples' 'Directory.sample.json')
            # A file where the folder should be.
            Set-TestFile 'share' ''
            Set-TestFile 'data/PSGPOTools/Logs/audit-waiting.jsonl' (ConvertTo-Json -InputObject @{ Folder = (Join-Path $env:HMAD_USER_PATH 'share'); Name = 'x.jsonl'; Line = '{"Text":"one"}' } -Compress)
            Write-PSGPOAuditEntry -Directory $Directory -Action 'SaveConfiguration' -Target 'here' -WarningAction SilentlyContinue
            @(Get-TestTree 'data' | Where-Object { $_ -like '*waiting*' }) | Should -Be @('data/HMAD/Logs/hgpm-audit-waiting.jsonl')
            @(Read-PSGPOAuditSpool).Count | Should -Be 1
        }

        It 'Do not make a failure of the change when they can be neither written nor kept: a warning says it (<Side>)' -Skip:($IsWindows -or [Environment]::IsPrivilegedProcess) -ForEach @(
            @{ Side = 'GPO console' }
            @{ Side = 'AD editor' }
        ) {
            # A folder HMAD root made, and a file where the backups, which hold the audit log of the GPO console, should be.
            Set-TestFile 'data/HMAD/UpdateCheck.json' '{}'
            Set-TestFile 'documents' ''
            Set-TestMode 'data/HMAD' '555'
            try {
                $Said = @(
                    if ($Side -eq 'GPO console') {
                        $Directory = Import-PSGPODirectory -Path (Join-Path $PSScriptRoot '..' '..' 'HMAD' 'Samples' 'Directory.sample.json')
                        Write-PSGPOAuditEntry -Directory $Directory -Action 'SaveConfiguration' -Target 'here' -ErrorAction Stop 3>&1
                    } else {
                        $Directory = Import-OADUCDirectory -Path (Join-Path $PSScriptRoot '..' '..' 'HMAD' 'OADUC' 'Samples' 'Directory.sample.json')
                        Write-OADUCAuditEntry -Directory $Directory -Action 'SaveConfiguration' -Target 'here' -ErrorAction Stop 3>&1
                    }
                )
            } finally { Set-TestMode 'data/HMAD' '755' }
            $Said.Count | Should -Be 1
            "$Said" | Should -BeLike "SaveConfiguration of here is done, but 1 change(s) are neither in the audit log (*) nor kept in $(Join-Path $env:HMAD_USER_PATH 'data' 'HMAD' 'Logs')*"
            # The log of the system has it: the only other trace.
            Should -Invoke $(if ($Side -eq 'GPO console') { 'Write-PSGPOSystemLog' } else { 'Write-OADUCSystemLog' }) -Times 1 -Exactly -ParameterFilter { $Level -eq 'Warning' -and $Message -like '*neither in the audit log*' }
        }

        It 'Do not stop the change that follows when they cannot be read, and are not written over (<Side>)' -ForEach @(
            @{ Side = 'GPO console'; Name = 'PSGPO'; File = 'hgpm'; Log = 'documents/HMAD Backups/Audit' }
            @{ Side = 'AD editor'; Name = 'OADUC'; File = 'oaduc'; Log = 'data/HMAD/Audit' }
        ) {
            $Directory = if ($Side -eq 'GPO console') { Import-PSGPODirectory -Path (Join-Path $PSScriptRoot '..' '..' 'HMAD' 'Samples' 'Directory.sample.json') }
            else { Import-OADUCDirectory -Path (Join-Path $PSScriptRoot '..' '..' 'HMAD' 'OADUC' 'Samples' 'Directory.sample.json') }
            $Change = @{ Directory = $Directory; Action = 'SaveConfiguration'; Target = 'here'; ErrorAction = 'Stop' }
            Set-TestFile "data/HMAD/Logs/$File-audit-waiting.jsonl" 'waits'
            # Another console is writing them.
            Mock "Read-${Name}AuditSpool" { throw 'The file is in use.' }
            & "Write-${Name}AuditEntry" @Change 3>&1 | Should -BeNullOrEmpty
            Get-TestFile (@(Get-TestTree $Log)[0]) | Should -BeLike '*"SaveConfiguration"*'

            Mock "Add-${Name}AuditLine" { throw 'The share is gone.' }
            & "Write-${Name}AuditEntry" @Change 3>&1 | Should -BeLike '*neither in the audit log (The share is gone.) nor kept in*: The file is in use.'
            Get-TestFile "data/HMAD/Logs/$File-audit-waiting.jsonl" | Should -Be 'waits'

            # A service without any folder for them.
            Mock "Get-${Name}AuditSpoolPath" { throw 'No home folder.' }
            & "Write-${Name}AuditEntry" @Change 3>&1 | Should -BeLike '*neither in the audit log (The share is gone.) nor kept: *'
        }

        It 'Go to the local log in the folder HMAD when they were for the one of the former folder (AD editor)' {
            $Directory = Import-OADUCDirectory -Path (Join-Path $PSScriptRoot '..' '..' 'HMAD' 'OADUC' 'Samples' 'Directory.sample.json')
            $Month = [datetime]::UtcNow.ToString('yyyy-MM')
            Set-TestFile "data/OADUC/Audit/corp.contoso.com-$Month.jsonl" "$(Add-OADUCAuditChain -Line '{"Text":"first"}')`n"
            Set-TestFile 'data/OADUC/Logs/audit-waiting.jsonl' (ConvertTo-Json -InputObject @{ Folder = (Join-Path $env:HMAD_USER_PATH 'data' 'OADUC' 'Audit'); Name = "corp.contoso.com-$Month.jsonl"; Line = '{"Text":"waited"}' } -Compress)
            Write-OADUCAuditEntry -Directory $Directory -Action 'SaveConfiguration' -Target 'here'
            Get-TestTree 'data' | Should -Be @("data/HMAD/Audit/corp.contoso.com-$Month-oaduc.jsonl")
            $Lines = @((Get-TestFile "data/HMAD/Audit/corp.contoso.com-$Month-oaduc.jsonl") -split "`n" | Where-Object { $_ })
            $Lines.Count | Should -Be 3
            @($Lines | ForEach-Object { ($_ | ConvertFrom-Json).Seq }) | Should -Be @(1, 2, 3) -Because 'the chain of the file goes on'
            ($Lines[1] | ConvertFrom-Json).PrevHash | Should -Be (Get-OADUCAuditLineHash -Line $Lines[0])
            @(Get-OADUCAuditLog -Path (Get-OADUCAuditPath) -WarningAction SilentlyContinue | Where-Object Action -EQ 'SaveConfiguration').Count | Should -Be 1
        }
    }
}
