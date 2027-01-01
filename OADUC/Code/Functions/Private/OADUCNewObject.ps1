<#
    The objects New of Active Directory Users and Computers makes: a user, a group, a computer, a
    contact (OADUCDirectory.NewObject), an organizational unit (NewOrganizationalUnit). The new
    object is described by an object of its class (OADUCUser, OADUCGroup...): its name, its account
    name and what dsa.msc asks for it; its DN is its name in the container.

    Over LDAP, one AddRequest; a user is added disabled, then gets its password (refused as a whole
    by the policy of the domain: the user is deleted again, nothing is left), then its
    userAccountControl (enabled when it has a password and is not asked disabled). Any other attribute
    given with the object is in the same request: refused with it, never written apart. An organizational
    unit is protected from accidental deletion as dsa.msc does by default. Each object made goes to
    the audit log.
#>

# The characters an account name (sAMAccountName) cannot hold.
$script:OADUCAccountNameInvalid = '["/\\\[\]:;|=,+*?<>]'

# What is wrong with an object to make; nothing when it can be made.
function Test-OADUCNewObject {
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)] [OADUCObject]$Object)

    if ([string]::IsNullOrWhiteSpace($Object.Name)) { 'The name is required.'; return }
    if ($Object.Name.Length -gt 64) { "The name '$($Object.Name)' has more than 64 characters." }
    if ($Object -isnot [OADUCUser] -and $Object -isnot [OADUCGroup] -and $Object -isnot [OADUCComputer] -and $Object -isnot [OADUCContact]) {
        "An object of class '$($Object.ObjectClass)' is not made here: a user, a group, a computer or a contact."
        return
    }
    if ($Object -is [OADUCContact]) { return }
    $account = "$($Object.SamAccountName)"
    # 20 characters for the logon name of a user, 15 and the $ for a computer; a group has the limit
    # of the attribute (L-S-T0_PawAccess_Logon has 22).
    $limit = if ($Object -is [OADUCComputer]) { 16 } elseif ($Object -is [OADUCGroup]) { 256 } else { 20 }
    if (-not $account) { 'The account name (pre-Windows 2000) is required.' }
    elseif ($account -match $script:OADUCAccountNameInvalid) { "The account name '$account' holds a character it cannot: `" / \ [ ] : ; | = , + * ? < >." }
    elseif ($account.Length -gt $limit) { "The account name '$account' has more than $limit characters." }
    elseif ($account.EndsWith('.')) { "The account name '$account' ends with a dot." }
    if ($Object -is [OADUCComputer] -and $account -and -not $account.EndsWith('$')) { "The account name of a computer ends with `$: $account`$." }
    if ($Object -is [OADUCUser] -and $Object.UserPrincipalName -and $Object.UserPrincipalName -notmatch '^[^@\s]+@[^@\s]+$') {
        "The user logon name '$($Object.UserPrincipalName)' is not name@suffix."
    }
}

# The attributes that HMAD makes from what it asks: never given as they are with a new object.
$script:OADUCComposedAttribute = @(
    'userAccountControl', 'groupType', 'pwdLastSet', 'lockoutTime', 'accountExpires', 'sIDHistory', 'primaryGroupID', 'adminCount', 'member',
    'msDS-AllowedToDelegateTo', 'msDS-AllowedToActOnBehalfOfOtherIdentity', 'msDS-KeyCredentialLink', 'altSecurityIdentities'
)

# Why an attribute cannot be given with a new object, or added to a form; nothing when it can: one
# that is not changed as it is (Test-OADUCAttributeChangeable), or that HMAD makes itself.
function Test-OADUCNewAttributeName {
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)] [string]$Name)

    $why = Test-OADUCAttributeChangeable -Name $Name
    if ($why) { return $why }
    if ($Name -in $script:OADUCComposedAttribute) { return "$Name is not given as it is: HMAD writes it from what its commands and its windows ask." }
}

