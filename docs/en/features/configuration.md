# Configuration of the domain

The configuration of the Group Policy in HMAD is **the one of the domain**, the same for every console
of the domain:

```text
\\<domain controller>\SYSVOL\<domain>\HMAD\GroupPolicy.psd1
```

- Only the **administrators of the domain** can write it: SYSVOL lets Authenticated Users read
  it and the administrators write it, so a technician cannot give itself another configuration.
- There is **no configuration of the user**, and no local file says where it is: the console reads
  it from the domain controller it reads the domain from.
- **It is created at the first start of the console by an administrator of the domain**, empty:
  every setting has its default. It is created on the PDC emulator only: on another domain controller, the
  one of the domain may not be copied yet. It then holds only the settings it changes; the others keep the
  default of the module (`Resources/Configuration.psd1`, every setting commented).
- The console knows an administrator of the domain by its groups (tokenGroups): Domain Admins or
  Enterprise Admins, found by their SID whatever their name in the language of the domain
  controller, or Administrators.
- It is read as data (`Import-PowerShellDataFile`), never run. A file that cannot be read or holds
  a wrong value is reported, and the defaults apply.
- Until 1.0.0-preview4, it was `SYSVOL\<domain>\PSGPOTools\Configuration.psd1`, still read while the new
  file is not there: [`Move-HMADConfiguration`](../getting-started/installation.md#update-from-older) moves it.

The tools of the directory have a configuration of their own, `Directory.psd1` in the same folder, read and changed
in the tool **Configuration** of [Start-HMAD](start-hmad.md): see
[its settings](https://hardensamba.github.io/Harden-Box-For-Samba-AD-Management-Tools/directory/en/reference/configuration/).

```powershell
@{
    NewGpo = @{
        Status = 'ComputerOnly'
        SecurityFilteringGroups = @{ Create = $true; Container = 'OU=GPO,OU=Groups' }
    }
    Workflow = @{ Enabled = $true; Creators = 'GPO-Tier1-Admins, GPO-Tier2-Admins' }
}
```

Every setting is described in [the configuration reference](../reference/configuration.md).

## The Settings window

**Settings** in the toolbar lists every setting with its value, its default and where the value
comes from. Choose a setting, give its value, **Set the value**, or **Remove** it to use its
default; **Save** writes the file. A value is checked with the others before it is kept.

The search box above the list finds a setting as you type: `backup` keeps `Backup.Path` and the
settings whose description speaks of the backups, `tier 1 read` the settings that hold each word
in their name, their value or their description (in the language of the interface, and in
English). The first setting whose name holds the words is chosen, else the first of the list;
**Enter** goes to its value, **Escape** clears the search, **Ctrl+F** comes back to it.

**Settings** is for the administrators of the domain: it is greyed for any other account (its tool
tip says why), without a domain, and for a directory that cannot be written.

![The Settings window](../assets/screenshots/09-configuration-window.png)


## When it is read

With the domain (`Get-PSGPODirectory`), when the window or the Settings window opens, and by each
command given a directory. `Get-PSGPOConfiguration` shows where it comes from:

```powershell
Get-PSGPOConfiguration -Server dc.hardenbox.labo | Format-List DefaultPath, Domain, DomainPath, DomainFileExists, Problem
```
