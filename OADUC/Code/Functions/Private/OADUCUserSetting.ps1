<#
    Settings of the user kept between sessions (what the window shows): <config>/HMAD/settings.json
    (~/.config on Linux, %APPDATA% on Windows), the file of the GPO console too (HMADUserSetting.ps1).
    Unreadable settings are as no settings. They are the user's own: the settings of the domain are in its configuration
    (OADUCConfiguration.ps1).
#>

function Get-OADUCUserSettingPath {
    [CmdletBinding()]
    [OutputType([string])]
    param()

    if ($env:OADUC_SETTINGS_PATH) { return Resolve-HMADSettingPath -Path $env:OADUC_SETTINGS_PATH }
    Join-Path (Get-HMADUserFolder -Kind Config) 'settings.json'
}

function Get-OADUCUserSetting {
    [CmdletBinding()]
    param()

    # The former file while it could not be taken over; a file of a variable has none.
    Get-HMADSetting -Path (Get-OADUCUserSettingPath) -FormerPath $(if (-not $env:OADUC_SETTINGS_PATH) { Get-HMADFormerPath -Kind Config -Path 'settings.json' -Name 'OADUC' })
}

function Set-OADUCUserSetting {
    [CmdletBinding(SupportsShouldProcess)]
    param([Parameter(Mandatory)] [hashtable]$Values)

    $path = Get-OADUCUserSettingPath
    if (-not $PSCmdlet.ShouldProcess($path, 'Save the settings')) { return }
    Set-HMADSetting -Path $path -Values $Values -Shared:(-not $env:OADUC_SETTINGS_PATH)
}
