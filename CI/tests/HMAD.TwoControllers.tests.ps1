#Requires -Modules @{ ModuleName = 'Pester'; ModuleVersion = '5.5.0' }

# The domain controller HMAD works on, where there are two: chosen by the name of the domain or by its
# own name, and the one that gets the forms and the configuration. Against a throwaway domain only
# (CI/Start-SambaReplicationLab.sh makes one): OADUC_TEST_REPLICATION_SERVERS has the names of its two
# domain controllers, 'dc1.repl.test,dc2.repl.test', the PDC emulator first, and the account has a
# Kerberos ticket of its administrator. Samba does not replicate SYSVOL: a file written on a domain
# controller is on this one only.
BeforeDiscovery {
    $Run = @("$env:OADUC_TEST_REPLICATION_SERVERS" -split ',' | Where-Object { $_ }).Count -eq 2
}

Describe 'The domain controller asked for, of two' -Skip:(-not $Run) {
    BeforeAll {
        Get-Module HMAD | Remove-Module -Force
        Import-Module (Join-Path $PSScriptRoot '..' '..' 'HMAD' 'HMAD.psd1') -Force
        $Pdc, $Other = "$env:OADUC_TEST_REPLICATION_SERVERS" -split ',' | ForEach-Object Trim
        $Domain = ($Pdc -split '\.', 2)[1]
        $Directories = @{ $Pdc = Get-OADUCDirectory -Server $Pdc; $Other = Get-OADUCDirectory -Server $Other }
        # A file of SYSVOL as a domain controller has it: $null when it is not there.
        $Text = { param($Server, $Path)
            InModuleScope HMAD -Parameters @{ Directory = $Directories[$Server]; Path = "$Domain\$Path" } {
                $Bytes = Read-OADUCSysvolItem -Directory $Directory -Share 'SYSVOL' -Path $Path
                if ($null -ne $Bytes) { [System.Text.Encoding]::UTF8.GetString($Bytes) }
            } }
        $Write = { param($Server, $Path, $Text)
            InModuleScope HMAD -Parameters @{ Directory = $Directories[$Server]; Path = $Path; Text = $Text } {
                Write-OADUCSysvolItem -Directory $Directory -Share 'SYSVOL' -Base $Directory.DomainName -Path $Path -Bytes ([System.Text.Encoding]::UTF8.GetBytes($Text))
            } }
        $NewForm = { param($Label)
            $Path = Join-Path $TestDrive "$Label.json"
            Set-Content -LiteralPath $Path -Encoding utf8 -Value (@{ version = 1; forms = @{ NewUser = @{ fields = @(@{ attribute = 'description'; label = @{ en = $Label } }) } } } | ConvertTo-Json -Depth 8)
            $Path }
        $Quiet = @{ Confirm = $false; WarningAction = 'SilentlyContinue'; WarningVariable = 'Warned' }
    }
    AfterAll {
        foreach ($Server in $Pdc, $Other) { if ($Directories -and (& $Text $Server 'HMAD\Forms.json')) { Remove-HMADForm -Server $Server -Confirm:$false -WarningAction SilentlyContinue } }
    }

    It 'Takes the PDC emulator of the domain given by its name, and the domain controller given by its own' {
        (Get-OADUCDirectory -DomainName $Domain).Server | Should -Be $Pdc
        (Get-PSGPODirectory -DomainName $Domain).Server | Should -Be $Pdc
        (Get-OADUCDirectory -DomainName $Domain -Server $Other).Server | Should -Be $Other
        (Get-PSGPODirectory -DomainName $Domain -Server $Other).Server | Should -Be $Other
        $Directories[$Other].PdcEmulator | Should -Be $Pdc -Because 'each one names the PDC emulator of the domain'
    }

    It 'Lists the two domain controllers the bar of a console offers' {
        $Names = InModuleScope HMAD -Parameters @{ Directory = $Directories[$Other] } { @(Get-OADUCDomainController -Directory $Directory) | ForEach-Object { "$_".ToLowerInvariant() } }
        $Names | Sort-Object | Should -Be ($Pdc, $Other | Sort-Object)
    }

    It 'Writes the forms on the PDC emulator, also with a directory read from the other one' {
        $Form = & $NewForm 'Everywhere'
        Import-HMADForm -Path $Form -Directory $Directories[$Other] @Quiet
        "$Warned" | Should -BeLike "*on $Pdc only*" -Because 'the console is connected to the other one'
        & $Text $Pdc 'HMAD\Forms.json' | Should -Be ([System.IO.File]::ReadAllText($Form))
        & $Text $Other 'HMAD\Forms.json' | Should -BeNullOrEmpty
        Import-HMADForm -Path (& $NewForm 'Default') @Quiet
        & $Text $Pdc 'HMAD\Forms.json' | Should -BeLike '*Default*'
        & $Text $Other 'HMAD\Forms.json' | Should -BeNullOrEmpty
    }

    It 'Writes, saves and deletes the forms on the domain controller of -Server only' {
        $Form = & $NewForm 'Second'
        Import-HMADForm -Path $Form -Server $Other @Quiet
        "$Warned" | Should -BeLike "*on $Other only*"
        & $Text $Other 'HMAD\Forms.json' | Should -Be ([System.IO.File]::ReadAllText($Form))
        & $Text $Pdc 'HMAD\Forms.json' | Should -BeLike '*Default*'
        $Copy = Join-Path $TestDrive 'Copy.json'
        $null = Export-HMADForm -Path $Copy -Server $Other
        [System.IO.File]::ReadAllText($Copy) | Should -Be ([System.IO.File]::ReadAllText($Form))
        Remove-HMADForm -Server $Other @Quiet
        & $Text $Other 'HMAD\Forms.json' | Should -BeNullOrEmpty
        & $Text $Pdc 'HMAD\Forms.json' | Should -BeLike '*Default*'
    }

    It 'Moves the former files of the configuration on the domain controller of -Server only' {
        $Former = "@{`n    Log = @{ RetentionDays = 31 }`n}`n"
        foreach ($Server in $Pdc, $Other) { & $Write $Server 'OADUC\Configuration.psd1' $Former }
        @(Move-HMADConfiguration -Server $Other @Quiet | Where-Object Name -EQ 'Directory.psd1').State | Should -Be 'Moved'
        & $Text $Other 'HMAD\Directory.psd1' | Should -Be $Former
        & $Text $Other 'OADUC\Configuration.psd1' | Should -BeNullOrEmpty
        & $Text $Pdc 'HMAD\Directory.psd1' | Should -BeNullOrEmpty
        @(Move-HMADConfiguration @Quiet | Where-Object Name -EQ 'Directory.psd1') | ForEach-Object { $_.State, $_.Server } | Should -Be 'Moved', $Pdc
        & $Text $Pdc 'HMAD\Directory.psd1' | Should -Be $Former
    }

    It 'Refuses a domain controller that is not of the domain, and writes nothing' {
        { Import-HMADForm -Path (& $NewForm 'Nowhere') -Directory $Directories[$Pdc] -Server 'dc1.elsewhere.test' -Confirm:$false } | Should -Throw
        & $Text $Pdc 'HMAD\Forms.json' | Should -Not -BeLike '*Nowhere*'
    }
}
