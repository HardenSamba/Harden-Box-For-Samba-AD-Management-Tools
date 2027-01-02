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

        The forms are those of the domain when it changes them (Forms.json in
        SYSVOL\<domain>\HMAD, Import-HMADForm): the fields, their labels, those required, read only or
        hidden, the lists of values. Forms.json can have commands of PowerShell, which run with the
        account of this session.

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
        Domain controller to work on: its DNS name. By default, the PDC emulator of the domain of the
        computer. For a domain, give -DomainName: Kerberos and the certificates need the name of a
        domain controller, which HMAD then finds.
    .PARAMETER DomainName
        Domain to work on, by its DNS name: one this computer may not be in. Its domain controllers are
        found in the DNS, the PDC emulator first; with -Server, this domain controller is used, and it
        must be one of this domain.
    .PARAMETER Credential
        Account to connect with; by default, the account of the session (its Kerberos ticket on
        Linux: run kinit first).
    .PARAMETER UseSsl
        Connects with LDAPS (port 636).
    .PARAMETER Language
        Language of the interface: en-US or fr-FR; by default the one chosen last in the window, else
        the one of the session, English when the module has no translation for it.
    .PARAMETER FormPath
        A Forms.json of this computer, used instead of the one of the domain: to try it before
        Import-HMADForm. It is read again when it changes: close a form and open it again.
    .PARAMETER FormCommand
        Whether the commands of Forms.json run: Auto (by default: only those of the domain of this
        computer or of the account of the session, and those of -FormPath), Always (those of the domain of -Server or
        -DomainName too, which you trust, but not those of a domain chosen later with Change...) or Never
        (the forms are used without what their commands give).
    .EXAMPLE
        Start-HMAD

        Opens HMAD on the domain of the computer.
    .EXAMPLE
        Start-HMAD -View Users -DomainName corp.example -Credential (Get-Credential) -UseSsl

        Opens it on the users and computers of a domain the computer is not in, with an account of this
        domain.
    .EXAMPLE
        Start-HMAD -Server dc2.corp.example

        Opens it on a domain controller, rather than on the PDC emulator.
    .EXAMPLE
        Start-HMAD -View Users -FormPath ./Forms.json

        Tries the forms of a file before the domain has them.
    .EXAMPLE
        Start-OADUC

        The same window, on the users and computers.
    .LINK
        https://github.com/HardenSamba/Harden-Box-For-Samba-AD-Management-Tools/blob/master/docs/en/reference/commands/start-hmad.md
    .LINK
        Get-HMADForm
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

        [string]$Language,

        [string]$FormPath,

        [ValidateSet('Auto', 'Always', 'Never')] [string]$FormCommand = 'Auto',

        [string]$DomainName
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
    # Said here, before a window opens: an address, or what is no name.
    if ($DomainName) { $null = Resolve-HMADDnsName -Name $DomainName }
    $parameters = @{}
    foreach ($name in 'Server', 'DomainName', 'Credential', 'UseSsl') { if ($PSBoundParameters.ContainsKey($name)) { $parameters[$name] = $PSBoundParameters[$name] } }
    if ($FormPath) {
        $file = Get-Item -LiteralPath $FormPath -ErrorAction SilentlyContinue
        if ($file -isnot [System.IO.FileInfo]) {
            $PSCmdlet.ThrowTerminatingError([System.Management.Automation.ErrorRecord]::new([System.IO.FileNotFoundException]::new("There is no file '$FormPath'."), 'FormsNotFound', 'ObjectNotFound', $FormPath))
        }
        $script:HMADFormPath = $file.FullName
    }
    $script:HMADFormCommandMode = $FormCommand
    $script:HMADFormCommandStart = $null
    Clear-HMADFormState
    try { Start-HMADWindow -View $View -DomainParameters $parameters -Language $Language } finally {
        $script:HMADFormPath = ''
        $script:HMADFormCommandMode = 'Auto'
        $script:HMADFormCommandStart = $null
    }
}
