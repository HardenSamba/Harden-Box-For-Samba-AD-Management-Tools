<#
    The theme of the consoles of the directory: the one of HMAD, the same in every window, chosen in
    any of them and kept in the settings of the user (PSGPOTheme.ps1, which has the code).
#>

# Whether the consoles are dark.
function Get-OADUCThemeIsDark {
    [CmdletBinding()]
    [OutputType([bool])]
    param()

    Get-PSGPOThemeIsDark
}

# A window that follows the theme of the session, with the text and icon of its button when it has one.
function Register-OADUCThemeWindow {
    [CmdletBinding()]
    param(
        [Parameter(Mandatory)] $Window,
        $ToggleText,
        $ToggleIcon
    )

    Register-PSGPOThemeWindow -Window $Window -ToggleText $ToggleText -ToggleIcon $ToggleIcon
}

# The other theme, for every window open, and kept in the settings of the user for the others.
function Switch-OADUCTheme {
    [CmdletBinding()]
    param()

    Switch-PSGPOTheme
}
