<#
    The forms of HMAD that Forms.json can change, and their fields (Get-HMADForm shows them).

    A form: Name (its name in Forms.json), Title, Mode (New: an object is made; Edit: one is
    changed; Both; Action: something is done, without values of its own), Class (any attribute of this class of objects can be added to the form),
    Part (the texts of its window: Directory or GroupPolicy), Tabs (in the order of its window: Name, the English
    one; Label, what the window writes; IsReserved: it holds none of the fields, and no field can go there; none for
    a window of one question), Fields (Index: the same by their name whatever its case). A field: Name (the attribute it writes, or a name for the others), IsAttribute, Label
    (the English text of the window, without its colon), Kind, Control (the name of its control in
    the window), and:
        With       the names of the controls hidden with it
        Beside     the names of those that go with it to another tab, and are not hidden with it
        LabelName  the name of its label, when the window changes its text, or when it is not the text before
                   the control; LabelVaries: the window writes another text by what is chosen
        NoLabel    the window has no label for it: one is added when the form gives it one
        Values     what a choice or radio buttons give, in the order of the window: the same names
                   whatever its language; Buttons: the name of each radio button. A list the window
                   makes (the Starter GPOs of the domain) has no Values: its names are in the Tag of
                   the control when it shows translated texts
        Needed     the form cannot do without a value: hidden only with a default
        Filled     the window fills it from the others (the full name, the logon name before
                   Windows 2000): hidden or read only, it still has a value
        Page       the tab it is on, by its English name (HMADFormTab.ps1): General unless the field
                   says another one; none in a window of one question, which has no tab

    Kind: Text, Number, Check, Choice (a drop-down list), Radio, Password (never given to a
    command), Reference (an object chosen, its DN), Date, Values (an attribute of several values, one
    a line), Other (its label, and whether it is shown, only).

    The properties of the objects of the directory and the items of the Group Policy Preferences
    are windows made from a model: their fields come from it. A test compares this file with the
    windows.
#>

$script:HMADFormCatalog = $null
# The pages of the properties of an object that are not made of fields: none goes there.
$script:HMADFormReservedTab = @('Attributes', 'Object', 'Members', 'Member Of', 'LAPS', 'Security', 'Delegation')

# A field of the catalog. An attribute: -Attribute.
function New-HMADFormField {
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Makes an object in memory.')]
    [OutputType([hashtable])]
    param(
        [Parameter(Mandatory, Position = 0)] [string]$Name,
        [Parameter(Mandatory, Position = 1)] [AllowEmptyString()] [string]$Label,
        [Parameter(Mandatory, Position = 2)] [ValidateSet('Text', 'Number', 'Check', 'Choice', 'Radio', 'Password', 'Reference', 'Date', 'Values', 'Other')] [string]$Kind,
        [Parameter(Position = 3)] [string]$Control,
        [Parameter(Position = 4)] [hashtable]$More = @{},
        [switch]$Attribute
    )

    $field = @{ Name = $Name; Label = $Label; Kind = $Kind; Control = $Control; IsAttribute = [bool]$Attribute; With = @(); Beside = @(); LabelName = ''; LabelVaries = $false; NoLabel = $false; Values = @(); Buttons = @(); Needed = $false; Filled = $false; EditOnly = $false; Page = '' }
    foreach ($key in $More.Keys) { $field[$key] = $More[$key] }
    $field
}

# The fields of the password settings: the same form in the two windows that edit them, where the
# names of the controls begin with $Prefix or not.
function Get-HMADFormPasswordSettingField {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param([string]$Prefix)

    $of = { param([string]$Control) if ($Prefix) { $Prefix + $Control.Substring(0, 1).ToUpperInvariant() + $Control.Substring(1) } else { $Control } }
    New-HMADFormField name 'Name' Text (& $of 'nameTextBox') @{ Page = 'Password Settings'; Needed = $true }
    New-HMADFormField precedence 'Precedence' Number (& $of 'precedenceUpDown') @{ Page = 'Password Settings'; Needed = $true }
    New-HMADFormField enforceLength 'Enforce minimum password length' Check (& $of 'enforceLengthCheckBox') @{ Page = 'Password Settings' }
    New-HMADFormField minimumLength 'Minimum password length (characters)' Number (& $of 'minLengthUpDown') @{ Page = 'Password Settings' }
    New-HMADFormField enforceHistory 'Enforce password history' Check (& $of 'enforceHistoryCheckBox') @{ Page = 'Password Settings' }
    New-HMADFormField historyCount 'Number of passwords remembered' Number (& $of 'historyUpDown') @{ Page = 'Password Settings' }
    New-HMADFormField complexity 'Password must meet complexity requirements' Check (& $of 'complexityCheckBox') @{ Page = 'Password Settings' }
    New-HMADFormField reversibleEncryption 'Store password using reversible encryption' Check (& $of 'reversibleCheckBox') @{ Page = 'Password Settings' }
    New-HMADFormField protected 'Protect from accidental deletion' Check (& $of 'protectCheckBox') @{ Page = 'Password Settings' }
    New-HMADFormField description 'Description' Text (& $of 'descriptionTextBox') @{ Page = 'Password Settings' }
    New-HMADFormField enforceMinimumAge 'Enforce minimum password age' Check (& $of 'enforceMinAgeCheckBox') @{ Page = 'Password age' }
    New-HMADFormField minimumAge 'User cannot change the password within (days)' Number (& $of 'minAgeUpDown') @{ Page = 'Password age' }
    New-HMADFormField enforceMaximumAge 'Enforce maximum password age' Check (& $of 'enforceMaxAgeCheckBox') @{ Page = 'Password age' }
    New-HMADFormField maximumAge 'User must change the password after (days)' Number (& $of 'maxAgeUpDown') @{ Page = 'Password age' }
    New-HMADFormField enforceLockout 'Enforce account lockout policy' Check (& $of 'enforceLockoutCheckBox') @{ Page = 'Account lockout' }
    New-HMADFormField lockoutThreshold 'Number of failed logon attempts allowed' Number (& $of 'thresholdUpDown') @{ Page = 'Account lockout' }
    New-HMADFormField lockoutObservation 'Reset failed logon attempts count after (mins)' Number (& $of 'observationUpDown') @{ Page = 'Account lockout' }
    New-HMADFormField lockoutDuration 'For a duration of (mins)' Number (& $of 'durationUpDown') @{ Page = 'Account lockout'; LabelName = (& $of 'lockForDurationRadio'); With = @((& $of 'lockForDurationRadio'), (& $of 'lockUntilUnlockRadio'), (& $of 'lockoutTextBlock')) }
}

