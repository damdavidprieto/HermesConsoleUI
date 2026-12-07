<#
.SYNOPSIS
    Builds HermesConsoleUI into output/HermesConsoleUI, ready to install or publish.

.DESCRIPTION
    Runs PSScriptAnalyzer with PSScriptAnalyzerSettings.psd1 and the Pester tests, then copies
    only the files the module needs at runtime into output/HermesConsoleUI and validates the
    result. Publish that folder, never the repository root, so tests, docs and .git never reach
    the PowerShell Gallery.

.PARAMETER InstallDependencies
    Install Pester 5 and PSScriptAnalyzer for the current user first.

.PARAMETER SkipAnalysis
    Do not run PSScriptAnalyzer.

.PARAMETER SkipTests
    Do not run the Pester tests.

.PARAMETER TestTag
    Run only the tests with one of these tags, such as CrossPlatform (see tests/README.md).

.PARAMETER ExcludeTag
    Skip the tests with any of these tags, such as Slow.

.PARAMETER SkipBuild
    Stop after the analysis and the tests: do not copy the package into output/.

.PARAMETER TestResultPath
    Also write the test results as NUnit XML to this path.

.EXAMPLE
    ./build.ps1 -InstallDependencies

.EXAMPLE
    ./build.ps1 -SkipTests

.EXAMPLE
    ./build.ps1 -TestTag CrossPlatform
#>
[CmdletBinding()]
param(
    [switch]$InstallDependencies,
    [switch]$SkipAnalysis,
    [switch]$SkipTests,
    [string[]]$TestTag,
    [string[]]$ExcludeTag,
    [switch]$SkipBuild,
    [string]$TestResultPath
)

$ErrorActionPreference = 'Stop'
$moduleName = 'HermesConsoleUI'
$testsPath = Join-Path $PSScriptRoot 'tests'
$outputDir = Join-Path $PSScriptRoot "output/$moduleName"

# Files and folders the module needs at runtime: everything HermesConsoleUI.psm1 loads.
$runtimeItems = @(
    "$moduleName.psd1"
    "$moduleName.psm1"
    'LICENSE'
    'README.md'
    'en-US'
    'config'
    'src'
    'modules'
)

if ($InstallDependencies) {
    Install-Module Pester -MinimumVersion 5.0.0 -MaximumVersion 5.99.99 -Force -SkipPublisherCheck -Scope CurrentUser
    Install-Module PSScriptAnalyzer -Force -SkipPublisherCheck -Scope CurrentUser
}

if (-not $SkipAnalysis) {
    Write-Host 'Running PSScriptAnalyzer...' -ForegroundColor Cyan
    # CI pins the version (PSSCRIPTANALYZER_VERSION) so that the cached copy is the one that runs.
    if ($env:PSSCRIPTANALYZER_VERSION) { Import-Module PSScriptAnalyzer -RequiredVersion $env:PSSCRIPTANALYZER_VERSION -Force }
    $settings = Join-Path $PSScriptRoot 'PSScriptAnalyzerSettings.psd1'
    $sources = $runtimeItems | ForEach-Object { Join-Path $PSScriptRoot $_ } |
        Get-ChildItem -Recurse -Include '*.ps1', '*.psm1', '*.psd1' -File
    # PSScriptAnalyzer 1.2x sometimes throws a NullReferenceException while it loads its rules
    # (the message depends on the Windows language). The same call succeeds when repeated, so
    # each file gets up to three attempts; a third failure is reported.
    $issues = foreach ($source in $sources) {
        for ($attempt = 1; $attempt -le 3; $attempt++) {
            try { Invoke-ScriptAnalyzer -Path $source.FullName -Settings $settings -ErrorAction Stop; break }
            catch { if ($attempt -eq 3) { throw }; Write-Verbose "Retrying $($source.Name): $($_.Exception.Message)"; Start-Sleep -Seconds 1 }
        }
    }
    if ($issues) {
        $issues | Format-Table RuleName, Severity, ScriptName, Line, Message -AutoSize -Wrap | Out-Host
        throw "PSScriptAnalyzer found $(@($issues).Count) issue(s)."
    }
}

if (-not $SkipTests) {
    Write-Host 'Running Pester tests...' -ForegroundColor Cyan
    # The runner prints the time of each test file and throws when a test fails.
    $runner = @{}
    if ($TestTag) { $runner.Tag = $TestTag }
    if ($ExcludeTag) { $runner.ExcludeTag = $ExcludeTag }
    if ($TestResultPath) { $runner.ResultPath = $TestResultPath }
    & (Join-Path $testsPath 'Invoke-TestSuite.ps1') @runner
}

if ($SkipBuild) {
    Write-Host 'Skipping the package build (-SkipBuild).' -ForegroundColor Yellow
    return
}

Write-Host "Building $outputDir..." -ForegroundColor Cyan
if (Test-Path $outputDir) { Remove-Item $outputDir -Recurse -Force }
New-Item -ItemType Directory -Path $outputDir -Force | Out-Null

foreach ($item in $runtimeItems) {
    $source = Join-Path $PSScriptRoot $item
    $destination = Join-Path $outputDir $item
    New-Item -ItemType Directory -Path (Split-Path $destination -Parent) -Force | Out-Null
    Copy-Item -Path $source -Destination $destination -Recurse -Force
}

$manifest = Test-ModuleManifest -Path (Join-Path $outputDir "$moduleName.psd1")
$forbidden = '.git', '.github', 'tests', 'docs', 'examples', 'logs', 'output', 'user'
$unexpected = @(Get-ChildItem $outputDir -Force | Where-Object { $_.Name -in $forbidden }) +
    @(Get-ChildItem $outputDir -Recurse -Force -File | Where-Object { $_.Extension -in '.log', '.nupkg' })
if ($unexpected) {
    throw "Build output contains files that must not be published: $($unexpected.FullName -join ', ')"
}

Write-Host "Built $moduleName $($manifest.Version) in $outputDir" -ForegroundColor Green