# The other attributes given with a new object, checked with the schema: their values as texts, by
# their name in the schema. Those that are properties of the object are set on it. Empty values are
# left out.
function Resolve-OADUCNewAttribute {
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param(
        [Parameter(Mandatory)] [OADUCDirectory]$Directory,
        [AllowNull()] [OADUCObject]$Object,
        [AllowNull()] [System.Collections.IDictionary]$Attributes
    )

    $result = [System.Collections.Specialized.OrderedDictionary]::new([System.StringComparer]::OrdinalIgnoreCase)
    if (-not $Attributes -or -not $Attributes.Count) { return $result }
    $given = [ordered]@{}
    foreach ($name in $Attributes.Keys) {
        $values = [string[]]@($Attributes[$name] | ForEach-Object { "$_".Trim() } | Where-Object { $_ })
        if (-not $values.Count) { continue }
        $why = Test-OADUCNewAttributeName -Name $name
        if ($why) { throw $why }
        $given["$name"] = $values
    }
    if (-not $given.Count) { return $result }
    $schema = [hashtable]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($each in @(Get-HMADActiveDirectorySchema -Directory $Directory -Name ([string[]]@($given.Keys)))) { $schema[$each.Name] = $each }
    $properties = @{ description = 'Description'; displayName = 'DisplayName'; givenName = 'GivenName'; sn = 'Surname'; mail = 'Mail'; sAMAccountName = 'SamAccountName'; userPrincipalName = 'UserPrincipalName' }
    foreach ($name in $given.Keys) {
        $known = $schema[$name]
        if (-not $known) { throw "The schema of the forest of $($Directory.DomainName) has no attribute '$name'." }
        if ($known.SystemOnly) { throw "$($known.Name) is written by the domain controllers only." }
        if (Test-OADUCBinaryAttributeSyntax -Schema $known) { throw "$($known.Name) holds bytes: it is not given as a text." }
        $values = $given[$name]
        $why = Test-OADUCAttributeValue -Schema $known -Value $values
        if ($why) { throw $why }
        # A boolean is TRUE or FALSE for a domain controller, not true.
        if ($known.Syntax -eq '2.5.5.8') { $values = [string[]]@($values | ForEach-Object { $_.ToUpperInvariant() }) }
        $property = $properties[$known.Name]
        # Said, not cut to the first one.
        if ($property -and $values.Count -gt 1) { throw "$($known.Name) takes one value." }
        if ($Object -and $property -and $Object.PSObject.Properties[$property]) { $Object.$property = $values[0]; continue }
        $result[$known.Name] = $values
    }
    $result
}

# The attributes of an object made in memory that are not its properties, as a domain controller
# would keep them.
function Set-OADUCMemoryNewAttribute {
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Private: the commands that call it support -WhatIf.')]
    param([Parameter(Mandatory)] [object]$Item, [AllowNull()] [System.Collections.IDictionary]$Attributes)

    if (-not $Attributes -or -not $Attributes.Count) { return }
    if ($null -eq $Item.MemoryAttributes) { $Item.MemoryAttributes = @{} }
    foreach ($name in $Attributes.Keys) { $Item.MemoryAttributes[$name] = [string[]]@($Attributes[$name]) }
}

# The attributes an object is added with, by its class (its password and its userAccountControl
# apart for a user).
function Get-OADUCNewObjectAttribute {
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param([Parameter(Mandatory)] [OADUCObject]$Object)

    $values = [ordered]@{}
    $set = { param([string]$Name, $Value) if ("$Value") { $values[$Name] = "$Value" } }
    if ($Object -is [OADUCUser]) {
        & $set 'sAMAccountName' $Object.SamAccountName
        & $set 'userPrincipalName' $Object.UserPrincipalName
        & $set 'givenName' $Object.GivenName
        & $set 'sn' $Object.Surname
        & $set 'displayName' $Object.DisplayName
        & $set 'mail' $Object.Mail
    } elseif ($Object -is [OADUCGroup]) {
        & $set 'sAMAccountName' $Object.SamAccountName
        $values.groupType = "$($Object.GroupType)"
        & $set 'mail' $Object.Mail
    } elseif ($Object -is [OADUCComputer]) {
        & $set 'sAMAccountName' $Object.SamAccountName
        # WORKSTATION_TRUST_ACCOUNT and PASSWD_NOTREQD, as dsa.msc makes a computer: the computer
        # sets its password when it joins.
        $values.userAccountControl = "$(0x1000 -bor 0x20)"
    } elseif ($Object -is [OADUCContact]) {
        & $set 'givenName' $Object.GivenName
        & $set 'sn' $Object.Surname
        & $set 'displayName' $Object.DisplayName
        & $set 'mail' $Object.Mail
    }
    & $set 'description' $Object.Description
    $values
}