# The conditions of a policy of the DHCP, as its window names them.
$script:HMADFormPolicyLabel = @{
    VendorClass = 'Vendor Class'; UserClass = 'User Class'; MacAddress = 'MAC Address'; ClientId = 'Client Identifier'; Fqdn = 'Fully Qualified Domain Name'
    RelayAgent = 'Relay Agent Information'; CircuitId = 'Agent Circuit ID'; RemoteId = 'Agent Remote ID'; SubscriberId = 'Subscriber ID'
}

# The names of the options of an account on its Account page, by their text in the window.
$script:HMADFormFlagName = @{
    'Unlock account. This account is currently locked out' = 'unlockAccount'
    'User must change password at next logon' = 'mustChangePassword'
    'Password never expires' = 'passwordNeverExpires'
    'Store password using reversible encryption' = 'reversibleEncryption'
    'Account is disabled' = 'accountDisabled'
    'Smart card is required for interactive logon' = 'smartCardRequired'
    'Account is sensitive and cannot be delegated' = 'notDelegated'
    'Do not require Kerberos preauthentication' = 'noPreauthentication'
}

# The fields of the properties of an object of $Class, from the pages of the window
# (New-OADUCPropertyPage): those that say their attribute, and the options of the account.
function Get-HMADFormPropertyField {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param([Parameter(Mandatory)] [string]$Class)

    $attributes = [System.Collections.Generic.Dictionary[string, object[]]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $attributes['objectClass'] = [object[]]@($(if ($Class -eq 'computer') { 'user', 'computer' } else { $Class }))
    foreach ($page in @(New-OADUCPropertyPage -Attributes $attributes -DomainName 'contoso.com')) {
        if ($page.Name -eq 'Attributes') { continue }
        foreach ($field in $page.Fields) { ConvertTo-HMADFormPropertyField -Field $field -Page $page.Name }
    }
}

# The tabs of the properties of an object of $Class, with those it has with the advanced features, or with a LAPS
# password.
function Get-HMADFormPropertyTab {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param([Parameter(Mandatory)] [string]$Class)

    $attributes = [System.Collections.Generic.Dictionary[string, object[]]]::new([System.StringComparer]::OrdinalIgnoreCase)
    $attributes['objectClass'] = [object[]]@($(if ($Class -eq 'computer') { 'user', 'computer' } else { $Class }))
    if ($Class -eq 'computer') { $attributes['msLAPS-PasswordExpirationTime'] = [object[]]@('0') }
    foreach ($page in @(New-OADUCPropertyPage -Attributes $attributes -DomainName 'contoso.com' -Advanced)) {
        New-HMADFormTabEntry -Name $page.Name -Reserved:($page.IsList -or $page.Name -in $script:HMADFormReservedTab)
    }
}

# A tab of the catalog.
function New-HMADFormTabEntry {
    [CmdletBinding()]
    [Diagnostics.CodeAnalysis.SuppressMessageAttribute('PSUseShouldProcessForStateChangingFunctions', '', Justification = 'Makes an object in memory.')]
    [OutputType([hashtable])]
    param([Parameter(Mandatory)] [string]$Name, [switch]$Reserved)

    # As Active Directory Users and Computers names it.
    @{ Name = $Name; Label = $(if ($Name -eq 'Attributes') { 'Attribute Editor' } else { $Name }); IsReserved = [bool]$Reserved }
}

# A field of a page of the properties as a field of the catalog; nothing when it only shows
# something (the times of the object, its SID...).
function ConvertTo-HMADFormPropertyField {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param([Parameter(Mandatory)] [OADUCPropertyField]$Field, [Parameter(Mandatory)] [string]$Page)

    if (-not $Field.Attribute) { return }
    if ($Field.IsFlag) {
        if (-not $script:HMADFormFlagName.ContainsKey($Field.Label)) { return }
        return New-HMADFormField $script:HMADFormFlagName[$Field.Label] $Field.Label Check '' @{ Page = $Page }
    }
    $kind = switch ($Field.Kind) { 'Expires' { 'Date' } 'Reference' { 'Reference' } 'Values' { 'Values' } default { 'Text' } }
    New-HMADFormField $Field.Attribute $Field.Label $kind '' @{ Page = $Page } -Attribute
}

# The forms of the items of the Group Policy Preferences, from their catalog (Resources/
# Preferences.json): Preference and the name of the element of the item (PreferenceRegistry).
function Get-HMADFormPreferenceCatalog {
    [CmdletBinding()]
    [OutputType([hashtable])]
    param()

    $seen = [System.Collections.Generic.HashSet[string]]::new([System.StringComparer]::OrdinalIgnoreCase)
    foreach ($extension in @(Get-PSGPOPreferenceCatalog)) {
        foreach ($type in @($extension.Items)) {
            if (-not $type.Properties -or $type.IsCollection -or -not $seen.Add("$($type.Element)")) { continue }
            $fields = @(foreach ($property in @($type.Properties)) {
                    $label = "$($property.Label)"
                    $page = if ($property.Tab) { $property.Tab } else { 'General' }
                    switch ($property.Type) {
                        'Action' { New-HMADFormField $property.Name $label Choice $property.Name @{ Page = $page; Values = @('Create', 'Replace', 'Update', 'Delete') } }
                        'Bool' { New-HMADFormField $property.Name $label Check $property.Name @{ Page = $page } }
                        # The names of the file, whatever the language; (none) is the empty one.
                        'Choice' { New-HMADFormField $property.Name $label Choice $property.Name @{ Page = $page; Values = [string[]]@($property.Choices | ForEach-Object { if ($_) { $_ } else { '(none)' } }) } }
                        'Password' { }
                        'Xml' { New-HMADFormField $property.Name $label Other $property.Name @{ Page = $page } }
                        'Members' { New-HMADFormField $property.Name $label Other $property.Name @{ Page = $page; With = @("$($property.Name)Picker", "$($property.Name)Add") } }
                        default { New-HMADFormField $property.Name $label Text $property.Name @{ Page = $page; Needed = [bool]$property.Required; Beside = @(if ($type.Element -eq 'Registry' -and $property.Name -eq 'key') { 'keyWarning' }) } }
                    }
                }
                New-HMADFormField bypassErrors 'Continue processing the other items of this type after an error' Check 'bypassErrors' @{ Page = 'Common' }
                New-HMADFormField userContext "Run in the logged-on user's security context" Check 'userContext' @{ Page = 'Common' }
                New-HMADFormField removePolicy 'Remove this item when it is no longer applied' Check 'removePolicy' @{ Page = 'Common' }
                New-HMADFormField desc 'Description' Text 'desc' @{ Page = 'Common' })
            # General, those of the type, Common: as the dialogs of GPMC.
            $pages = @('General') + @($fields.Page | Where-Object { $_ -notin 'General', 'Common' } | Select-Object -Unique) + 'Common'
            @{ Name = "Preference$($type.Element)"; Title = "Preferences - $($type.Label)"; Mode = 'Both'; Class = ''; Part = 'GroupPolicy'; Tabs = [hashtable[]]@($pages | ForEach-Object { New-HMADFormTabEntry -Name $_ }); Fields = $fields }
        }
    }
}

# The forms, by their name whatever its case, made once.
function Get-HMADFormCatalog {
    [CmdletBinding()]
    [OutputType([System.Collections.Specialized.OrderedDictionary])]
    param()

    if ($script:HMADFormCatalog) { return $script:HMADFormCatalog }
    $catalog = [System.Collections.Specialized.OrderedDictionary]::new([System.StringComparer]::OrdinalIgnoreCase)
    # The windows of one question have no tab, as those of Microsoft; the others have one at least.
    $question = 'ResetPassword', 'RenameObject', 'DhcpExclusion', 'DhcpServer', 'ApproveGpo', 'RenameGpo', 'CopyGpo', 'ImportGpo', 'ImportWmiFilter', 'ExportWmiFilter'
    # The tabs that hold none of the fields, after those that do.
    $others = @{ DelegationRole = 'Tasks', 'Permissions'; PasswordSettings = @('Directly Applies To'); GpoPasswordSettings = @('Directly Applies To'); DnsRecord = @('Security'); DnsZone = 'Name Servers', 'Security' }
    foreach ($site in 'Site', 'Subnet', 'SiteLink', 'SiteLinkBridge', 'SiteTransport', 'SiteSettings', 'SiteServer', 'SiteServerSettings', 'SiteConnection') { $others[$site] = @('Security') }
    $part = 'Directory'
    $add = {
        param([string]$Name, [string]$Title, [string]$Mode, [string]$Class, [object[]]$Fields, [hashtable[]]$Tabs)
        if ($Name -notin $question) {
            foreach ($field in $Fields) { if (-not $field.Page) { $field.Page = 'General' } }
            if (-not $Tabs) {
                # General is the first one, whatever the field that comes first.
                $pages = @($Fields.Page | Select-Object -Unique)
                $Tabs = @(@($pages -eq 'General') + @($pages -ne 'General') | ForEach-Object { New-HMADFormTabEntry -Name $_ }) + @($others[$Name] | Where-Object { $_ } | ForEach-Object { New-HMADFormTabEntry -Name $_ -Reserved })
            }
        }
        $catalog[$Name] = @{ Name = $Name; Title = $Title; Mode = $Mode; Class = $Class; Part = $part; Tabs = [hashtable[]]@($Tabs | Where-Object { $_ }); Fields = [hashtable[]]@($Fields) }
    }

    # The users and computers.
    $password = @{ Page = 'Account'; With = @('newConfirmTextBox', 'newPasswordButtonPanel') }
    & $add 'NewUser' 'New Object - User' 'New' 'user' @(
        New-HMADFormField givenName 'First name' Text 'newFirstNameTextBox' -Attribute
        New-HMADFormField sn 'Last name' Text 'newLastNameTextBox' -Attribute
        New-HMADFormField cn 'Full name' Text 'newFullNameTextBox' @{ Filled = $true } -Attribute
        New-HMADFormField userPrincipalName 'User logon name' Text 'newLogonTextBox' @{ With = @('newSuffixTextBlock') } -Attribute
        New-HMADFormField sAMAccountName 'User logon name (pre-Windows 2000)' Text 'newSamTextBox' @{ Filled = $true; LabelName = 'newSamLabel'; With = @('newSamPrefixTextBlock') } -Attribute
        New-HMADFormField password 'Password' Password 'newPasswordTextBox' $password
        New-HMADFormField mustChangePassword 'User must change password at next logon' Check 'newMustChangeCheckBox' @{ Page = 'Account' }
        New-HMADFormField passwordNeverExpires 'Password never expires' Check 'newNeverExpiresCheckBox' @{ Page = 'Account' }
        New-HMADFormField accountDisabled 'Account is disabled' Check 'newDisabledCheckBox' @{ Page = 'Account' }
    )
    & $add 'NewGroup' 'New Object - Group' 'New' 'group' @(
        New-HMADFormField cn 'Group name' Text 'newGroupNameTextBox' @{ Needed = $true } -Attribute
        New-HMADFormField sAMAccountName 'Group name (pre-Windows 2000)' Text 'newGroupSamTextBox' @{ Filled = $true } -Attribute
        New-HMADFormField groupScope 'Group scope' Radio 'newScopeGlobalRadio' @{ Values = @('DomainLocal', 'Global', 'Universal'); Buttons = @('newScopeDomainLocalRadio', 'newScopeGlobalRadio', 'newScopeUniversalRadio') }
        New-HMADFormField groupType 'Group type' Radio 'newTypeSecurityRadio' @{ Values = @('Security', 'Distribution'); Buttons = @('newTypeSecurityRadio', 'newTypeDistributionRadio') }
    )
    & $add 'NewComputer' 'New Object - Computer' 'New' 'computer' @(
        New-HMADFormField cn 'Computer name' Text 'newComputerNameTextBox' @{ Needed = $true } -Attribute
        New-HMADFormField sAMAccountName 'Computer name (pre-Windows 2000)' Text 'newComputerSamTextBox' @{ Filled = $true } -Attribute
    )
    & $add 'NewContact' 'New Object - Contact' 'New' 'contact' @(
        New-HMADFormField givenName 'First name' Text 'newContactFirstTextBox' -Attribute
        New-HMADFormField sn 'Last name' Text 'newContactLastTextBox' -Attribute
        New-HMADFormField cn 'Full name' Text 'newContactFullTextBox' @{ Filled = $true } -Attribute
        New-HMADFormField displayName 'Display name' Text 'newContactDisplayTextBox' @{ Filled = $true } -Attribute
    )
    & $add 'NewOrganizationalUnit' 'New Object - Organizational unit' 'New' 'organizationalUnit' @(
        New-HMADFormField ou 'Name' Text 'newUnitNameTextBox' @{ Needed = $true } -Attribute
        New-HMADFormField protected 'Protect container from accidental deletion' Check 'newUnitProtectCheckBox'
    )
    foreach ($kind in @(@('User', 'user'), @('Group', 'group'), @('Computer', 'computer'), @('Contact', 'contact'), @('OrganizationalUnit', 'organizationalUnit'))) {
        & $add "$($kind[0])Properties" "Properties - $(if ($kind[0] -eq 'OrganizationalUnit') { 'Organizational unit' } else { $kind[0] })" 'Edit' $kind[1] @(Get-HMADFormPropertyField -Class $kind[1]) @(Get-HMADFormPropertyTab -Class $kind[1])
    }
    & $add 'ResetPassword' 'Reset Password' 'Action' '' @(
        New-HMADFormField password 'New password' Password 'resetPasswordTextBox' @{ With = @('resetConfirmTextBox', 'resetPasswordButtonPanel'); Needed = $true }
        New-HMADFormField mustChangePassword 'User must change password at next logon' Check 'resetMustChangeCheckBox'
        New-HMADFormField unlockAccount "Unlock the user's account" Check 'resetUnlockCheckBox' @{ With = @('resetLockoutTextBlock') }
    )
    & $add 'RenameObject' 'Rename' 'Edit' '' @(
        New-HMADFormField name 'New name' Text 'actionNameTextBox' @{ NoLabel = $true; Needed = $true }
    )
    & $add 'NewDirectoryEntry' 'AD editor - New Object' 'New' '' @(
        New-HMADFormField class 'Class' Choice 'newEntryClassComboBox' @{ Needed = $true }
        New-HMADFormField name 'Value' Text 'newEntryNameTextBox' @{ LabelName = 'newEntryNameLabel'; LabelVaries = $true; Needed = $true }
    )
    & $add 'DelegationRole' 'Delegation role' 'Both' '' @(
        New-HMADFormField name 'Name' Text 'roleNameTextBox' @{ Needed = $true }
        New-HMADFormField description 'Description' Text 'roleDescriptionTextBox'
    )
    & $add 'PasswordSettings' 'Password Settings' 'Both' '' @(Get-HMADFormPasswordSettingField -Prefix 'editor')

    # The DNS.
    & $add 'DnsRecord' 'DNS - Resource record' 'Both' '' @(
        New-HMADFormField type 'Select a resource record type' Choice 'recordTypeComboBox' @{ Values = @('A', 'AAAA', 'CNAME', 'MX', 'NS', 'PTR', 'SRV', 'TXT') }
        New-HMADFormField name 'Name (uses parent domain name if blank)' Text 'recordNameTextBox' @{ LabelName = 'recordNameLabel'; LabelVaries = $true }
        New-HMADFormField priority 'Priority' Number 'recordPriorityUpDown'
        New-HMADFormField weight 'Weight' Number 'recordWeightUpDown'
        New-HMADFormField port 'Port number' Number 'recordPortUpDown'
        New-HMADFormField data 'IP address' Text 'recordDataTextBox' @{ LabelName = 'recordDataLabel'; LabelVaries = $true; Needed = $true }
        New-HMADFormField preference 'Mail server priority' Number 'recordPreferenceUpDown'
        New-HMADFormField createPointer 'Create associated pointer (PTR) record' Check 'recordPtrCheckBox'
        New-HMADFormField deleteWhenStale 'Delete this record when it becomes stale' Check 'recordAgeCheckBox'
        New-HMADFormField timeToLive 'Time to live (TTL), in seconds' Number 'recordTtlUpDown'
    )
    # A new zone, or connection, is made without them: its properties have them.
    $later = @{ EditOnly = $true }
    & $add 'DnsZone' 'DNS - Zone' 'Both' '' @(
        New-HMADFormField direction '' Radio 'zoneForwardRadio' @{ NoLabel = $true; Values = @('Forward', 'Reverse'); Buttons = @('zoneForwardRadio', 'zoneReverseRadio') }
        New-HMADFormField name 'Zone name' Text 'zoneNameTextBox'
        New-HMADFormField network 'Network ID (10.0.2.0/24, or an IPv6 prefix fd00:10::/64)' Text 'zoneNetworkTextBox'
        New-HMADFormField replicationScope 'Active Directory Zone Replication Scope' Choice 'zonePartitionComboBox' @{ Values = @('Forest', 'Domain', 'Legacy') }
        New-HMADFormField dynamicUpdate 'Dynamic updates' Choice 'zoneUpdateComboBox' @{ Values = @('Secure', 'NonsecureAndSecure', 'None') }
        New-HMADFormField aging 'Scavenge stale resource records' Check 'zoneAgingCheckBox' $later
        New-HMADFormField noRefreshInterval 'No-refresh interval (hours)' Number 'zoneNoRefreshUpDown' $later
        New-HMADFormField refreshInterval 'Refresh interval (hours)' Number 'zoneRefreshIntervalUpDown' $later
        New-HMADFormField primaryServer 'Primary server' Text 'zonePrimaryTextBox' (@{ Page = 'Start of Authority (SOA)' } + $later)
        New-HMADFormField responsiblePerson 'Responsible person' Text 'zoneResponsibleTextBox' (@{ Page = 'Start of Authority (SOA)' } + $later)
        New-HMADFormField soaRefresh 'Refresh interval (seconds)' Number 'zoneSoaRefreshUpDown' (@{ Page = 'Start of Authority (SOA)' } + $later)
        New-HMADFormField soaRetry 'Retry interval (seconds)' Number 'zoneSoaRetryUpDown' (@{ Page = 'Start of Authority (SOA)' } + $later)
        New-HMADFormField soaExpire 'Expires after (seconds)' Number 'zoneSoaExpireUpDown' (@{ Page = 'Start of Authority (SOA)' } + $later)
        New-HMADFormField soaMinimum 'Minimum (default) TTL (seconds)' Number 'zoneSoaMinimumUpDown' (@{ Page = 'Start of Authority (SOA)' } + $later)
    )

    # The DHCP.
    & $add 'DhcpScope' 'DHCP - Scope' 'Both' '' @(
        New-HMADFormField name 'Name' Text 'scopeNameTextBox' @{ Needed = $true }
        New-HMADFormField description 'Description' Text 'scopeDescriptionTextBox'
        New-HMADFormField startAddress 'Start IP address' Text 'scopeStartTextBox' @{ Needed = $true }
        New-HMADFormField endAddress 'End IP address' Text 'scopeEndTextBox' @{ Needed = $true }
        New-HMADFormField prefixLength 'Length' Number 'scopeLengthUpDown'
        New-HMADFormField exclusions 'Excluded addresses (one range a line: 192.168.250.150 - 192.168.250.159)' Text 'scopeExclusionTextBox' @{ Page = 'Exclusions' }
        New-HMADFormField leaseDays 'Days' Number 'scopeDaysUpDown' @{ Page = 'Lease' }
        New-HMADFormField leaseHours 'Hours' Number 'scopeHoursUpDown' @{ Page = 'Lease' }
        New-HMADFormField leaseMinutes 'Minutes' Number 'scopeMinutesUpDown' @{ Page = 'Lease' }
        New-HMADFormField active 'Activate this scope' Check 'scopeActiveCheckBox'
    )
    & $add 'DhcpReservation' 'DHCP - Reservation' 'Both' '' @(
        New-HMADFormField name 'Reservation name' Text 'reservationNameTextBox'
        New-HMADFormField address 'IP address' Text 'reservationAddressTextBox' @{ Needed = $true }
        New-HMADFormField macAddress 'MAC address' Text 'reservationClientTextBox' @{ Needed = $true }
        New-HMADFormField description 'Description' Text 'reservationDescriptionTextBox'
        New-HMADFormField supportedType 'Supported types' Radio 'reservationBothRadio' @{ Values = @('Both', 'DHCP', 'BOOTP'); Buttons = @('reservationBothRadio', 'reservationDhcpRadio', 'reservationBootpRadio') }
    )
    & $add 'DhcpExclusion' 'DHCP - Add Exclusion' 'New' '' @(
        New-HMADFormField startAddress 'Start IP address' Text 'fieldFirstTextBox' @{ LabelName = 'fieldFirstTextBlock'; Needed = $true }
        New-HMADFormField endAddress 'End IP address' Text 'fieldSecondTextBox' @{ LabelName = 'fieldSecondTextBlock' }
    )
    & $add 'DhcpServer' 'DHCP - Authorize a DHCP Server' 'New' '' @(
        New-HMADFormField name 'DNS name of the server' Text 'fieldFirstTextBox' @{ LabelName = 'fieldFirstTextBlock'; Needed = $true }
        New-HMADFormField address 'IP address' Text 'fieldSecondTextBox' @{ LabelName = 'fieldSecondTextBlock' }
    )
    & $add 'DhcpOption' 'DHCP - Option' 'Both' '' @(
        New-HMADFormField vendorClass 'Vendor class' Choice 'optionVendorComboBox' @{ Page = 'Advanced' }
        New-HMADFormField userClass 'User class' Choice 'optionUserComboBox' @{ Page = 'Advanced' }
        New-HMADFormField option 'Option' Choice 'optionComboBox' @{ Needed = $true }
        New-HMADFormField value 'Values (one per line)' Text 'optionValueTextBox' @{ Needed = $true; Filled = $true }
    )
    & $add 'DhcpPolicy' 'DHCP - Policy' 'Both' '' @(
        New-HMADFormField name 'Policy name' Text 'policyNameTextBox' @{ Needed = $true }
        New-HMADFormField description 'Description' Text 'policyDescriptionTextBox'
        New-HMADFormField enabled 'Enable this policy' Check 'policyEnabledCheckBox'
        New-HMADFormField condition 'Conditions' Choice 'policyConditionComboBox' @{ Page = 'Conditions'; Values = @('And', 'Or') }
        foreach ($type in $script:OADUCDhcpPolicyConditionType.Keys) {
            New-HMADFormField ($type.Substring(0, 1).ToLowerInvariant() + $type.Substring(1)) $script:HMADFormPolicyLabel[$type] Text "policy$($type)TextBox" @{ Page = 'Conditions'; LabelName = "policy$($type)Label"; With = @("policy$($type)OperatorComboBox") }
        }
        New-HMADFormField ranges 'Address ranges of the policy (one range a line: 192.168.250.120 - 192.168.250.129)' Text 'policyRangeTextBox' @{ Page = 'IP Address Range' }
        New-HMADFormField setLease 'Set the lease duration for the clients of this policy' Check 'policyLeaseCheckBox' @{ Page = 'Lease' }
        New-HMADFormField leaseDays 'Days' Number 'policyDaysUpDown' @{ Page = 'Lease' }
        New-HMADFormField leaseHours 'Hours' Number 'policyHoursUpDown' @{ Page = 'Lease' }
        New-HMADFormField leaseMinutes 'Minutes' Number 'policyMinutesUpDown' @{ Page = 'Lease' }
    )
    & $add 'DhcpClass' 'DHCP - Class' 'Both' '' @(
        New-HMADFormField name 'Display name' Text 'classNameTextBox' @{ Needed = $true }
        New-HMADFormField type 'Type' Choice 'classTypeComboBox' @{ Values = @('User', 'Vendor') }
        New-HMADFormField description 'Description' Text 'classDescriptionTextBox'
        New-HMADFormField data 'ID (what its clients send)' Text 'classDataTextBox' @{ Needed = $true }
        New-HMADFormField format 'As' Choice 'classFormatComboBox' @{ Values = @('Text', 'Hexadecimal') }
    )
    & $add 'DhcpDefinition' 'DHCP - Option definition' 'Both' '' @(
        New-HMADFormField vendorClass 'Vendor class' Choice 'definitionVendorComboBox'
        New-HMADFormField code 'Code' Number 'definitionCodeUpDown'
        New-HMADFormField name 'Name' Text 'definitionNameTextBox' @{ Needed = $true }
        New-HMADFormField type 'Data type' Choice 'definitionTypeComboBox'
        New-HMADFormField multiple 'Array' Check 'definitionMultipleCheckBox'
        New-HMADFormField record 'Fields of the record (uint8, ipv4-address, string...)' Text 'definitionRecordTextBox'
        New-HMADFormField description 'Description' Text 'definitionDescriptionTextBox'
        New-HMADFormField default 'Default value (one a line)' Text 'definitionDefaultTextBox'
    )

    # The sites and services: their window is made from a model, the names of its fields in Control.
    $name = New-HMADFormField name 'Name' Text 'Name' @{ Needed = $true }
    $description = New-HMADFormField description 'Description' Text 'Description'
    $location = New-HMADFormField location 'Location' Text 'Location'
    $schedule = New-HMADFormField schedule 'Schedule' Other 'Schedule'
    & $add 'Site' 'Sites - Site' 'Both' '' @($name, (New-HMADFormField siteLinks 'Site links' Other 'SiteLink'), $description, $location)
    & $add 'Subnet' 'Sites - Subnet' 'Both' '' @((New-HMADFormField prefix 'Prefix' Text 'Name' @{ Needed = $true }), (New-HMADFormField site 'Site' Choice 'Site'), $description, $location)
    & $add 'SiteLink' 'Sites - Site link' 'Both' '' @($name, (New-HMADFormField sites 'Sites in this site link' Other 'Site'), (New-HMADFormField cost 'Cost' Number 'Cost'),
        (New-HMADFormField replicationInterval 'Replicate every (minutes)' Number 'ReplicationInterval'), (New-HMADFormField changeNotification 'Notify the changes at once' Check 'ChangeNotification'), $schedule, $description)
    & $add 'SiteLinkBridge' 'Sites - Site link bridge' 'Both' '' @($name, (New-HMADFormField siteLinks 'Site links in this site link bridge' Other 'SiteLink'), $description)
    & $add 'SiteTransport' 'Sites - Inter-site transport' 'Edit' '' @((New-HMADFormField bridgeAllSiteLinks 'Bridge all site links' Check 'BridgeAllSiteLinks'), (New-HMADFormField ignoreSchedules 'Ignore schedules' Check 'IgnoreSchedules'))
    & $add 'SiteSettings' 'Sites - NTDS Site Settings' 'Edit' '' @(New-HMADFormField universalGroupCaching 'Enable Universal Group Membership Caching' Check 'UniversalGroupCaching')
    & $add 'SiteServer' 'Sites - Server' 'Edit' '' @($description, (New-HMADFormField bridgeheadTransports 'Preferred bridgehead server for' Other 'BridgeheadTransport'))
    & $add 'SiteServerSettings' 'Sites - NTDS Settings' 'Edit' '' @(New-HMADFormField globalCatalog 'Global catalog' Check 'GlobalCatalog')
    & $add 'SiteConnection' 'Sites - Connection' 'Both' '' @((New-HMADFormField name 'Name' Text 'Name'), (New-HMADFormField fromServer 'Replicate from' Choice 'FromServer'), (New-HMADFormField enabled 'Enabled' Check 'Enabled' $later), $schedule, (New-HMADFormField description 'Description' Text 'Description' $later))

    # The Group Policy.
    $part = 'GroupPolicy'
    & $add 'NewGpo' 'Group Policy - New GPO' 'New' '' @(
        New-HMADFormField name 'Name' Text 'newGpoNameTextBox' @{ NoLabel = $true; Needed = $true }
        New-HMADFormField status 'GPO status' Choice 'newGpoStatusComboBox' @{ Values = @('Enabled', 'ComputerOnly', 'UserOnly') }
        New-HMADFormField template 'Start from' Choice 'newGpoTemplateComboBox'
        New-HMADFormField createGroups 'Create the security filtering groups' Check 'newGpoGroupsCheckBox' @{ Page = 'Security Filtering' }
        New-HMADFormField groupContainer 'Groups in' Choice 'newGpoGroupsContainerComboBox' @{ Page = 'Security Filtering' }
    )
    & $add 'ApproveGpo' 'Group Policy - Approve' 'Action' '' @(
        New-HMADFormField creatorRights 'The creators' Choice 'approveGpoRightsComboBox' @{ Values = @('ReadOnly', 'EditSettings') }
        New-HMADFormField createGroups 'Create the security filtering groups' Check 'approveGpoGroupsCheckBox' @{ Beside = @('approveGpoGroupsTextBlock') }
        New-HMADFormField applyTo 'Applies to' Text 'approveGpoApplyToTextBox'
        New-HMADFormField denyTo 'Denied to' Text 'approveGpoDenyToTextBox'
    )
    & $add 'RenameGpo' 'Group Policy - Rename' 'Edit' '' @(New-HMADFormField name 'New name' Text 'renameTextBox' @{ NoLabel = $true; Needed = $true })
    & $add 'CopyGpo' 'Group Policy - Copy a GPO' 'New' '' @(
        New-HMADFormField name 'Name of the new GPO' Text 'gpoCopyNameTextBox' @{ NoLabel = $true; Needed = $true }
        New-HMADFormField permissions 'Permissions' Choice 'gpoCopyPermissionComboBox' @{ Values = @('Default', 'Preserve'); Beside = @('gpoCopyPermissionTextBlock') }
    )
    & $add 'ImportGpo' 'Group Policy - Import Settings' 'Action' '' @(
        New-HMADFormField folder 'Folder of the backups (GPMC or HMAD)' Text 'importGpoPathTextBox' @{ Beside = @('importGpoReadButton') }
        New-HMADFormField migrationTable 'Migration table (.migtable), optional' Text 'importGpoTableTextBox'
        New-HMADFormField exclusiveTable 'Use the migration table exclusively: every account and path of the settings must be in it' Check 'importGpoExclusiveCheckBox'
    )
    & $add 'NewStarterGpo' 'Group Policy - New Starter GPO' 'New' '' @(
        New-HMADFormField name 'Name of the new Starter GPO' Text 'starterGpoNameTextBox' @{ NoLabel = $true; Needed = $true }
        New-HMADFormField description 'Description' Text 'starterGpoDescriptionTextBox' @{ NoLabel = $true }
        New-HMADFormField source 'Settings' Choice 'starterGpoSourceComboBox'
    )
    & $add 'NewWmiFilter' 'Group Policy - New WMI filter, Edit' 'Both' '' @(
        New-HMADFormField name 'Name' Text 'newWmiFilterNameTextBox' @{ Needed = $true }
        New-HMADFormField description 'Description' Text 'newWmiFilterDescriptionTextBox'
        New-HMADFormField namespace 'Namespace' Text 'newWmiFilterNamespaceTextBox' @{ Page = 'Queries' }
        New-HMADFormField queries 'WQL queries, one per line (namespace: query for another namespace)' Text 'newWmiFilterQueryTextBox' @{ Page = 'Queries'; Needed = $true }
    )
    & $add 'ImportWmiFilter' 'Group Policy - Import a WMI filter' 'New' '' @(
        New-HMADFormField path 'File (.mof) exported by GPMC or HMAD' Text 'importWmiFilterPathTextBox' @{ With = @('importWmiFilterBrowseButton'); Beside = @('importWmiFilterReadButton', 'importWmiFilterInfoTextBlock') }
        New-HMADFormField name 'Name' Text 'importWmiFilterNameTextBox' @{ Filled = $true }
    )
    & $add 'ExportWmiFilter' 'Group Policy - Export a WMI filter' 'Action' '' @(New-HMADFormField path 'File (.mof), in the format of GPMC' Text 'exportWmiFilterPathTextBox' @{ With = @('exportWmiFilterBrowseButton'); Filled = $true })
    & $add 'GpoScript' 'Group Policy - Script' 'Both' '' @(
        New-HMADFormField type '' Choice 'scriptsTypeComboBox' @{ NoLabel = $true; Values = @('Script', 'PowerShell') }
        New-HMADFormField name 'Script name' Text 'scriptsNameTextBox' @{ Needed = $true }
        New-HMADFormField parameters 'Script parameters' Text 'scriptsParametersTextBox'
        New-HMADFormField copyFrom 'Copy a file of this computer into the GPO, under the script name (optional)' Text 'scriptsCopyPathTextBox' @{ With = @('scriptsCopyBrowseButton') }
    )
    & $add 'GpoPasswordSettings' 'Group Policy - Password Settings' 'Both' '' @(Get-HMADFormPasswordSettingField)
    foreach ($form in @(Get-HMADFormPreferenceCatalog)) { $catalog[$form.Name] = $form }
    foreach ($form in $catalog.Values) {
        $form.Index = [hashtable]::new([System.StringComparer]::OrdinalIgnoreCase)
        foreach ($field in $form.Fields) { $form.Index[$field.Name] = $field }
    }

    $script:HMADFormCatalog = $catalog
    $catalog
}
