# Forms of the domain

The forms of HMAD can be changed for a domain, without changing its code: one JSON file says which
fields a form has, what they are called, the tab each is on, which are required, read only or hidden, and
which are chosen in a list. A list, a value, and whether a field is shown or read only, can be calculated by a
PowerShell command that knows what the form holds.

```text
\\<domain controller>\SYSVOL\<domain>\HMAD\Forms.json
```

Every HMAD of the domain reads it. Without this file, or for a form and a field it does not name, nothing
changes.

![The form New Object - User, changed by Forms.json](../assets/screenshots/forms-new-user.png)

## Start

```powershell
# 1. A file to start from: the form with every field it has
Export-HMADForm -Name NewUser -Path ./Forms.json

# 2. Change it, and check it
Test-HMADForm -Path ./Forms.json

# 3. Try it: only this window uses it. Save the file and open the form again to see a change
Start-HMAD -View Users -FormPath ./Forms.json

# 4. Give it to the domain (an administrator of the domain)
Import-HMADForm -Path ./Forms.json
```

Without `-Name`, `Export-HMADForm` writes [every form of HMAD](#the-file-to-start-from). `Export-HMADForm -Directory`
saves the file the domain has, `Remove-HMADForm` removes it: the forms are those of HMAD again. A console that is open
uses a new file of the domain after **F5**.

These three commands work on the **PDC emulator** of the domain, the domain controller the consoles read by default:
the confirmation shows the path that is written. When it does not answer, nothing is written and the error says to
choose another one, `-Server dc2.contoso.com` (or an object of `Get-ADDomainController`). Without `-Directory`, the
domain is the one of `-Server`, else the one of the computer.

## An example

```json
{
  "$schema": "https://raw.githubusercontent.com/HardenSamba/Harden-Box-For-Samba-AD-Management-Tools/master/HMAD/Resources/Forms.schema.json",
  "version": 1,
  "forms": {
    "NewUser": {
      "fields": [
        { "field": "givenName", "required": true },
        { "field": "sn", "label": { "en": "Family name", "fr": "Nom de famille" }, "required": true },

        // A list of values, which has every command of the form run again
        { "attribute": "l", "label": "Site", "required": true, "list": [ "Paris", "Lyon" ], "recalculate": true },

        // A list that depends on the site
        { "attribute": "department", "label": { "en": "Department", "fr": "Service" },
          "list": { "command": "if ($Request.l -eq 'Paris') { 'Sales', 'Finance' } else { 'Workshop' }" } },

        // Calculated, and read only
        { "attribute": "mail", "label": "E-mail", "readOnly": true,
          "default": { "command": "if ($Request.givenName) { \"$($Request.givenName).$($Request.sn)@contoso.com\".ToLower() }" } },

        // Shown for one site only
        { "attribute": "employeeType", "label": "Contract", "list": [ "Internal", "External" ],
          "visible": { "command": "$Request.l -eq 'Paris'" } },

        { "field": "passwordNeverExpires", "visible": false }
      ]
    },
    "UserProperties": {
      "fields": [
        { "attribute": "employeeID", "label": "Employee number", "tab": "Organization", "readOnly": true }
      ]
    }
  }
}
```

An editor that knows JSON schemas (Visual Studio Code) completes the keys and underlines what is wrong,
with the address in `$schema`. Comments and a last comma are accepted. `Test-HMADForm` checks more: the names of the
forms and of the fields, their values, and the PowerShell. With `-Directory (Get-OADUCDirectory)`, it also checks that the
forest has the attributes, as `Import-HMADForm` does.

## The forms and their fields

`Get-HMADForm` lists the forms, `(Get-HMADForm -Name NewUser).Fields` the fields of one. A field is given by
its name, with `field`, or `attribute` when it is an attribute of the directory.

An **attribute the form does not have is added** to it, by its LDAP name, in the forms that make or change a
user, a group, a computer, a contact or an organizational unit (`NewUser`, `UserProperties`...). The schema of the
forest says what it is: a text, several values (one a line), an object of the directory, yes or no (`TRUE` or `FALSE`). It
is written with the object, in the same change, and is in the audit log. Added attributes come after the
fields of the form, in the order of the file, on the tab **General** or on the one `tab` gives.

| Key of a field | Value | Does |
|---|---|---|
| `field` or `attribute` | a name | which field; one of the two |
| `label` | a text, or a text by language | its name in the form and in the messages |
| `required` | `true`, `false` | OK is refused while it is empty; a star is beside its name |
| `visible` | `true`, `false`, or a command | whether it is shown |
| `readOnly` | `true`, `false`, or a command | whether it is read only: its value is shown on a colour |
| `default` | a value, or a command | its value when the form opens |
| `list` | values, or a command | a drop-down list |
| `recalculate` | `true`, `false` | whether a change of this field runs the commands of the others again |
| `tab` | a name | [the tab](#tabs) the field is on, one of the form or a new one |

A default does not take the place of what you chose to open the form: the name and the addresses of the lease
of **Add to Reservation**, the Starter GPO of **New GPO from Starter GPO**, the type of **New Host**, the groups
a GPO to approve has already.

## Tabs

The windows show their fields on tabs, as the consoles of Microsoft do. `tab`, in a field, puts it on another tab: any
field of any form, one of HMAD or an attribute you add. `tabs`, in a form, gives the order of its tabs and their names.

```json
{
  "version": 1,
  "forms": {
    "NewUser": {
      // In this order; the window opens on the first one
      "tabs": [
        { "tab": "General" },
        { "tab": "Contact", "label": { "en": "Contact", "fr": "Coordonnées" } },
        { "tab": "Account", "label": { "en": "Password", "fr": "Mot de passe" } }
      ],
      "fields": [
        // A field of the window, on another of its tabs
        { "field": "accountDisabled", "tab": "General" },

        // Two attributes added on a new tab
        { "attribute": "mail", "label": "E-mail", "tab": "Contact" },
        { "attribute": "telephoneNumber", "label": { "en": "Telephone", "fr": "Téléphone" }, "tab": "Contact", "required": true }
      ]
    },
    "UserProperties": {
      "tabs": [ { "tab": "General" }, { "tab": "Contact", "label": { "en": "Contact", "fr": "Coordonnées" } }, { "tab": "Account" } ],
      "fields": [
        // The same two, which the properties have on General
        { "attribute": "mail", "tab": "Contact" },
        { "attribute": "telephoneNumber", "tab": "Contact" }
      ]
    }
  }
}
```

- **The name of a tab is the English one**, in capitals or not, whatever the language of the interface:
  `(Get-HMADForm -Name NewUser).Tabs` gives those of a form, and the `Tab` of each of its `Fields` the one it is on. A name the
  form does not have makes a tab.
- A field goes with its label and what it is used with (the second box of a password and its buttons), after the fields the tab
  has, in the order of the file.
- What HMAD hides or disables stays so on another tab: the priority of a mail server is shown for an MX record only.
- A tab that has nothing left to show is hidden. A window that asks one question has no tab; it gets some once a field goes to
  one, and the rest is on **General**.
- `tabs` alone is enough, without `fields`. The tabs it does not name come after the others, in the order of HMAD. A tab that
  neither the form nor one of its fields has is an error.
- Some tabs hold something else than fields: the permissions (`Security`), the groups of an account (`Member Of`), its
  attributes (`Attributes`)... No field goes there. `tabs` can order and name them.
- OK shows the tab of the field it refuses.

`page`, the name of this key in 1.0.0-preview4, is read as `tab`. A page named `Attribute Editor` is now the one of HMAD,
where no field goes: give it another name.

**Update every console first.** A console in 1.0.0-preview4 does not use a form that has `tab` or `tabs`, as almost all those
of `Export-HMADForm` have: it shows the one of HMAD and says why.

## Commands

`list`, `default`, `visible` and `readOnly` take a command:

```json
{ "attribute": "department", "list": { "command": [
    "Import-Csv '\\\\srv1\\hr$\\departments.csv' |",
    "    Where-Object Site -EQ $Request.l |",
    "    ForEach-Object { [pscustomobject]@{ Value = $_.Code; Label = $_.Name } }"
  ], "timeout": 10 } }
```

- `command` is PowerShell: a text, or an array of texts, its lines.
- `timeout` is in seconds, from 1 to 300; 30 by default. A command that takes longer is stopped.
- `dependsOn` names other fields that run it again, those HMAD cannot see in the command (below).

What the command returns:

| For | Returns |
|---|---|
| `list` | the values: texts, or objects with `Value` (what is written) and `Label` (what is shown); 5000 at most |
| `default` | the value; several for an attribute of several values |
| `visible`, `readOnly` | true or false, as an `if` reads it: nothing, `$false`, `0`, an empty text and the text `false` are false |

### `$Request`: what the form holds

| | |
|---|---|
| `$Request.<name>` | the value of a field now: `$Request.givenName`, `$Request.l` |
| `$Request.Values` | the same values alone: `$Request.Values.givenName` |
| `$Request.Form`, `$Request.Action` | the name of the form (`NewUser`); `New`, `Edit` or `Action` |
| `$Request.Field` | the field the command is for |
| `$Request.Domain`, `$Request.Server` | the domain, and the domain controller HMAD reads |
| `$Request.Container` | where the new object goes |
| `$Request.DistinguishedName` | the object changed |
| `$Request.Language` | the language of the interface (`fr-FR`) |

Every field of the form is there, those that `Forms.json` does not name and those that are hidden too, except the few
of the kind `Other` in `Get-HMADForm` (a schedule, the members of a group of the preferences); a check box is `$true` or
`$false`. **A password is never given.** A command that begins with `param($Request)` gets
it as its argument. `$Request` is a copy: changing it changes nothing in the form.

The names of this table come first: a field called `action`, as in the preferences of a GPO, is read with
`$Request.Values.action`. `$Request.Action` stays the one of the form, and `Test-HMADForm` refuses `$Request.action` there.

The commands run in the PowerShell of HMAD, beside the window, one after the other, with the commands of HMAD and
of the modules of the computer: `Get-ADUser`, `Get-OADUCObject`... Give them `-Server $Request.Server`.
They run with the account of the PowerShell session, not with the one of `Start-HMAD -Credential`.

**Write commands that only read.** HMAD runs what they have without asking, each time a form opens and after each
change: a command that deletes a file deletes it then. A file they read must have a path every console can open:
PowerShell on Linux does not open `\\server\share`.

### When they run again

By default, when a field changes, HMAD runs again the commands that read it: it finds `$Request.l` in their
text. A command that uses `$Request` whole (`Get-MyList $Request`, `$Request.PSObject`, `param($Form)`) runs again at each change, unless its
`dependsOn` names the fields. Typing waits for a pause of half a second.

`recalculate` decides for a field:

- `true`: a change of this field runs **every** command of the other fields of the form;
- `false`: it runs none.

```json
{ "attribute": "l", "label": "Site", "list": [ "Paris", "Lyon" ], "recalculate": true }
```

A change made by a command counts as a change of the field. Two commands that read each other's field and never
agree are stopped after a few turns, and the technical log says it.

### When one fails

Any error stops a command: those of PowerShell, of the modules, and a program the command runs that ends with another code than 0
(add `-ErrorAction SilentlyContinue`, or a `try`, where an error is an answer). It is under the field, with
**Try again**, and the rest of the form can be used. What is not known is
not open: a field is shown and read only when its `visible` fails, read only when its `readOnly` fails.
OK is refused while a command runs, when the list of a required field cannot be read, and when the value of a
field that is hidden or read only cannot be calculated.

When the commands of a form are not run ([another domain](#security), `-FormCommand Never`), the fields they would hide
are shown, and in a new object those they would lock or fill can be typed. In the properties of an object, a field whose
`readOnly` is a command stays read only.

## Read only

```json
{ "attribute": "company", "default": "Contoso", "readOnly": true },
{ "attribute": "employeeID", "readOnly": { "command": "$Request.Container -like '*OU=Managed,*'" } }
```

The value of the field is on a yellow background (dark yellow in the dark theme). It can be copied, not
changed, and it is written with the object. A field that becomes read only gives up what was typed in it: it has again
its default, what its command calculates, what the window fills it with (such as the full name, or the logon name before
Windows 2000), or the value of the object. A field of a new object that has none of them keeps what was typed.

## Shown or hidden

```json
{ "field": "accountDisabled", "visible": false },
{ "attribute": "mobile", "visible": { "command": "$Request.employeeType -ne 'External'" } }
```

A field that is hidden goes with its label. It has again the value it started with (its default, the one of the
object, or what its command calculates): nobody writes a value that is not seen. A field hidden is not
required. A new object still gets the default of a hidden field. The list of a hidden field is not looked at: what its command
calculates is written, in the list or not.

## Lists

A list takes only its values. The value an existing object already has stays, shown with the others, until another
one is chosen. In a new object, a value that is no longer in the list is forgotten when the list is calculated
again. A number or a choice the window always fills (a password length, a cost) takes the first value of a list that does not
have its own. While the list of an existing object cannot be read, its value, or the one chosen before, stays and the error
is shown. An attribute of several values that has a list takes one value; an object that already has
several keeps its text box. The list of a number takes numbers only.

The drop-down lists of HMAD keep their own values: a `list` chooses among them, and can name them. Their names are the
same in every language: `(Get-HMADForm -Name PreferenceRegistry).Fields` shows them in `Values`. Those of the
domain go by their name: a site by `Paris`, a Starter GPO by `Starter GPO: Baseline`.

## Calculated values

```json
{ "attribute": "displayName", "default": { "command": "\"$($Request.sn) $($Request.givenName)\".Trim()" } },
{ "field": "userPrincipalName", "default": { "command": "if ($Request.sn) { \"$($Request.sn)@contoso.net\".ToLower() }" } }
```

The field follows the command until somebody types or chooses a value in it, and again once it is emptied. A read-only field
always follows it. A value that is not in the list of the field empties it and is said under it: the value calculated before is
never kept in its place.
The logon name of a user that has an `@` is its whole name: another suffix than the domain.

The forms that change an object have no default: the object has its values. Nor have the few fields a new object is
made without (the aging of a DNS zone, whether a connection is enabled).

## Required fields of an object that exists

In the properties of an object, a required field that was already empty does not stop the change of another one:
an old account without an employee number can still get a new telephone number. A field that has a value
cannot be emptied.

## Security

- **The commands of `Forms.json` run with the account of the administrator who opens the form**, as a logon script
  would. Whoever can write `SYSVOL\<domain>\HMAD` can run code in the session of Tier 0. SYSVOL lets the
  administrators of the domain write it, nobody else: keep it so. `Test-PSGPOSecurityPosture` checks the
  folder with the others of HMAD.
- HMAD runs only the commands of the domain of the computer, or of the account of the session. Connected to another domain, it uses its forms without
  their commands and says it; `Start-HMAD -FormCommand Always` runs them, for a domain you trust: the one
  HMAD is started on, not one chosen later with **Change...**. The name of the
  domain controller the file is read from must be in the domain too (`dc1.corp.contoso.com` for `corp.contoso.com`): a server
  says itself of which domain it is. On Linux, the account is the one of the Kerberos ticket.
  `-FormCommand Never` runs none.
- `Import-HMADForm` is in the audit log (`SaveForms`), and refuses a file that is not valid.
- **`Forms.json` helps to fill the forms, it is not a security control.** The commands (`New-ADUser`, `Set-ADUser`...),
  the Attribute Editor and the other tools of the domain do not read it. The windows the AD editor opens do: a new object,
  its new name, its properties. The rights of the directory decide what an account may write.

## The file to start from

```powershell
Export-HMADForm -Path ./Forms.json
```

It has every form of HMAD: its tabs in their order, each of its fields with its tab and its label in English and in French,
`visible`, `readOnly` and `required`. HMAD has the same file, `HMAD/Resources/Forms.default.json`.

**It changes nothing as it is.** What is written as HMAD has it (a label, a tab, an order) counts as not written. So
change what you want, and remove the rest: a next version of HMAD can name a field better, or move it, and your file would
then keep it as it was.

Two things are not in it:

- `required`, for a field the form cannot do without (the name of a group, the addresses of a DHCP scope): HMAD asks for it
  whatever the file says;
- `label`, for the few fields whose name follows what is chosen, such as the data of a DNS record, and for those the window
  shows without a label, such as the name of a new GPO: one you write is then shown.

## When the file is wrong

A form that is not valid is shown as HMAD makes it and says why, the others are used. A file that is not JSON
or not in UTF-8 is not used at all. It is read again a minute later, at the next form.

When SYSVOL cannot be read (no Kerberos ticket, SMB closed), the forms are those of HMAD, and the first one opened says
it. **F5** tries again, and HMAD does by itself after ten minutes.

Samba does not replicate SYSVOL by itself: each domain controller has the forms your replication of SYSVOL
gives it. `Import-HMADForm` says it when a console may read another domain controller than the one written, and
`Export-HMADForm -Server dc2.contoso.com` saves the forms this one has.

## What it does not change

- The confirmations, the searches, the filters, and the windows that select objects.
- The Attribute Editor, and the editors of permissions and of delegated rights.
- The settings of the ADMX files, the security settings, the restricted groups and the certificates of a GPO.
- The WMI filter creator, Policy Analyzer, the comments and the history of the GPOs, the configuration.
- The credentials asked for a DHCP server, the storage of a DNS zone, the fields of the add-ons.