# The userAccountControl of a new user: NORMAL_ACCOUNT, disabled when asked or without a password,
# DONT_EXPIRE_PASSWORD when asked.
function Get-OADUCNewUserAccountControl {
    [CmdletBinding()]
    [OutputType([int])]
    param([Parameter(Mandatory)] [OADUCUser]$User, [bool]$HasPassword)

    $control = 0x200
    if ($User.IsDisabled -or -not $HasPassword) { $control = $control -bor 0x2 }
    if ($User.PasswordNeverExpires) { $control = $control -bor 0x10000 }
    $control
}

# Adds an object to the domain controller; a user gets its password, then its userAccountControl,
# and is deleted again when its password is refused. The object as the domain controller has it.
function New-OADUCLdapObject {
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Private: the commands that call it support -WhatIf.')]
    [OutputType([OADUCObject])]
    param(
        [Parameter(Mandatory)] [OADUCLdapDirectory]$Directory,
        [Parameter(Mandatory)] [OADUCObject]$Object,
        [AllowNull()] [securestring]$Password,
        [bool]$MustChange,
        # Its other attributes, checked (Resolve-OADUCNewAttribute)
        [AllowNull()] [System.Collections.IDictionary]$Attributes
    )

    $dn = $Object.DistinguishedName
    $class = $Object.ObjectClass
    $values = Get-OADUCNewObjectAttribute -Object $Object
    $isUser = $Object -is [OADUCUser]
    $hasPassword = $isUser -and $Password -and $Password.Length
    $connection = New-OADUCDirectoryConnection -Directory $Directory
    try {
        $request = [System.DirectoryServices.Protocols.AddRequest]::new($dn, $class)
        foreach ($name in $values.Keys) { [void]$request.Attributes.Add([System.DirectoryServices.Protocols.DirectoryAttribute]::new($name, [string]$values[$name])) }
        if ($Attributes) { foreach ($name in $Attributes.Keys) { [void]$request.Attributes.Add([System.DirectoryServices.Protocols.DirectoryAttribute]::new($name, [string[]]@($Attributes[$name]))) } }
        # A user is added disabled: it has no password yet.
        if ($isUser) { [void]$request.Attributes.Add([System.DirectoryServices.Protocols.DirectoryAttribute]::new('userAccountControl', "$(0x200 -bor 0x2)")) }
        try {
            Send-HMADLdapChange -Connection $connection -Request $request
        } catch {
            Write-OADUCLogEntry -Level Error -Source 'LDAP' -Message "New $class $dn on $($Directory.Server) failed." -ErrorRecord $_
            $base = $_.Exception.GetBaseException()
            if ($base.PSObject.Properties['Response'] -and "$($base.Response.ResultCode)" -eq 'EntryAlreadyExists') {
                throw "An object named '$($Object.Name)' already exists in $([OADUCDirectory]::GetParentDistinguishedName($dn))."
            }
            if ($base.PSObject.Properties['Response'] -and "$($base.Response.ResultCode)" -eq 'NoSuchObject') {
                throw "The container $([OADUCDirectory]::GetParentDistinguishedName($dn)) is not in the directory."
            }
            throw (Get-OADUCLdapChangeErrorMessage -ErrorRecord $_ -Change "The new $class $($Object.Name)" -Directory $Directory)
        }
        if ($isUser) {
            try {
                $changes = [ordered]@{}
                if ($hasPassword) {
                    $changes.unicodePwd = [System.Text.Encoding]::Unicode.GetBytes('"' + [System.Net.NetworkCredential]::new('', $Password).Password + '"')
                    if ($MustChange) { $changes.pwdLastSet = '0' }
                }
                $changes.userAccountControl = "$(Get-OADUCNewUserAccountControl -User $Object -HasPassword $hasPassword)"
                Invoke-OADUCLdapModify -Connection $connection -DistinguishedName $dn -Replace $changes
            } catch {
                Write-OADUCLogEntry -Level Error -Source 'LDAP' -Message "The password or the account of the new user $dn on $($Directory.Server) failed: the user is deleted again." -ErrorRecord $_
                $message = Get-OADUCLdapChangeErrorMessage -ErrorRecord $_ -Change "The password of $($Object.Name)" -Directory $Directory
                try { Send-HMADLdapChange -Connection $connection -Request ([System.DirectoryServices.Protocols.DeleteRequest]::new($dn)) }
                catch { $message += " The user $dn is left disabled: it could not be deleted again ($($_.Exception.GetBaseException().Message))." }
                throw $message
            } finally {
                if ($changes -and $changes.Contains('unicodePwd')) { [Array]::Clear($changes.unicodePwd, 0, $changes.unicodePwd.Length) }
            }
        }
        $read = @(Invoke-OADUCLdapSearch -Connection $connection -SearchBase $dn -Scope Base -Attribute $script:OADUCObjectAttribute -BinaryAttribute 'objectGUID', 'objectSid')[0]
    } finally {
        $connection.Dispose()
    }
    $made = if ($read) { ConvertTo-OADUCDirectoryObject -Entry $read } else { $Object }
    $details = [ordered]@{}
    foreach ($name in $values.Keys) { $details[$name] = $values[$name] }
    if ($Attributes) { foreach ($name in $Attributes.Keys) { $details[$name] = @($Attributes[$name]) -join '; ' } }
    if ($isUser) { $details.Enabled = -not ($Object.IsDisabled -or -not $hasPassword); $details.MustChangePassword = [bool]($hasPassword -and $MustChange); $details.PasswordNeverExpires = $Object.PasswordNeverExpires }
    Write-OADUCAuditEntry -Directory $Directory -Action (Get-OADUCNewObjectAction -Object $Object) -Target $dn -ObjectClass $class -ObjectName $Object.Name -Details $details
    $made
}

