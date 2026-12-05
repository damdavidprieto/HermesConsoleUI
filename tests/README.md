# Tests

Pester 5 tests. `build.ps1` runs all of them. CI runs them in these lanes:

- **Windows, PowerShell 7:** every test, then the package is built and uploaded for the other jobs.
- **Linux and macOS, PowerShell 7:** the tests tagged `CrossPlatform`, then the package from the Windows job is
  imported there and a simulated prompt is answered.
- **Windows, install check:** the package built there is installed with `Install-Module` from a local repository, and
  it must load automatically in a new session.

| Folder | What it checks |
|---|---|
| `QA/` | Module quality: complete help for every exported command, no PSScriptAnalyzer findings with `PSScriptAnalyzerSettings.psd1`, changelog format, manifest metadata and exports. Shared with ArgosCCF and ThemisRules, and not tagged, so it runs only on Windows. |
| `Unit/Components.Tests.ps1` | What each component writes, themes, localization, menus and layouts. |
| `Unit/Security.Tests.ps1` | Removal of terminal escape sequences and validation of menu input. |
| `Unit/Manifest.Tests.ps1` | Exports and source file encoding (UTF-8 with BOM for non-ASCII files). |
| `Unit/Examples.Tests.ps1` | Runs the non-interactive scripts in `examples/`. Not tagged: runs only on Windows. |
| `Unit/Hygiene.Tests.ps1` | Byte order marks of the script files, no mention of a consuming application in the module, and `docs/API.md` lists every exported command. |
| `Unit/Simulation.Tests.ps1` | Simulated keys and answers, prompts that end in ':' or '?', segments merged into one list, the label width of key-value lists, cut text with line breaks and the prefix of `Write-ConsoleText`. |
| `Unit/Styles.Tests.ps1` | Colors by meaning: the built-in styles `Ok`, `Info`, `Warning`, `Alert` and `Muted`, every color parameter accepting a style or a role, redefining a style, `New-ConsoleSegment` and the array trap. |
| `Unit/Tables.Tests.ps1` | Table columns: `Fill` (wrap and cut), `Bar`, `Color`, `Cell` (rows made of segments), and the colors of rows, columns and cells. |
| `Unit/Lines.Tests.ps1` | Lines of segments, named styles, layout settings, key-value lists, grids, styles in tables and charts, titles and rules, captures to a file, `Wait-ConsoleKey` and the `Write-Host` redirection. |
| `Unit/TextAndPrompts.Tests.ps1` | Text width, cutting and wrapping, exact colors, answers in captures, keyed menus, filtering and status lines. |
| `Unit/Robustness.Tests.ps1` | Partial configuration files, locales by language, input that runs out, trees, tables and layouts. |
| `Unit/Workflow.Tests.ps1` | `Invoke-ConsoleWorkflow` (plan, explanations, failures, cancellation, skipped steps, locales) and `Read-ConsolePassword` with `-MinLength` and `-Repeat`. |

## Tags and time

- `CrossPlatform`: the tests that do not depend on Windows. The console simulation (`Simulation.Tests.ps1`) is one of
  them, with the text, the prompts and the components. CI runs them on Linux and macOS too. The tests use forward
  slashes in paths and set the locale they need, so they do not depend on the system culture.
- `Slow`: the tests that take seconds because they start other PowerShell processes. The spinner runs its work in a
  background job, so `Progress and prompts` in `Components.Tests.ps1` has this tag.

`tests/Invoke-TestSuite.ps1` runs the tests with the filters below. It prints the time of each test file and marks the
files slower than 5 seconds; in GitHub Actions it also writes that table to the job summary.

```powershell
./tests/Invoke-TestSuite.ps1                                   # everything
./tests/Invoke-TestSuite.ps1 -Tag CrossPlatform                # what runs on Linux and macOS
./tests/Invoke-TestSuite.ps1 -ExcludeTag Slow                  # quick feedback while working
./tests/Invoke-TestSuite.ps1 -ResultPath test-results/run.xml  # NUnit XML, as the CI artifacts
```

`QA/Module.Tests.ps1` is the slowest file in our runs, because PSScriptAnalyzer checks every file. It is not tagged,
since it is shared with the other modules; the runner marks it as slow.

Pester can also run a single file, without the runner:

```powershell
Invoke-Pester -Path ./tests/Unit/Components.Tests.ps1
```

Components write with `Write-Host`. To check their output, mock it inside the module:

```powershell
Mock -ModuleName HermesConsoleUI Write-Host { $script:lines += ($Object -join ' ') }
```
