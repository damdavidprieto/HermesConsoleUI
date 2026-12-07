# Repository hygiene: the runtime files start with a UTF-8 byte order mark, which Windows editors need to read as UTF-8; no
# tracked file names an application that uses the module (the names come from the FORBIDDEN_APP_NAMES variable);
# docs/API.md lists every exported command.

BeforeAll {
    $script:root = (Resolve-Path (Join-Path $PSScriptRoot '../..')).Path
    $script:runtime = @(Get-ChildItem -Path (Join-Path $script:root 'modules'), (Join-Path $script:root 'src') -Recurse -Filter *.ps1 -File) +
        @(Get-Item -LiteralPath (Join-Path $script:root 'HermesConsoleUI.psm1'), (Join-Path $script:root 'HermesConsoleUI.psd1'))
}

Describe 'Runtime files' -Tag 'CrossPlatform' {
    It 'start with a UTF-8 byte order mark' {
        $missing = foreach ($file in $script:runtime) {
            $bytes = [System.IO.File]::ReadAllBytes($file.FullName)
            if (-not ($bytes.Length -ge 3 -and $bytes[0] -eq 0xEF -and $bytes[1] -eq 0xBB -and $bytes[2] -eq 0xBF)) { $file.Name }
        }
        @($missing) | Should -BeNullOrEmpty
    }

    It 'name no application that uses the module, in any file of the repository' {
        # The names are read from FORBIDDEN_APP_NAMES (comma-separated), so they are not written in the repository.
        # CI sets it from the repository variable of the same name and fails without it. Locally the test is skipped.
        $names = @($env:FORBIDDEN_APP_NAMES -split '[,;]' | ForEach-Object { $_.Trim() } | Where-Object { $_ })
        if ($names.Count -eq 0) {
            if ($env:CI -eq 'true') { throw 'FORBIDDEN_APP_NAMES is not set: define the repository variable FORBIDDEN_APP_NAMES.' }
            Write-Warning 'FORBIDDEN_APP_NAMES is not set: the application name check is skipped locally.'
            Set-ItResult -Skipped -Because 'FORBIDDEN_APP_NAMES is not set'
            return
        }
        # Only the files git tracks: local, ignored files (notes, personal instructions) are not part of the repository.
        # This file is excluded because it is the one that reads the names.
        $tracked = @(git -C $script:root ls-files) | Where-Object { $_ -ne 'tests/Unit/Hygiene.Tests.ps1' }
        $files = @($tracked | ForEach-Object { Get-Item -LiteralPath (Join-Path $script:root $_) })
        $hits = foreach ($name in $names) {
            $files | Select-String -Pattern $name -SimpleMatch -CaseSensitive:$false |
                ForEach-Object { '{0}:{1}' -f $_.Path, $_.LineNumber }
        }
        @($hits) | Should -BeNullOrEmpty
    }
}

Describe 'Public API documentation' -Tag 'CrossPlatform' {
    It 'lists every exported command and alias in docs/API.md' {
        $manifest = Import-PowerShellDataFile -Path (Join-Path $script:root 'HermesConsoleUI.psd1')
        $api = Get-Content -LiteralPath (Join-Path $script:root 'docs/API.md') -Raw
        $names = @($manifest.FunctionsToExport) + @($manifest.AliasesToExport)
        $missing = @($names | Where-Object { $api -notmatch [regex]::Escape("``$_``") })
        $missing | Should -BeNullOrEmpty
    }
}
