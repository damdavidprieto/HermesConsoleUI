<#
.SYNOPSIS
    Runs the Pester tests and reports the time each test file takes.

.DESCRIPTION
    Runs the test files under -Path (the tests folder by default) with Pester 5. -Tag keeps only the tests that
    have one of the tags, -ExcludeTag drops the tests that have one of them. Prints one row per test file that
    ran, with its number of tests, its failures and its time; the files slower than -SlowSeconds are marked.
    When GitHub Actions provides a step summary, the same table is written there. Throws when a test fails.

    When PESTER_VERSION is set (the CI pins it) that Pester version is used; otherwise any 5.x Pester.
    It runs on PowerShell 7.

.PARAMETER Tag
    Run only the tests with at least one of these tags, such as CrossPlatform.

.PARAMETER ExcludeTag
    Skip the tests with any of these tags, such as Slow.

.PARAMETER SlowSeconds
    Files that take longer than this are marked as slow. Defaults to 5.

.PARAMETER ResultPath
    Write the results as an NUnit XML file at this path.

.PARAMETER Path
    The tests to run. Defaults to the folder of this script.

.EXAMPLE
    ./tests/Invoke-TestSuite.ps1 -Tag CrossPlatform

    Runs only the tests that do not depend on Windows.

.EXAMPLE
    ./tests/Invoke-TestSuite.ps1 -ExcludeTag Slow -ResultPath test-results/quick.xml

    Skips the slow files and writes the results as NUnit XML.
#>
[CmdletBinding()]
param(
    [string[]]$Tag,
    [string[]]$ExcludeTag,
    [ValidateRange(0, 3600)]
    [double]$SlowSeconds = 5,
    [string]$ResultPath,
    [string]$Path = $PSScriptRoot
)

$ErrorActionPreference = 'Stop'
# A Pester 5 already loaded in this session is used as it is; otherwise the pinned or the newest 5.x is imported.
if (-not (Get-Module -Name Pester | Where-Object { $_.Version.Major -eq 5 })) {
    if ($env:PESTER_VERSION) {
        Import-Module Pester -RequiredVersion $env:PESTER_VERSION
    }
    else {
        Import-Module Pester -MinimumVersion 5.0.0 -MaximumVersion 5.99.99
    }
}

# Start-up cost of the tools (Pester and PSScriptAnalyzer load their rules on first use). It is paid here, before the
# tests are timed, and reported on its own: it does not count against the ten-second limit of a single test.
$startup = [Diagnostics.Stopwatch]::StartNew()
Import-Module PSScriptAnalyzer -MinimumVersion 1.25.0 -ErrorAction Stop
$null = Invoke-ScriptAnalyzer -ScriptDefinition '$null' -IncludeDefaultRules
$startup.Stop()
"arranque: {0:N1} s (Pester y PSScriptAnalyzer, fuera del límite por test)" -f $startup.Elapsed.TotalSeconds | Out-Host

$config = New-PesterConfiguration
$config.Run.Path = $Path
$config.Run.PassThru = $true
$config.Output.Verbosity = 'Normal'
if ($Tag) { $config.Filter.Tag = $Tag }
if ($ExcludeTag) { $config.Filter.ExcludeTag = $ExcludeTag }
if ($ResultPath) {
    $folder = Split-Path -Parent $ResultPath
    if ($folder) { New-Item -ItemType Directory -Path $folder -Force | Out-Null }
    $config.TestResult.Enabled = $true
    $config.TestResult.OutputFormat = 'NUnitXml'
    $config.TestResult.OutputPath = $ResultPath
}

$result = Invoke-Pester -Configuration $config

# One row per test file that ran, with its time in seconds, the slowest first.
$repository = Split-Path -Parent $PSScriptRoot
$measured = foreach ($container in @($result.Containers | Where-Object Executed)) {
    $file = [string]$container.Name
    if ($file.StartsWith($repository)) { $file = $file.Substring($repository.Length).TrimStart('\', '/') }
    [pscustomobject]@{
        File    = $file
        Tests   = $container.TotalCount
        Failed  = $container.FailedCount
        Skipped = $container.SkippedCount
        Seconds = [math]::Round($container.Duration.TotalSeconds, 2)
    }
}
$rows = @($measured | Sort-Object Seconds -Descending)

$rows | Format-Table @{ Name = 'File'; Expression = { $_.File } }, Tests, Failed, Skipped,
@{ Name = 'Seconds'; Expression = { '{0:N2}' -f $_.Seconds } },
@{ Name = 'Slow'; Expression = { if ($_.Seconds -gt $SlowSeconds) { 'slow' } else { '' } } } -AutoSize | Out-Host

$slow = @($rows | Where-Object { $_.Seconds -gt $SlowSeconds })
"Tests: $($result.PassedCount) passed, $($result.FailedCount) failed, $($result.SkippedCount) skipped; " +
"$($rows.Count) files, $($slow.Count) slower than $SlowSeconds s" | Out-Host

# The ten slowest tests, and a failure when one test alone takes more than 10 seconds.
$tests = @($result.Tests | Sort-Object { $_.Duration.TotalSeconds } -Descending)
"Slowest tests:" | Out-Host
$tests | Select-Object -First 10 | ForEach-Object {
    '{0,8:N2} s  {1}' -f $_.Duration.TotalSeconds, $_.ExpandedPath
} | Out-Host
$tooSlow = @($tests | Where-Object { $_.Duration.TotalSeconds -gt 10 })

if ($env:GITHUB_STEP_SUMMARY) {
    $lines = @('### Test time per file', '', '| File | Tests | Failed | Skipped | Seconds | Slow |', '|---|---:|---:|---:|---:|:---:|')
    foreach ($row in $rows) {
        $isSlow = if ($row.Seconds -gt $SlowSeconds) { 'yes' } else { '' }
        $lines += '| `{0}` | {1} | {2} | {3} | {4:N2} | {5} |' -f $row.File, $row.Tests, $row.Failed, $row.Skipped, $row.Seconds, $isSlow
    }
    Add-Content -LiteralPath $env:GITHUB_STEP_SUMMARY -Value $lines -Encoding utf8
}

if ($result.FailedCount -gt 0) {
    throw "$($result.FailedCount) test(s) failed."
}
if ($tooSlow.Count -gt 0) {
    throw "$($tooSlow.Count) test(s) take more than 10 seconds: $($tooSlow.ExpandedPath -join '; ')"
}
