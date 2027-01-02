#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.5.0' }

# The folders of the user HMAD reads and writes: where they are, and that the tests never have those
# of the person who runs them (CI/Invoke-Tests.ps1).
BeforeDiscovery {
    $ModuleManifest = Join-Path $PSScriptRoot '..' '..' 'HMAD' 'HMAD.psd1'
    Get-Module HMAD | Remove-Module -Force
    Import-Module $ModuleManifest -Force
}

InModuleScope -ModuleName HMAD {
    BeforeDiscovery {
        # An account that is root in a namespace of its own: the files of the real root are those of
        # another one there. Refused on some systems (Ubuntu). Set here: -Skip is read in the module.
        $NoNamespace = $true
        if ($IsLinux -and -not [Environment]::IsPrivilegedProcess -and (Get-Command -Name 'unshare' -CommandType Application -ErrorAction Ignore)) {
            $null = unshare --map-root-user true 2>&1
            $NoNamespace = $LASTEXITCODE -ne 0
        }
    }

    BeforeAll {
        # Every path HMAD finds by itself, by name.
        function Get-TestUserPath {
            [ordered]@{
                'Settings (HGPM)' = Get-PSGPOUserSettingPath
                'Settings (OADUC)' = Get-OADUCUserSettingPath
                'Log (HGPM)' = Get-PSGPOLogPath
                'Log (OADUC)' = Get-OADUCLogPath
                'Data (OADUC)' = Get-OADUCDataPath
                'Waiting changes (HGPM)' = Get-PSGPOAuditSpoolPath
                'Waiting changes (OADUC)' = Get-OADUCAuditSpoolPath
                'Audit log (HGPM)' = Get-PSGPOAuditPath
                'Audit log (OADUC)' = Get-OADUCAuditPath
                'Backups' = Get-PSGPOLocalBackupPath
                'ADMX cache' = Get-PSGPOAdmxCacheFolder
                'Copy of the central store' = (Get-PSGPOAdmxStoreCopyPath -DomainName 'contoso.com').Root
                'ADMX files' = @(Get-PSGPOAdmxInstallFolder)[-1]
                'Avalonia (HGPM)' = @(Get-PSGPOAvaloniaFolder -Rid 'linux-x64')[-1]
                'Avalonia (OADUC)' = @(Get-OADUCAvaloniaFolder -Rid 'linux-x64')[-1]
                'Releases (HGPM)' = Get-PSGPOUpdateCheckPath
                'Releases (OADUC)' = Get-OADUCUpdateCheckPath
            }
        }
        # The variables that replace a path, those of HMAD and of the system.
        $Variables = @('PSGPOTOOLS_SETTINGS_PATH', 'PSGPOTOOLS_LOG_PATH', 'PSGPOTOOLS_CACHE_PATH', 'PSGPOTOOLS_BACKUP_PATH',
            'OADUC_SETTINGS_PATH', 'OADUC_LOG_PATH', 'OADUC_DATA_PATH', 'HMAD_USER_PATH')
        $Before = @{}
        foreach ($Name in $Variables) { $Before[$Name] = [Environment]::GetEnvironmentVariable($Name) }
        $Temporary = [System.IO.Path]::GetFullPath([System.IO.Path]::GetTempPath())
    }

    Describe 'The tests have folders of their own' {
        AfterEach { foreach ($Name in $Variables) { [Environment]::SetEnvironmentVariable($Name, $Before[$Name]) } }

        It 'Gives each path below the temporary folder (CI/Invoke-Tests.ps1)' {
            $Paths = Get-TestUserPath
            foreach ($Name in $Paths.Keys) { $Paths[$Name] | Should -BeLike "$Temporary*" -Because "$Name must not be the one of the user" }
        }

        It 'Does so without the variables of each path too: HMAD_USER_PATH stands for all the places of the system' {
            $env:HMAD_USER_PATH | Should -BeLike "$Temporary*"
            foreach ($Name in $Variables) { if ($Name -ne 'HMAD_USER_PATH') { [Environment]::SetEnvironmentVariable($Name, $null) } }
            $Paths = Get-TestUserPath
            foreach ($Name in $Paths.Keys) { $Paths[$Name] | Should -BeLike "$([System.IO.Path]::GetFullPath($env:HMAD_USER_PATH))*" -Because "$Name must be below HMAD_USER_PATH" }
            foreach ($Kind in 'Config', 'Data', 'Install', 'Cache', 'Documents') { Get-HMADUserRoot -Kind $Kind | Should -BeLike "$([System.IO.Path]::GetFullPath($env:HMAD_USER_PATH))*" }
        }

        It 'Has one function that asks the system for a folder: a path written elsewhere would not be isolated' {
            $Root = Join-Path $PSScriptRoot '..' '..'
            $Found = foreach ($Folder in 'Code', (Join-Path 'OADUC' 'Code')) {
                foreach ($File in Get-ChildItem -LiteralPath (Join-Path $Root $Folder) -Recurse -File -Filter '*.ps1' | Where-Object Name -NE 'HMADUserFolder.ps1' |
                        Where-Object { Select-String -LiteralPath $_.FullName -Pattern 'GetFolderPath|\$env:(XDG_|LOCALAPPDATA|APPDATA|USERPROFILE)' -Quiet }) {
                    $Tokens = $null
                    $null = [System.Management.Automation.Language.Parser]::ParseFile($File.FullName, [ref]$Tokens, [ref]$null)
                    # Not the comments: the help names these places.
                    @($Tokens | Where-Object { $_.Kind -ne 'Comment' -and $_.Text -match '^GetFolderPath$|\$env:(XDG_\w+|(LOCAL)?APPDATA|USERPROFILE)\b' }) | ForEach-Object { "$($File.Name):$($_.Extent.StartLineNumber)" }
                }
            }
            $Found | Should -BeNullOrEmpty -Because 'Get-HMADUserRoot gives the folders of the user'
        }
    }

    Describe 'The places of the system' {
        AfterEach { foreach ($Name in $Variables) { [Environment]::SetEnvironmentVariable($Name, $Before[$Name]) } }
        BeforeEach { foreach ($Name in $Variables) { [Environment]::SetEnvironmentVariable($Name, $null) } }

        It 'Follows XDG_DATA_HOME and XDG_CACHE_HOME' -Skip:$IsWindows {
            $Data = $env:XDG_DATA_HOME
            $Cache = $env:XDG_CACHE_HOME
            try {
                # The names only: nothing is read nor moved there.
                $env:XDG_DATA_HOME = Join-Path $TestDrive 'data'
                $env:XDG_CACHE_HOME = Join-Path $TestDrive 'cache'
                Get-HMADUserRoot -Kind Data | Should -Be (Join-Path $TestDrive 'data')
                Get-HMADUserRoot -Kind Cache | Should -Be (Join-Path $TestDrive 'cache')
                $env:XDG_DATA_HOME = $env:XDG_CACHE_HOME = $null
                Get-HMADUserRoot -Kind Data | Should -Be (Join-Path $HOME '.local' 'share')
                Get-HMADUserRoot -Kind Cache | Should -Be (Join-Path $HOME '.cache')
            } finally {
                $env:XDG_DATA_HOME = $Data
                $env:XDG_CACHE_HOME = $Cache
            }
        }

        It 'Gives a folder for each place' {
            foreach ($Kind in 'Config', 'Data', 'Install', 'Cache', 'Documents') { Get-HMADUserRoot -Kind $Kind | Should -Not -BeNullOrEmpty }
        }

        It 'Gives root folders of its own when the home folder is the one of another account, the documents aside' -Skip:$IsWindows {
            Mock Test-HMADOtherAccountPlace { $true }
            $Own = if ($IsMacOS) { '/var/root' } else { '/root' }
            Get-HMADUserRoot -Kind Config | Should -Be $(if ($IsMacOS) { "$Own/Library/Application Support" } else { "$Own/.config" })
            Get-HMADUserRoot -Kind Install | Should -Be $(if ($IsMacOS) { "$Own/Library/Application Support" } else { "$Own/.local/share" })
            Get-HMADUserRoot -Kind Data | Should -Be "$Own/.local/share"
            Get-HMADUserRoot -Kind Cache | Should -Be "$Own/.cache"
            Get-HMADUserRoot -Kind Documents | Should -Not -BeLike "$Own/*"
        }

        It 'Knows the folders of another account by their owner, or the one above them, for root only' -Skip:$NoNamespace {
            Test-HMADOtherAccountPlace -Path '/usr' | Should -BeFalse -Because 'this account is not root'
            Test-HMADRootOwner -Path '/usr' | Should -BeTrue
            Test-HMADRootOwner -Path $TestDrive | Should -BeFalse
            $Script = Join-Path $TestDrive 'root.ps1'
            Set-Content -LiteralPath $Script -Value @'
param([string]$Private, [string]$Own)
. (Join-Path $Private 'HMADUserFolder.ps1')
$env:HMAD_USER_PATH = $null
# Its own folder first, then one of the real root: there, or not made yet.
foreach ($Root in $Own, '/usr', '/usr/not/made') {
    $env:XDG_DATA_HOME = $env:XDG_CACHE_HOME = $Root
    "$(Get-HMADUserRoot -Kind Data) $(Get-HMADUserRoot -Kind Cache)"
}
'@
            $Own = Join-Path $TestDrive 'own' 'share'
            $Private = Join-Path $PSScriptRoot '..' '..' 'Code' 'HMAD' 'Private'
            unshare --map-root-user pwsh -NoProfile -NonInteractive -File $Script $Private $Own |
                Should -Be @("$Own $Own", '/root/.local/share /root/.cache', '/root/.local/share /root/.cache')
        }

        It 'Gives the path of the logs to an account that has no place for its settings' {
            # A service without HOME: XDG_DATA_HOME only.
            $Data = Join-Path $TestDrive 'data'
            Mock Get-HMADUserRoot { Join-Path '' '.config' } -ParameterFilter { $Kind -eq 'Config' }
            Mock Get-HMADUserRoot { $Data } -ParameterFilter { $Kind -ne 'Config' }
            [AppDomain]::CurrentDomain.SetData('HMAD.FolderTakeOver', $null)
            try {
                Get-OADUCLogPath | Should -Be (Join-Path $Data 'HMAD' 'Logs')
                Get-PSGPOLogPath | Should -Be (Join-Path $Data 'HMAD' 'Logs')
                # What the audit log asks for first, before each change is written.
                { Read-OADUCAuditSpool; Read-PSGPOAuditSpool } | Should -Not -Throw
            } finally {
                [AppDomain]::CurrentDomain.SetData('HMAD.FolderTakeOver', $null)
            }
        }
    }
}