# The action of the audit log of a new object: NewUser, NewGroup, NewComputer, NewContact.
function Get-OADUCNewObjectAction {
    [CmdletBinding()]
    [OutputType([string])]
    param([Parameter(Mandatory)] [OADUCObject]$Object)

    if ($Object -is [OADUCUser]) { return 'NewUser' }
    if ($Object -is [OADUCGroup]) { return 'NewGroup' }
    if ($Object -is [OADUCComputer]) { return 'NewComputer' }
    'NewContact'
}

# Adds an organizational unit to the domain controller, protected from accidental deletion when
# asked (its parent too, as dsa.msc does).
function New-OADUCLdapOrganizationalUnit {
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Private: the commands that call it support -WhatIf.')]
    param(
        [Parameter(Mandatory)] [OADUCLdapDirectory]$Directory,
        [Parameter(Mandatory)] [string]$DistinguishedName,
        [Parameter(Mandatory)] [string]$Name,
        [string]$Description,
        [bool]$Protected,
        # Its other attributes, checked (Resolve-OADUCNewAttribute)
        [AllowNull()] [System.Collections.IDictionary]$Attributes
    )

    $connection = New-OADUCDirectoryConnection -Directory $Directory
    try {
        $request = [System.DirectoryServices.Protocols.AddRequest]::new($DistinguishedName, 'organizationalUnit')
        if ($Description) { [void]$request.Attributes.Add([System.DirectoryServices.Protocols.DirectoryAttribute]::new('description', $Description)) }
        if ($Attributes) { foreach ($name in $Attributes.Keys) { [void]$request.Attributes.Add([System.DirectoryServices.Protocols.DirectoryAttribute]::new($name, [string[]]@($Attributes[$name]))) } }
        try {
            Send-HMADLdapChange -Connection $connection -Request $request
        } catch {
            Write-OADUCLogEntry -Level Error -Source 'LDAP' -Message "New organizationalUnit $DistinguishedName on $($Directory.Server) failed." -ErrorRecord $_
            $base = $_.Exception.GetBaseException()
            if ($base.PSObject.Properties['Response'] -and "$($base.Response.ResultCode)" -eq 'EntryAlreadyExists') {
                throw "An object named '$Name' already exists in $([OADUCDirectory]::GetParentDistinguishedName($DistinguishedName))."
            }
            if ($base.PSObject.Properties['Response'] -and "$($base.Response.ResultCode)" -eq 'NoSuchObject') {
                throw "The container $([OADUCDirectory]::GetParentDistinguishedName($DistinguishedName)) is not in the directory."
            }
            throw (Get-OADUCLdapChangeErrorMessage -ErrorRecord $_ -Change "The new organizational unit $Name" -Directory $Directory)
        }
        if ($Protected) {
            try {
                Set-OADUCDomainDeletionProtection -Connection $connection -DistinguishedName $DistinguishedName -Protected $true -Name $Name
            } catch {
                Write-Warning "The organizational unit $Name is made, but it is not protected from accidental deletion: $($_.Exception.GetBaseException().Message)"
                $Protected = $false
            }
        }
    } finally {
        $connection.Dispose()
    }
    $details = [ordered]@{ Description = $Description; ProtectedFromAccidentalDeletion = $Protected }
    if ($Attributes) { foreach ($name in $Attributes.Keys) { $details[$name] = @($Attributes[$name]) -join '; ' } }
    Write-OADUCAuditEntry -Directory $Directory -Action 'NewOrganizationalUnit' -Target $DistinguishedName -ObjectClass 'organizationalUnit' -ObjectName $Name -Details $details
}

