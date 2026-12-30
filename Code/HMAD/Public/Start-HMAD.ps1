function Start-HMAD {
    <#
    .SYNOPSIS
        Opens HMAD: every tool of the module in one window.
    .DESCRIPTION
        One window with a navigation bar: Group Policy (the management of the GPOs, the WMI filter
        creator, Policy Analyzer), the users and computers, the password policies, the delegation,
        the DNS, the DHCP, the sites, the AD editor, the audit log and the configuration. A tool
        opens the first time it is chosen and stays as it was left when another one is chosen, so
        that nothing typed or selected is lost.

        The language and the theme are chosen in the header, for every tool, and kept for the next
        time. The keys Ctrl+1 to Ctrl+0 show the tools in their order. F5 reads the domain again in
        Group Policy Management and in the tools of the directory, except the audit log and the
        configuration; Ctrl+F searches in Group Policy Management and in the users and computers.

        When the domain has no central store, the Group Policy tool offers to create it and to
        download the ADMX files of Microsoft and of the products chosen.

        When the DNS partitions of the domain have no domain of reference for their permissions, which
        Samba leaves out when it makes a domain, a banner recommends Repair-OADUCDnsPartition to an
        account that may write it. It is optional: HMAD writes nothing by itself, and the banner can
        be closed for now (Later) or for good (Do not recommend again).

        Start-HGPM and Start-OADUC are aliases of this command: Start-HGPM opens the window on the
        Group Policy tool, Start-OADUC on the users and computers. Each tool still has its own
        command, which opens it in a window of its own (Show-GPOManagerAvalonia,
        Show-OADUCUsersAndComputers, Show-OADUCDnsManager...).

        Hosted on Avalonia UI under PowerShell 7.4+, on Windows and Linux; the call blocks until the
        window is closed.
    .PARAMETER View
        The tool shown first: Gpo, Users, Passwords, Delegation, Dns, Dhcp, Sites, Editor, Audit or
        Configuration.
    .PARAMETER Server
        Domain controller, or domain, to work on; by default, those of the computer.
    .PARAMETER Credential
        Account to connect with; by default, the account of the session (its Kerberos ticket on
        Linux: run kinit first).
    .PARAMETER UseSsl
        Connects with LDAPS (port 636).
    .PARAMETER Language
        Language of the interface: en-US or fr-FR; by default the one chosen last in the window, else
        the one of the session, English when the module has no translation for it.
    .EXAMPLE
        Start-HMAD

        Opens HMAD on the domain of the computer.
    .EXAMPLE
        Start-HMAD -View Users -Server dc1.corp.example -Credential (Get-Credential)

        Opens it on the users and computers of a domain the computer is not in.
    .EXAMPLE
        Start-OADUC

        The same window, on the users and computers.
    .LINK
        https://github.com/HardenSamba/Harden-Box-For-Samba-AD-Management-Tools/blob/master/docs/en/reference/commands/start-hmad.md
    .LINK
        Show-GPOManagerAvalonia
    .LINK
        Show-OADUCUsersAndComputers
    #>
    [CmdletBinding()]
    [Alias('Start-HGPM', 'Start-OADUC')]
    param(
        # Checked below, not by a ValidateSet: the language was the first argument of Start-HGPM and
        # Start-OADUC.
        [ArgumentCompletions('Gpo', 'Users', 'Passwords', 'Delegation', 'Dns', 'Dhcp', 'Sites', 'Editor', 'Audit', 'Configuration')]
        [string]$View,

        [string]$Server,

        [pscredential]$Credential,

        [switch]$UseSsl,

        [string]$Language
    )

    $alias = if ($MyInvocation.InvocationName -match '(?:^|\\)(Start-HGPM|Start-OADUC)$') { $Matches[1] }
    if ($alias -and -not $Language -and $View -match '^[a-z]{2}(-[a-z]{2})?$') { $Language, $View = $View, '' }
    $tools = 'Gpo', 'Users', 'Passwords', 'Delegation', 'Dns', 'Dhcp', 'Sites', 'Editor', 'Audit', 'Configuration'
    if ($View -and $View -notin $tools) {
        $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new([System.ArgumentException]::new("HMAD has no tool '$View': give one of $($tools -join ', ').", 'View'), 'ToolNotFound', 'InvalidArgument', $View))
    }
    if (-not $View) { $View = if ($alias -eq 'Start-OADUC') { 'Users' } else { 'Gpo' } }
    if (-not $Language) {
        $Language = (Get-PSGPOUserSetting).Language
        if (-not $Language) { $Language = [cultureinfo]::CurrentUICulture.Name }
    }
    $parameters = @{}
    foreach ($name in 'Server', 'Credential', 'UseSsl') { if ($PSBoundParameters.ContainsKey($name)) { $parameters[$name] = $PSBoundParameters[$name] } }
    Start-HMADWindow -View $View -DomainParameters $parameters -Language $Language
}
