# Commands

Each command has its page, its help with its parameters and examples: click its name.
`Get-Help <command> -Full` gives the same help in PowerShell, and `Get-Help <command> -Online` opens its
page. The commands that change the domain support `-WhatIf` and `-Confirm`. The parameters that
take an account (`-ApplyTo`, `-DenyTo`, `-Account`) complete the [well-known accounts](well-known-accounts.md)
with Tab.

The commands of the directory (`*-OADUC*`) have [their own table](https://github.com/HardenSamba/Harden-Box-For-Samba-AD-Management-Tools/blob/master/OADUC/docs/en/reference/commands.md).

## The domain

| Command | Does |
|---|---|
| [`Get-PSGPODirectory`](commands/get-psgpodirectory.md) `[-Server] [-DomainName] [-Credential] [-UseSsl] [-Port]` | reads the domain over LDAP: its OUs, GPOs, links, the rights of the account, the configuration of the domain and its approval workflow |
| [`Import-PSGPODirectory`](commands/import-psgpodirectory.md) `-Path` | reads a domain from a JSON description (offline, demonstrations, tests) |
| [`Show-GPOManagerAvalonia`](commands/show-gpomanageravalonia.md) `[-Server] [-DomainName] [-Credential] [-UseSsl] [-Directory] [-NoDirectory] [-PolicyDefinitions] [-UICulture] [-Language]` | opens the console |
| [`Get-PSGPOConfiguration`](commands/get-psgpoconfiguration.md) `[-Directory] [-Server]` | the configuration in use, and where it comes from |
| [`Move-HMADConfiguration`](commands/move-hmadconfiguration.md) `[-Directory] [-Server] [-Force]` | moves the configuration of the domain to the folder HMAD of SYSVOL, from `PSGPOTools` and `OADUC` ([update](../getting-started/installation.md#update-from-older)) |
| [`Test-PSGPOHealth`](commands/test-psgpohealth.md) `[-Name] [-Directory] [-Server] [-DomainController]` | checks the GPOs as GPMC and gpotool: their folder and versions in SYSVOL, their client-side extensions, the folders without a GPO, the links, and their replication on each domain controller |
| [`Test-PSGPOSecurityPosture`](commands/test-psgposecurityposture.md) `[-Directory] [-Server] [-SystemLog]` | checks who can create, change and link GPOs beyond the Tier 0 and the workflow, and who owns the folders of SYSVOL the computers and the consoles read; the High findings to the log of the system |
| [`Get-PSGPOReplicationStatus`](commands/get-psgporeplicationstatus.md) `[-Name] [-Directory] [-Server] [-DomainController]` | compares the GPOs of each domain controller, in its directory and its SYSVOL, to the baseline, as the Status tab of GPMC |

## GPOs

| Command | Does |
|---|---|
| [`Find-PSGPO`](commands/find-psgpo.md) `[-Name] [-Id] [-LinkedTo] [-Linked\|-NotLinked] [-WmiFilter] [-Account [-Permission]] [-Extension] [-Setting] [-Status] [-ApprovalState] [-Comment]` | searches the GPOs, as the Search of GPMC |
| [`New-PSGPO`](commands/new-psgpo.md) `-Name [-Template\|-StarterGpo] [-Status Enabled\|ComputerOnly\|UserOnly] [-Comment]` | creates a GPO, empty, from a template or from a Starter GPO |
| [`Copy-PSGPO`](commands/copy-psgpo.md) `-Name -TargetName [-CopyAcl]` | copies a GPO into a new GPO of its domain, as Copy and Paste of GPMC: its settings, status, WMI filter and comment, not its links |
| [`Get-PSGPOStarterGpo`](commands/get-psgpostartergpo.md) `[-Name]` | the Starter GPOs of the domain, System and Custom |
| [`New-PSGPOStarterGpo`](commands/new-psgpostartergpo.md) `-Name [-Description] [-FromGpo]` | creates a Starter GPO, empty or with the Administrative Templates of a GPO |
| [`Remove-PSGPOStarterGpo`](commands/remove-psgpostartergpo.md) `-Name` | deletes Custom Starter GPOs |
| [`Get-PSGPOModeling`](commands/get-psgpomodeling.md) `[-Computer] [-ComputerGroup] [-User] [-UserGroup] [-Site] [-Loopback] [-FalseWmiFilter]` | the GPOs a computer and a user would apply, from the directory, as Group Policy Modeling of GPMC |
| [`Get-PSGPOResult`](commands/get-psgporesult.md) `[-ComputerName] [-User] [-Scope] [-Path]` | what a computer and a user applied, as Group Policy Results (gpresult, samba-gpupdate --rsop) |
| [`Invoke-PSGPOUpdate`](commands/invoke-psgpoupdate.md) `[-ComputerName] [-Target] [-User] [-Force]` | has computers apply their GPOs now (gpupdate, Invoke-GPUpdate, samba-gpupdate) |
| [`Remove-PSGPO`](commands/remove-psgpo.md) `-Name [-BackupPath] [-NoBackup]` | deletes GPOs and their links, backed up first |
| [`Approve-PSGPO`](commands/approve-psgpo.md) `-Name [-CreatorRights ReadOnly\|EditSettings] [-ApplyTo] [-DenyTo] [-CreateFilteringGroups] [-GroupContainer] [-BackupPath]` | approves GPOs waiting for their approval, with their security filtering (and its groups) |
| [`Initialize-PSGPOWorkflow`](commands/initialize-psgpoworkflow.md) `[-Apply]` | checks, and with `-Apply` sets, the delegation of the creation of GPOs to the creators, once the central store exists |
| [`New-PSGPOLink`](commands/new-psgpolink.md) `-Name -Target [-Enforced] [-Disabled]` | links GPOs to the domain or an OU, with the lowest precedence |
| [`Set-PSGPOLink`](commands/set-psgpolink.md) `-Name -Target [-Enabled] [-Enforced] [-Order]` | enables, disables, enforces or moves links |
| [`Remove-PSGPOLink`](commands/remove-psgpolink.md) `-Name -Target` | deletes links, the GPOs kept |
| [`Set-PSGPOInheritance`](commands/set-psgpoinheritance.md) `-Target -Blocked` | blocks the inheritance of the domain or an OU, or not |
| [`Get-PSGPOInheritance`](commands/get-psgpoinheritance.md) `-Target` | the links of the domain or an OU by link order, and the GPOs that apply there by precedence, as the tabs of GPMC |
| [`Set-PSGPO`](commands/set-psgpo.md) `-Name [-NewName] [-Status Enabled\|ComputerOnly\|UserOnly\|Disabled] [-WmiFilter] [-NoWmiFilter] [-Comment]` | renames a GPO, sets the status, the WMI filter and the comment of GPOs |
| [`Get-PSGPOPermission`](commands/get-psgpopermission.md) `-Name` | the permissions of GPOs, as the Delegation tab of GPMC: each account and its level |
| [`Get-PSGPOReport`](commands/get-psgporeport.md) `-Name`, `-All` `[-ReportType Object\|Xml\|Html] [-Path]` | the report of GPOs, as Get-GPOReport of GPMC: details, links, delegation, settings, and what HMAD does not interpret |
| [`Set-PSGPOPermission`](commands/set-psgpopermission.md) `-Name -Account [-Permission GpoRead\|GpoApply\|GpoEdit\|GpoEditDeleteModifySecurity\|None] [-SecurityFiltering Add\|Remove]` | gives an account a level on GPOs, or changes their security filtering, in the directory and in SYSVOL |
| [`Get-PSGPOWmiFilter`](commands/get-psgpowmifilter.md) `[-Name]` | the WMI filters of the domain, their queries and their GPOs |
| [`New-PSGPOWmiFilter`](commands/new-psgpowmifilter.md) `-Name -Query [-Namespace] [-Description]` | creates a WMI filter |
| [`Set-PSGPOWmiFilter`](commands/set-psgpowmifilter.md) `-Name [-NewName] [-Description] [-Query] [-Namespace]` | changes the name, description or queries of a WMI filter |
| [`Remove-PSGPOWmiFilter`](commands/remove-psgpowmifilter.md) `-Name` | deletes WMI filters no GPO uses |
| [`Export-PSGPOWmiFilter`](commands/export-psgpowmifilter.md) `-Name -Path [-Force]`, `-InputObject -Path [-Domain]` | exports WMI filters to `.mof` files, as GPMC does; with `-InputObject`, filters written without a domain |
| [`Import-PSGPOWmiFilter`](commands/import-psgpowmifilter.md) `-Path [-Name]` | creates WMI filters from `.mof` files of GPMC or HMAD |
| [`Get-PSGPOWmiFilterPermission`](commands/get-psgpowmifilterpermission.md) `[-Name]` | who creates WMI filters (without `-Name`), who changes each filter, as the Delegation tabs of GPMC |
| [`Show-WmiFilterCreatorAvalonia`](commands/show-wmifiltercreatoravalonia.md) `[-Path] [-Server] [-DomainName] [-Credential] [-UseSsl] [-Language]` | opens the WMI filter creator: ready-made queries, query builder, check, test, `.mof` export, creation in the domain |
| [`Get-PSGPOWmiQueryTemplate`](commands/get-psgpowmiquerytemplate.md) `[-Id] [-Category] [-Value]` | the ready-made WQL queries of the creator, their parameters filled |
| [`Test-PSGPOWmiFilter`](commands/test-psgpowmifilter.md) `-Query [-Namespace]`, `-InputObject`, `-Path` `[-ComputerName] [-Credential]` | tests a WMI filter on a computer, as Windows evaluates it (Windows) |
| [`Set-PSGPOWmiFilterPermission`](commands/set-psgpowmifilterpermission.md) `[-Name] -Account -Permission WmiCreate\|WmiEdit\|WmiFullControl\|None` | delegates the creation of the WMI filters, or the change of a filter, with the ACEs of GPMC |

A name given with `-Name` is the name of the GPO, brackets included (`Servers [Lyon]`); with `*` or `?` it is a wildcard pattern. Two GPOs with the same name are each taken.

`-Directory` (from `Get-PSGPODirectory`) or `-Server` gives the domain to each of them; without
them, the domain of the computer is read.

```powershell
$Directory = Get-PSGPODirectory -Server dc.hardenbox.labo
New-PSGPO -Directory $Directory -Name 'T1 - Servers - Proxy' -Status ComputerOnly
Approve-PSGPO -Directory $Directory -Name 'T1 - Servers - Proxy' -ApplyTo 'APPLY_T1 - Servers - Proxy'
```

## Backups

| Command | Does |
|---|---|
| [`Backup-PSGPO`](commands/backup-psgpo.md) `-Path [-Name] [-Comment] [-Label] [-Approve] [-Force]` | backs up the GPOs that changed since their last backup |
| [`Get-PSGPOBackup`](commands/get-psgpobackup.md) `-Path [-Name] [-Id] [-Label] [-Approved] [-Template] [-Deleted]` | lists the backups, newest first; `-Deleted`: the recycle bin |
| [`Compare-PSGPOBackup`](commands/compare-psgpobackup.md) `-ReferenceBackup -DifferenceBackup` | what changed between two backups, setting by setting |
| [`Restore-PSGPO`](commands/restore-psgpo.md) `-Backup [-NoBackup] [-RestoreLink]` | puts a GPO back as a backup has it, or creates a deleted GPO again |
| [`Remove-PSGPOBackup`](commands/remove-psgpobackup.md) `-Backup` | deletes for good a GPO of the recycle bin: all its backups |
| [`Set-PSGPOBackup`](commands/set-psgpobackup.md) `-Backup [-Comment] [-AddLabel] [-RemoveLabel] [-Approve] [-Unapprove]` | changes the notes of a backup |
| [`Get-PSGPODrift`](commands/get-psgpodrift.md) `-Path [-Name] [-Label]` | compares each GPO to its approved version: `InSync`, `Drifted`, `NotApproved` |
| [`Get-PSGPOAuditLog`](commands/get-psgpoauditlog.md) `[-Path] [-Domain] [-Name] [-Action] [-Account] [-After] [-Before]` | what the consoles and the commands changed in the domain, newest first |
| [`Show-AuditLogAvalonia`](commands/show-auditlogavalonia.md) `[-Path] [-Directory \| -Server \| -DomainName] [-Language]` | opens the audit log in a window: filtered by period, domain, action and a search, the details of a change, the changes shown exported to CSV |
| [`Initialize-PSGPOAuditShare`](commands/initialize-psgpoauditshare.md) `[-Path] [-Directory \| -Server]` | prepares the share of the central audit log: a folder per tier, the permissions of the roles |
| [`Initialize-PSGPOBackupShare`](commands/initialize-psgpobackupshare.md) `[-Path] [-Directory \| -Server]` | prepares the share of the central backups: for Tier 0 only |
| [`Import-PSGPOAuditLog`](commands/import-psgpoauditlog.md) `-Path [-Destination] [-Remove]` | moves the log of a console into the central log, each change in the folder of the tier of its account |
| [`Invoke-PSGPOAuditRetention`](commands/invoke-psgpoauditretention.md) `[-Path] [-RetentionMonths] [-Directory \| -Server]` | archives the months of the audit log older than its retention, then deletes their files |
| [`Register-PSGPOEventSource`](commands/register-psgpoeventsource.md) | registers the event source HGPM of the Windows event log, once per computer |
| [`Get-PSGPOGpmcBackup`](commands/get-psgpogpmcbackup.md) `-Path [-Name]` | the backups of GPMC (`Backup-GPO`) of a folder |
| [`Import-PSGPO`](commands/import-psgpo.md) `-Path -TargetName [-SourceName] [-BackupId] [-MigrationTable] [-Exclusive] [-CreateIfNeeded] [-BackupPath] [-NoBackup]` | imports the settings of a backup (GPMC or HMAD) into a GPO, with a migration table |
| [`Get-PSGPOMigrationEntry`](commands/get-psgpomigrationentry.md) `-Path [-Name] [-IncludePermission]` | the accounts and UNC paths the settings of backups reference |
| [`New-PSGPOMigrationTable`](commands/new-psgpomigrationtable.md) `-Path -BackupPath [-Name] [-IncludePermission] [-MapByRelativeName] [-Force]` | writes a migration table (`.migtable`) for backups, as GPMC writes it |
| [`Get-PSGPOMigrationTable`](commands/get-psgpomigrationtable.md) `-Path` | reads a migration table of GPMC, checked |

```powershell
Backup-PSGPO -Path /srv/gpo-backups -Comment 'Nightly'
Get-PSGPODrift -Path /srv/gpo-backups | Where-Object State -EQ 'Drifted' | ForEach-Object Changes
```

## Policy Analyzer

| Command | Does |
|---|---|
| [`Show-PolicyAnalyzerAvalonia`](commands/show-policyanalyzeravalonia.md) `[-Path] [-Directory \| -Server \| -DomainName] [-PolicyDefinitions] [-Language]` | opens Policy Analyzer: rule sets compared in a window, as Policy Analyzer does |
| [`Get-PSGPOPolicyRuleSet`](commands/get-psgpopolicyruleset.md) `-Path \| -Name \| -Backup \| -GpmcBackupPath [-SetName]` | reads `.PolicyRules` files (the security baselines of Microsoft), or makes a rule set from GPOs of the domain, backups of HMAD or GPMC |
| [`Compare-PSGPOPolicyRuleSet`](commands/compare-psgpopolicyruleset.md) `-RuleSet [-DifferenceOnly] [-ConflictOnly]` | compares rule sets setting by setting, a column per set, as Policy Analyzer does |
| [`Export-PSGPOPolicyRuleSet`](commands/export-psgpopolicyruleset.md) `-RuleSet -Path [-Force]` | saves rule sets as a `.PolicyRules` file, which Policy Analyzer and `LGPO.exe /p` read |
| [`Export-PSGPOPolicyRuleComparison`](commands/export-psgpopolicyrulecomparison.md) `-InputObject -Path [-All] [-Force]` | saves a comparison as an Excel workbook, with the colours of Policy Analyzer |
| [`Import-PSGPOPolicyRuleSet`](commands/import-psgpopolicyruleset.md) `-RuleSet -TargetName [-PolicyName] [-Replace] [-CreateIfNeeded] [-BackupPath] [-NoBackup]` | writes the settings of a rule set in a GPO of the domain, as `LGPO.exe /p` applies it to a computer |

```powershell
$baseline = Get-PSGPOPolicyRuleSet -Path .\MSFT-Win11-v25H2.PolicyRules
$domain = Get-PSGPOPolicyRuleSet -Name 'Workstations - *' -SetName 'Domain'
Compare-PSGPOPolicyRuleSet -RuleSet $baseline, $domain -DifferenceOnly | Export-PSGPOPolicyRuleComparison -Path ./Differences.xlsx
```

## Administrative templates

| Command | Does |
|---|---|
| [`Initialize-PSGPOAdmx`](commands/initialize-psgpoadmx.md) `-Path [-UICulture]` | loads the ADMX and ADML files of a folder (local PolicyDefinitions or the central store) |
| [`Install-PSGPOAdmx`](commands/install-psgpoadmx.md) `[-UICulture] [-AllLanguages] [-Path] [-CentralStore] [-MsiPath] [-Force]` | installs the ADMX files of Windows from the package of Microsoft (checked), into a folder or the central store of the domain |
| [`Install-PSGPOProductAdmx`](commands/install-psgpoproductadmx.md) `-Name\|-SourcePath [-UICulture] [-AllLanguages] [-Path] [-CentralStore] [-PackagePath] [-Force]` | installs the ADMX files of other products (Office, Firefox, Adobe, Edge, Chrome, Google Update) from their publishers (checked), or of any product from a folder, into a folder or the central store of the domain |
| [`Get-PSGPOProductAdmx`](commands/get-psgpoproductadmx.md) `[-Name]` | the products whose ADMX files it installs, the version pinned and its languages |
| [`Get-PSGPOPolicy`](commands/get-psgpopolicy.md) `[-Scope Machine\|User]` | the policies loaded |
| [`Get-PSGPOCategory`](commands/get-psgpocategory.md) | their categories |
| [`Get-PSGPOSupportedOn`](commands/get-psgposupportedon.md) | the platforms they support |

```powershell
Initialize-PSGPOAdmx -Path C:\Windows\PolicyDefinitions -UICulture en-US
Get-PSGPOPolicy -Scope Machine | Where-Object DisplayName -Like '*biometrics*' | Select-Object DisplayName, Registry
```

## The module

| Command | Does |
|---|---|
| [`Start-HMAD`](commands/start-hmad.md) `[-View] [-Server] [-DomainName] [-Credential] [-UseSsl] [-Language] [-FormPath] [-FormCommand]` | opens [the window of HMAD](../features/start-hmad.md), with every tool; `Start-HGPM` and `Start-OADUC` are its aliases |
| [`Test-PSGPOUpdate`](commands/test-psgpoupdate.md) `[-Prerelease] [-Quiet] [-Repository]` | tells whether a newer version of HMAD is in its releases on GitHub (or in the repository given), and how to install it |
| [`Register-PSGPOAddOn`](commands/register-psgpoaddon.md) `-Name -Contract [-Version] [-Edition] [-WindowLogo] [-ReportHtml]` | for an add-on ([add-ons](../technical/add-ons.md)): registers it when it is imported, with its hooks |
| [`Get-PSGPOAddOnConfiguration`](commands/get-psgpoaddonconfiguration.md) `-Name [-Directory]` | for an add-on: a copy of its settings for the domain (`AddOns.<name>`) |
| [`Save-PSGPOAddOnConfiguration`](commands/save-psgpoaddonconfiguration.md) `-Directory -Name -Settings` | for an add-on: writes its settings for the domain, the others as they are (an administrator of the domain) |
| [`Get-PSGPOInterfaceLanguage`](commands/get-psgpointerfacelanguage.md) `[-ListAvailable]` | the language of the interface of the consoles, for the texts of an add-on |

## The forms of the domain

| Command | Does |
|---|---|
| [`Get-HMADForm`](commands/get-hmadform.md) `[-Name] [-Directory\|-Path]` | the forms [Forms.json](../features/forms.md) can change, their tabs and their fields |
| [`Export-HMADForm`](commands/export-hmadform.md) `-Path [-Name]\|-Directory\|-Server [-Force]` | writes a Forms.json to start from, every form of HMAD or those of `-Name`, or the one the domain has |
| [`Test-HMADForm`](commands/test-hmadform.md) `-Path [-Directory]` | checks a Forms.json, its attributes against the schema of the forest too |
| [`Import-HMADForm`](commands/import-hmadform.md) `-Path [-Directory] [-Server]` | gives the forms of a file to the domain |
| [`Remove-HMADForm`](commands/remove-hmadform.md) `[-Directory] [-Server]` | removes the forms of the domain: they are those of HMAD again |

## Password policies

| Command | Does |
|---|---|
| [`Show-PSOManagerAvalonia`](commands/show-psomanageravalonia.md) `[-Server] [-Credential] [-UseSsl] [-View Policies\|Resultant] [-Language]` | opens the console of the fine-grained password policies (PSO) |
| [`Get-PSGPOFineGrainedPasswordPolicy`](commands/get-psgpofinegrainedpasswordpolicy.md) `[-Name]` | the PSOs of the domain, by order of priority, with the users and groups they apply to |
| [`Get-PSGPODefaultPasswordPolicy`](commands/get-psgpodefaultpasswordpolicy.md) | the password policy of the domain, for the accounts no PSO applies to |
| [`New-PSGPOFineGrainedPasswordPolicy`](commands/new-psgpofinegrainedpasswordpolicy.md) `-Name -Precedence [-MinPasswordLength] [-MaxPasswordAge] [-LockoutThreshold] [-AppliesTo]...` | creates a PSO, with the settings of the Administrative Center by default |
| [`Set-PSGPOFineGrainedPasswordPolicy`](commands/set-psgpofinegrainedpasswordpolicy.md) `-Name [-NewName] [-Precedence] [-ProtectedFromAccidentalDeletion]...` | changes, renames, protects PSOs |
| [`Remove-PSGPOFineGrainedPasswordPolicy`](commands/remove-psgpofinegrainedpasswordpolicy.md) `-Name` | deletes PSOs not protected from accidental deletion |
| [`Add-PSGPOFineGrainedPasswordPolicySubject`](commands/add-psgpofinegrainedpasswordpolicysubject.md) `-Name -Subject` | applies PSOs to users and groups |
| [`Remove-PSGPOFineGrainedPasswordPolicySubject`](commands/remove-psgpofinegrainedpasswordpolicysubject.md) `-Name -Subject` | stops applying them |
| [`Get-PSGPOResultantPasswordPolicy`](commands/get-psgporesultantpasswordpolicy.md) `-Identity` | the PSO that applies to a user or a group, and why the others do not |

```powershell
New-PSGPOFineGrainedPasswordPolicy -Name 'PSO - Tier 1 Admins' -Precedence 10 -MinPasswordLength 16 -AppliesTo 'GPO-Tier1-Admins'
(Get-PSGPOResultantPasswordPolicy -Identity tiers1).Candidates | Format-Table Order, Name, Precedence, AppliesThrough, Status
```

## The names of GroupPolicy and ActiveDirectory

The commands that have the names, the parameters and the objects of the modules of Microsoft, for the
scripts written for them, on Windows and on Linux, against Active Directory and Samba AD. What each one
does as Microsoft's, and where it differs: [GroupPolicy](../compatibility-grouppolicy.md),
[ActiveDirectory](../compatibility-activedirectory.md).

<!-- The names of Microsoft: written by CI/Update-CommandReference.ps1 -->

| Object | Module of Microsoft | Commands |
|---|---|---|
| `GPInheritance` | GroupPolicy | [`Get-GPInheritance`](commands/get-gpinheritance.md), [`Set-GPInheritance`](commands/set-gpinheritance.md) |
| `GPLink` | GroupPolicy | [`New-GPLink`](commands/new-gplink.md), [`Remove-GPLink`](commands/remove-gplink.md), [`Set-GPLink`](commands/set-gplink.md) |
| `GPO` | GroupPolicy | [`Backup-GPO`](commands/backup-gpo.md), [`Copy-GPO`](commands/copy-gpo.md), [`Get-GPO`](commands/get-gpo.md), [`Import-GPO`](commands/import-gpo.md), [`New-GPO`](commands/new-gpo.md), [`Remove-GPO`](commands/remove-gpo.md), [`Rename-GPO`](commands/rename-gpo.md), [`Restore-GPO`](commands/restore-gpo.md) |
| `GPOReport` | GroupPolicy | [`Get-GPOReport`](commands/get-gporeport.md) |
| `GPPermission` | GroupPolicy | [`Get-GPPermission`](commands/get-gppermission.md), [`Set-GPPermission`](commands/set-gppermission.md) |
| `GPPrefRegistryValue` | GroupPolicy | [`Get-GPPrefRegistryValue`](commands/get-gpprefregistryvalue.md), [`Remove-GPPrefRegistryValue`](commands/remove-gpprefregistryvalue.md), [`Set-GPPrefRegistryValue`](commands/set-gpprefregistryvalue.md) |
| `GPRegistryValue` | GroupPolicy | [`Get-GPRegistryValue`](commands/get-gpregistryvalue.md), [`Remove-GPRegistryValue`](commands/remove-gpregistryvalue.md), [`Set-GPRegistryValue`](commands/set-gpregistryvalue.md) |
| `GPResultantSetOfPolicy` | GroupPolicy | [`Get-GPResultantSetOfPolicy`](commands/get-gpresultantsetofpolicy.md) |
| `GPStarterGPO` | GroupPolicy | [`Get-GPStarterGPO`](commands/get-gpstartergpo.md), [`New-GPStarterGPO`](commands/new-gpstartergpo.md) |
| `GPUpdate` | GroupPolicy | [`Invoke-GPUpdate`](commands/invoke-gpupdate.md) |
| `ADAccount` | ActiveDirectory | [`Disable-ADAccount`](commands/disable-adaccount.md), [`Enable-ADAccount`](commands/enable-adaccount.md), [`Search-ADAccount`](commands/search-adaccount.md), [`Unlock-ADAccount`](commands/unlock-adaccount.md) |
| `ADAccountAuthorizationGroup` | ActiveDirectory | [`Get-ADAccountAuthorizationGroup`](commands/get-adaccountauthorizationgroup.md) |
| `ADAccountControl` | ActiveDirectory | [`Set-ADAccountControl`](commands/set-adaccountcontrol.md) |
| `ADAccountExpiration` | ActiveDirectory | [`Clear-ADAccountExpiration`](commands/clear-adaccountexpiration.md), [`Set-ADAccountExpiration`](commands/set-adaccountexpiration.md) |
| `ADAccountPassword` | ActiveDirectory | [`Set-ADAccountPassword`](commands/set-adaccountpassword.md) |
| `ADComputer` | ActiveDirectory | [`Get-ADComputer`](commands/get-adcomputer.md), [`New-ADComputer`](commands/new-adcomputer.md), [`Remove-ADComputer`](commands/remove-adcomputer.md), [`Set-ADComputer`](commands/set-adcomputer.md) |
| `ADComputerServiceAccount` | ActiveDirectory | [`Get-ADComputerServiceAccount`](commands/get-adcomputerserviceaccount.md) |
| `ADDefaultDomainPasswordPolicy` | ActiveDirectory | [`Get-ADDefaultDomainPasswordPolicy`](commands/get-addefaultdomainpasswordpolicy.md), [`Set-ADDefaultDomainPasswordPolicy`](commands/set-addefaultdomainpasswordpolicy.md) |
| `ADDirectoryServer` | ActiveDirectory | [`Move-ADDirectoryServer`](commands/move-addirectoryserver.md) |
| `ADDomain` | ActiveDirectory | [`Get-ADDomain`](commands/get-addomain.md) |
| `ADDomainController` | ActiveDirectory | [`Get-ADDomainController`](commands/get-addomaincontroller.md) |
| `ADDomainControllerPasswordReplicationPolicy` | ActiveDirectory | [`Get-ADDomainControllerPasswordReplicationPolicy`](commands/get-addomaincontrollerpasswordreplicationpolicy.md) |
| `ADFineGrainedPasswordPolicy` | ActiveDirectory | [`Get-ADFineGrainedPasswordPolicy`](commands/get-adfinegrainedpasswordpolicy.md), [`New-ADFineGrainedPasswordPolicy`](commands/new-adfinegrainedpasswordpolicy.md), [`Remove-ADFineGrainedPasswordPolicy`](commands/remove-adfinegrainedpasswordpolicy.md), [`Set-ADFineGrainedPasswordPolicy`](commands/set-adfinegrainedpasswordpolicy.md) |
| `ADFineGrainedPasswordPolicySubject` | ActiveDirectory | [`Add-ADFineGrainedPasswordPolicySubject`](commands/add-adfinegrainedpasswordpolicysubject.md), [`Get-ADFineGrainedPasswordPolicySubject`](commands/get-adfinegrainedpasswordpolicysubject.md), [`Remove-ADFineGrainedPasswordPolicySubject`](commands/remove-adfinegrainedpasswordpolicysubject.md) |
| `ADForest` | ActiveDirectory | [`Get-ADForest`](commands/get-adforest.md) |
| `ADGroup` | ActiveDirectory | [`Get-ADGroup`](commands/get-adgroup.md), [`New-ADGroup`](commands/new-adgroup.md), [`Remove-ADGroup`](commands/remove-adgroup.md), [`Set-ADGroup`](commands/set-adgroup.md) |
| `ADGroupMember` | ActiveDirectory | [`Add-ADGroupMember`](commands/add-adgroupmember.md), [`Get-ADGroupMember`](commands/get-adgroupmember.md), [`Remove-ADGroupMember`](commands/remove-adgroupmember.md) |
| `ADObject` | ActiveDirectory | [`Get-ADObject`](commands/get-adobject.md), [`Move-ADObject`](commands/move-adobject.md), [`New-ADObject`](commands/new-adobject.md), [`Remove-ADObject`](commands/remove-adobject.md), [`Rename-ADObject`](commands/rename-adobject.md), [`Set-ADObject`](commands/set-adobject.md), [`Sync-ADObject`](commands/sync-adobject.md) |
| `ADOptionalFeature` | ActiveDirectory | [`Get-ADOptionalFeature`](commands/get-adoptionalfeature.md) |
| `ADOrganizationalUnit` | ActiveDirectory | [`Get-ADOrganizationalUnit`](commands/get-adorganizationalunit.md), [`New-ADOrganizationalUnit`](commands/new-adorganizationalunit.md), [`Remove-ADOrganizationalUnit`](commands/remove-adorganizationalunit.md), [`Set-ADOrganizationalUnit`](commands/set-adorganizationalunit.md) |
| `ADPrincipalGroupMembership` | ActiveDirectory | [`Add-ADPrincipalGroupMembership`](commands/add-adprincipalgroupmembership.md), [`Get-ADPrincipalGroupMembership`](commands/get-adprincipalgroupmembership.md), [`Remove-ADPrincipalGroupMembership`](commands/remove-adprincipalgroupmembership.md) |
| `ADReplicationConnection` | ActiveDirectory | [`Get-ADReplicationConnection`](commands/get-adreplicationconnection.md), [`Set-ADReplicationConnection`](commands/set-adreplicationconnection.md) |
| `ADReplicationPartnerMetadata` | ActiveDirectory | [`Get-ADReplicationPartnerMetadata`](commands/get-adreplicationpartnermetadata.md) |
| `ADReplicationSite` | ActiveDirectory | [`Get-ADReplicationSite`](commands/get-adreplicationsite.md), [`New-ADReplicationSite`](commands/new-adreplicationsite.md), [`Remove-ADReplicationSite`](commands/remove-adreplicationsite.md), [`Set-ADReplicationSite`](commands/set-adreplicationsite.md) |
| `ADReplicationSiteLink` | ActiveDirectory | [`Get-ADReplicationSiteLink`](commands/get-adreplicationsitelink.md), [`New-ADReplicationSiteLink`](commands/new-adreplicationsitelink.md), [`Remove-ADReplicationSiteLink`](commands/remove-adreplicationsitelink.md), [`Set-ADReplicationSiteLink`](commands/set-adreplicationsitelink.md) |
| `ADReplicationSiteLinkBridge` | ActiveDirectory | [`Get-ADReplicationSiteLinkBridge`](commands/get-adreplicationsitelinkbridge.md), [`New-ADReplicationSiteLinkBridge`](commands/new-adreplicationsitelinkbridge.md), [`Remove-ADReplicationSiteLinkBridge`](commands/remove-adreplicationsitelinkbridge.md), [`Set-ADReplicationSiteLinkBridge`](commands/set-adreplicationsitelinkbridge.md) |
| `ADReplicationSubnet` | ActiveDirectory | [`Get-ADReplicationSubnet`](commands/get-adreplicationsubnet.md), [`New-ADReplicationSubnet`](commands/new-adreplicationsubnet.md), [`Remove-ADReplicationSubnet`](commands/remove-adreplicationsubnet.md), [`Set-ADReplicationSubnet`](commands/set-adreplicationsubnet.md) |
| `ADReplicationUpToDatenessVectorTable` | ActiveDirectory | [`Get-ADReplicationUpToDatenessVectorTable`](commands/get-adreplicationuptodatenessvectortable.md) |
| `ADRootDSE` | ActiveDirectory | [`Get-ADRootDSE`](commands/get-adrootdse.md) |
| `ADServiceAccount` | ActiveDirectory | [`Get-ADServiceAccount`](commands/get-adserviceaccount.md) |
| `ADTrust` | ActiveDirectory | [`Get-ADTrust`](commands/get-adtrust.md) |
| `ADUser` | ActiveDirectory | [`Get-ADUser`](commands/get-aduser.md), [`New-ADUser`](commands/new-aduser.md), [`Remove-ADUser`](commands/remove-aduser.md), [`Set-ADUser`](commands/set-aduser.md) |
| `ADUserResultantPasswordPolicy` | ActiveDirectory | [`Get-ADUserResultantPasswordPolicy`](commands/get-aduserresultantpasswordpolicy.md) |

<!-- End of the names of Microsoft -->

## What they return

| Type | From | Main properties |
|---|---|---|
| `GPOToolsDirectory` | `Get-PSGPODirectory`, `Import-PSGPODirectory` | `DomainName`, `Domain`, `Gpos`, `Account`, `CanCreateGpo`, `Workflow` |
| `GPOToolsGpo` | `.Gpos`, `New-PSGPO` | `DisplayName`, `Id`, `Version`, `Flags`, `SecurityFiltering`, `DeniedTo`, `CanEdit`, `Owner`, `ApprovalState`, `RemovedAtApproval`, `WmiFilterId` |
| `PSGPOTools.GpoReport` | `Get-PSGPOReport` | `DisplayName`, `Id`, `Status`, `Links`, `Permissions`, `Extensions`, `Computer`, `User`, `NotInterpreted` |
| `PSGPOTools.Permission` | `Get-PSGPOPermission`, `Set-PSGPOPermission` | `GpoName`, `GpoId`, `Trustee`, `Sid`, `Permission`, `Inherited`, `Denied` |
| `PSGPOTools.Backup` | `Backup-PSGPO`, `Get-PSGPOBackup` | `Path`, `Id`, `DisplayName`, `BackedUp`, `BackedUpBy`, `Modified`, `Comment`, `Labels`, `Files` |
| `PSGPOTools.SettingChange` | `Compare-PSGPOBackup`, `Get-PSGPODrift` | `Change`, `Scope`, `Path`, `Name`, `Before`, `After` |
| `GPOToolsPolicyRuleSet` | `Get-PSGPOPolicyRuleSet` | `Name`, `Path`, `Rules`, `Extensions`, `GetPolicyNames()` |
| `PSGPOTools.PolicyRuleComparison` | `Compare-PSGPOPolicyRuleSet` | `Scope`, `Path`, `Name`, `Option`, a property per set, `Conflict`, `Difference`, `PolicyType`, `Group`, `Setting`, `Explain`, `Cells` |
| `PSGPOTools.Drift` | `Get-PSGPODrift` | `DisplayName`, `State`, `Approved`, `ApprovedBy`, `Changes` |
| `PSGPOTools.HealthFinding` | `Test-PSGPOHealth` | `Severity`, `Check`, `Target`, `Id`, `DomainController`, `Detail` |
| `PSGPOTools.PostureFinding` | `Test-PSGPOSecurityPosture` | `Severity`, `Check`, `Target`, `Principal`, `Detail` |
| `PSGPOTools.GpoInheritance` | `Get-PSGPOInheritance` | `Name`, `ContainerType`, `Path`, `GpoInheritanceBlocked`, `GpoLinks`, `InheritedGpoLinks` |
| `PSGPOTools.ReplicationStatus` | `Get-PSGPOReplicationStatus` | `DomainController`, `IsBaseline`, `DisplayName`, `Id`, `State`, `DirectoryVersion`, `SysvolVersion`, `BaselineVersion`, `Detail` |
| `PSGPOTools.Restore` | `Restore-PSGPO` | `DisplayName`, `Id`, `Version`, `BackupBefore`, `CreatedAgain`, `Linked`, `Problems` |
| `PSGPOTools.RemovedBackup` | `Remove-PSGPOBackup` | `DisplayName`, `Id`, `Backups`, `Templates`, `Path` |
| `PSGPOTools.Link` | `New-PSGPOLink`, `Set-PSGPOLink` | `DisplayName`, `Target`, `Order`, `Enabled`, `Enforced` |
| `PSGPOTools.AuditEntry` | `Get-PSGPOAuditLog` | `Time`, `Account`, `Computer`, `Server`, `Action`, `Target`, `GpoName`, `GpoId`, `Details` |
| `PSGPOTools.WmiFilter` | `Get-PSGPOWmiFilter`, `New-PSGPOWmiFilter`, `Set-PSGPOWmiFilter` | `Name`, `Id`, `Description`, `Queries`, `Gpos`, `DistinguishedName` |
| `PSGPOTools.Approval` | `Approve-PSGPO` | `DisplayName`, `Owner`, `CreatedBy`, `CreatorRights`, `AppliedBy`, `DeniedTo`, `GroupsCreated`, `RemovedPermissions`, `Backup` |