# Adds an object to a directory in memory, as a domain controller would: no other object of its DN
# nor of its account name, a SID after the last one of the domain, a user's password checked by the
# policy of the domain, disabled without one.
function Add-OADUCMemoryObject {
    [CmdletBinding()]
    [OutputType([OADUCObject])]
    param(
        [Parameter(Mandatory)] [OADUCDirectory]$Directory,
        [Parameter(Mandatory)] [OADUCObject]$Object,
        [AllowNull()] [securestring]$Password,
        [bool]$MustChange,
        [AllowNull()] [System.Collections.IDictionary]$Attributes
    )

    $parent = [OADUCDirectory]::GetParentDistinguishedName($Object.DistinguishedName)
    if (-not $Directory.FindContainer($parent)) { throw "The container $parent is not in the directory." }
    $sids = [System.Collections.Generic.List[string]]::new()
    foreach ($list in @(if ($Directory.MemoryObjects) { $Directory.MemoryObjects.Values })) {
        foreach ($other in $list) {
            if ([string]::Equals($other.DistinguishedName, $Object.DistinguishedName, [System.StringComparison]::OrdinalIgnoreCase)) {
                throw "An object named '$($Object.Name)' already exists in $parent."
            }
            $account = $other.PSObject.Properties['SamAccountName']
            if ($account -and $account.Value -and $Object.PSObject.Properties['SamAccountName'] -and [string]::Equals($account.Value, $Object.SamAccountName, [System.StringComparison]::OrdinalIgnoreCase)) {
                throw "The account name '$($Object.SamAccountName)' is already the one of $($other.DistinguishedName)."
            }
            if ($other.ObjectSid) { $sids.Add($other.ObjectSid) }
        }
    }
    $Object.ObjectGuid = [guid]::NewGuid().ToString()
    $Object.WhenCreated = [datetime]::UtcNow
    $Object.WhenChanged = $Object.WhenCreated
    # A SID after the last one of the domain (a contact has none).
    $domainSids = @($sids | Where-Object { $_ -match '^S-1-5-21-\d+-\d+-\d+-\d+$' })
    if ($Object -isnot [OADUCContact] -and $domainSids.Count) {
        $last = $domainSids | Sort-Object { [long]($_ -split '-')[-1] } | Select-Object -Last 1
        $Object.ObjectSid = ($last -replace '-\d+$', '') + '-' + ([long]($last -split '-')[-1] + 1)
    }
    if ($Object -is [OADUCUser]) {
        $hasPassword = $Password -and $Password.Length
        if ($hasPassword) { Assert-OADUCMemoryPassword -Directory $Directory -Account $Object -Password $Password }
        $Object.UserAccountControl = Get-OADUCNewUserAccountControl -User $Object -HasPassword $hasPassword
        $Object.IsDisabled = ($Object.UserAccountControl -band 0x2) -ne 0
        $Object.PrimaryGroupId = 513
        $Object.PasswordLastSet = if ($hasPassword -and -not $MustChange) { [datetime]::UtcNow } else { $null }
    } elseif ($Object -is [OADUCComputer]) {
        $Object.UserAccountControl = 0x1000 -bor 0x20
        $Object.PrimaryGroupId = 515
    }
    Set-OADUCMemoryNewAttribute -Item $Object -Attributes $Attributes
    $null = $Directory.AddObject($Object)
    # The policies know the accounts of the directory: read again when asked.
    $Directory.PasswordPolicyStore = $null
    $Object
}
