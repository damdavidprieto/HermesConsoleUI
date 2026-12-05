# HermesConsoleUI guide

How to use the components for the common cases: which question to ask, colors by meaning, lines of segments,
tables, step-by-step tasks and the output of `Write-Host`. The reference of every command, with its parameters, is
in [API.md](API.md) and in `Get-Help <command> -Full`.

- [Which question to ask](#which-question-to-ask)
- [Colors by meaning](#colors-by-meaning)
- [Lines made of segments](#lines-made-of-segments)
- [Tables](#tables)
- [Step-by-step tasks](#step-by-step-tasks)
- [Write-Host through the module](#write-host-through-the-module)
- [Captures and plain text](#captures-and-plain-text)

## Which question to ask

There are four ways to ask the user to choose. All four stay, and each one's help names the others as variants.

| The case | Use | It returns |
|---|---|---|
| A menu of actions: each option has a key and a note, one option is recommended, and the arrow keys or the key choose it | `Read-ConsoleMenu` | the key (a string), or `-Cancel` on Escape |
| A list of options (files, services, environments) where the person picks one, or several with `-Multiple` | `Read-ConsoleSelection` | the option itself, or its index with `-ReturnIndex`; `$null` when cancelled |
| A typed answer: a number, or one of some words, with no drawing of the options | `Read-ConsoleChoice` (`-MaxChoice`, or `-Choices` for words) | the number, or the word as written in `-Choices` |
| A numbered menu drawn with sections and separators, then the number is read | `Show-ConsoleMenu` (with `-ReturnIndex` to read the answer too) | the number of options, or the answer with `-ReturnIndex` |

Typed numbers for several options use `Read-ConsoleMultiChoice`. In a console without arrow keys (a pipe, a CI log, a
capture to a file), `Read-ConsoleMenu` and `Read-ConsoleSelection` list the options and read the typed answer, so the
same script works there.

```powershell
$action = Read-ConsoleMenu -Title 'Maintenance' -Recommended 'a' -Default 'q' -Cancel 'q' -Items ([ordered]@{
    a = 'Audit', 'Check every rule'
    r = 'Repair', 'Apply the pending rules', 'Yellow'
    q = 'Quit'
})

$target = Read-ConsoleSelection -Title 'Deploy to' -Options 'Development', 'Staging', 'Production'
```

## Colors by meaning

A color parameter accepts any of these names, in every component (`Write-ConsoleText -Color`, the segments, the menus,
the tables, the boxes, the lists and the charts):

- a console color: `Red`, `DarkGray`, `Cyan`...
- a theme role, which follows the active theme (`Set-ConsoleTheme`): `Primary`, `Secondary`, `Success`, `Warning`,
  `Error`, `Info`, `Muted`, `Highlight`;
- a registered style (`Register-ConsoleStyle`), which is a color of its own or a set of values: the five styles of
  meaning below, and yours;
- `#RRGGBB`, shown exactly where the terminal allows it.

The module registers five styles of meaning. Each one is a theme role, so it follows the theme:

| Style | Spanish | Role | Typical use |
|---|---|---|---|
| `Ok` | ok | `Success` | done, compliant, running |
| `Info` | info | `Info` | information that is not a result |
| `Warning` | aviso | `Warning` | something to look at, not a failure |
| `Alert` | alerta | `Error` | a failure, a risk, a state to fix |
| `Muted` | apagado | `Muted` | secondary text, the disabled or unused |

```powershell
Write-ConsoleText 'Backup {Ok}completed{/}, {Warning}2 files skipped{/}, {Alert}1 error{/}'
Write-ConsoleLine @(New-ConsoleSegment -Value 'Stopped' -Style 'Alert' -Width 10)
```

### Recipe: replace colors by meanings

Scripts often write the colors themselves: `-Color 'Yellow'`, `Color = 'DarkGray'`, `{Red}`. To make the meaning
explicit, and to let one place decide the look:

1. Find the color names in the scripts:

   ```powershell
   Select-String -Path .\*.ps1, .\modules\*.ps1 -Pattern "'(Green|Yellow|DarkYellow|Red|DarkRed|Cyan|DarkCyan|Gray|DarkGray)'"
   ```

2. Choose the meaning of each one. A common mapping:

   | Color written | Meaning | Replace with |
   |---|---|---|
   | `Green`, `DarkGreen` | ok | `Ok` |
   | `Yellow`, `DarkYellow` | warning | `Warning` |
   | `Red`, `DarkRed` | alert | `Alert` |
   | `Cyan`, `DarkCyan`, `Blue` | information | `Info` |
   | `Gray`, `DarkGray` | muted | `Muted` |

3. Replace them. The names work wherever a color is accepted:

   ```powershell
   # Before
   Write-ConsoleLine @{ Text = $name; Color = 'DarkGray' }, @{ Text = $state; Color = 'Yellow' }

   # After
   Write-ConsoleLine @(
       New-ConsoleSegment -Text $name -Color Muted
       New-ConsoleSegment -Text $state -Color Warning
   )
   ```

4. To change what a meaning looks like in your application, redefine its style. A redefinition changes the color of
   that name wherever the name is used, and nothing else:

   ```powershell
   Register-ConsoleStyle -Name Alert -Default 'Magenta'
   ```

5. To change the whole palette, choose a theme with `Set-ConsoleTheme`. The roles and the five styles follow it.

The components of the module (titles, status messages, borders) keep their theme roles, so redefining a style does not
change them. Set the theme for those.

## Lines made of segments

`Write-ConsoleLine`, `Write-ConsoleGrid` and `Write-ConsoleKeyValue` take segments: the parts of a line, each with its
own text, color and width. Write each segment with `New-ConsoleSegment`, which returns a hashtable:

```powershell
Write-ConsoleLine @(
    New-ConsoleSegment -Value $rule.Status -Style State -Width 12
    New-ConsoleSegment -Text $rule.Id -Color DarkCyan -Width 8
    New-ConsoleSegment -Text $rule.Title -Fill Cut
    $(if ($rule.Risk) { New-ConsoleSegment -Text 'risk' -Color Alert -Gap 2 })
)
```

The settings are the keys of a segment hashtable: `Text`, `Value` (with `Style`), `Color`, `Width`, `Align`, `Fill`
(`Cut` or `Wrap`), `Gap`, `Bar`, `Max` and `Empty`. A segment with `$null` (a condition that is false) is skipped.

### The array trap

A segment written as an array, `@('text', 'Red')`, is correct only with a comma in front of it, and only when each
array is on its own line:

```powershell
Write-ConsoleLine @(
    ,@('Disk', 'Red')
    ,@('Free', 'Green')
)
```

Without the comma, PowerShell merges the arrays into one flat list: `Disk`, `Red`, `Free`, `Green`. The module then
refuses the line, because a color name found as text after another text is the sign of the mistake. On one line,
`@( ,@('Disk', 'Red') ,@('Free', 'Green') )`, the first array is wrapped instead of separated, and the module refuses
that too. `New-ConsoleSegment` avoids the trap: a hashtable is never merged, so it needs no comma, and it can be
written one per line, on one line, or inside a condition.

## Tables

`Write-ConsoleTable` takes one column definition per column (a hashtable or an object). Each one can have `Header`,
`Property`, `Width`, `Align`, `Map`, `Colors`, `Style`, `Color`, `Fill`, `Bar`, `Max` and `Cell`, described in the help
of the command.

- `Width` is the width of the column, including the space after it. Without `Width` the column is as wide as its
  longest value, up to the `MaxColumnWidth` of the configuration.
- `Fill` is `Cut` (the default: a longer value is cut with an ellipsis) or `Wrap` (the value continues under itself).
- `Bar` draws a percentage as a bar; `Style` colors it by its thresholds.
- `Cell` is a script block that receives the row and returns its segments, so a row can be made of segments.

A hand-made list of segments becomes a table with the same look. These two produce the same rows:

```powershell
# One line of segments per level
foreach ($level in $levels) {
    Write-ConsoleLine @(
        New-ConsoleSegment -Text $level.Name -Width 16
        New-ConsoleSegment -Bar $level.Percent -Width 24 -Style Percent
        New-ConsoleSegment -Value $level.Percent -Style Percent
    )
}

# The same rows as a table (Width 25 is a bar of 24 columns and its space)
Write-ConsoleTable -Data $levels -Columns @(
    @{ Header = 'Level'; Property = 'Name'; Width = 17 }
    @{ Header = 'Coverage'; Property = 'Percent'; Bar = $true; Width = 25; Style = 'Percent' }
    @{ Header = '%'; Property = 'Percent'; Style = 'Percent' }
)
```

Both use the style `Percent`, registered once:

```powershell
Register-ConsoleStyle -Name Percent -Thresholds @{ 0 = 'Alert'; 70 = 'Warning'; 100 = 'Ok' } -Format '{0} %'
```

## Step-by-step tasks

`Invoke-ConsoleWorkflow` runs a list of steps in order. It shows the plan, explains each step, marks it as done, failed,
skipped or not run, and returns what happened.

Each step has a `Name`, an `Action` (a script block), and optionally an `Explain`, a `Skip` and a `SkipReason`.

**The context.** Each action receives a hashtable, the context, as its argument (`$c` below). A step leaves what the
next steps need in it. Values the steps need from the caller go in with `-Variables`, which are copied into the context
before the first step:

```powershell
$result = Invoke-ConsoleWorkflow -Title 'Copy the logs' -Variables @{ Server = 'web1'; Target = 'D:\logs' } -Steps @(
    @{
        Name = 'Check the target'
        Explain = 'The copy needs the folder to exist.'
        Action = { param($c)
            if (-not (Test-Path $c.Target)) { throw "The folder $($c.Target) does not exist: create it or choose another." }
            $c.Files = @(Get-ChildItem -Path $c.Target)
        }
    }
    @{
        Name = 'Copy from the server'
        Explain = 'Copies the logs of the server.'
        Skip = { param($c) $c.Files.Count -gt 0 }
        SkipReason = { param($c) "$($c.Files.Count) files are already in $($c.Target)" }
        Action = { param($c) Copy-Item -Path "\\$($c.Server)\logs\*" -Destination $c.Target }
    }
    @{
        Name = 'Confirm'
        Explain = 'Asks before anything is overwritten.'
        Action = { param($c)
            if (-not (Read-ConsoleConfirmation -Message 'Overwrite the files?' -Default $false)) {
                throw [System.OperationCanceledException]::new('nothing was copied')
            }
        }
    }
)
```

A step can also see the variables of the scope it is called from, because it runs there. Prefer the context: a script
block made with `GetNewClosure()` keeps its local variables but loses access to `$script:` variables, and the context
works in every case.

**Failing with a reason.** Throw a message that says what went wrong and what to do. The step is marked `Failed`, the
message is shown as its reason, and the steps after it are `NotRun` (with `-ContinueOnError` the sequence goes on). In
the example above, a missing folder stops the task with: `The folder D:\logs does not exist: create it or choose another.`

**Cancelling.** Throw `[System.OperationCanceledException]`. The person decided not to go on, so the task ends without an
error: `Cancelled`, with the message as the reason (`Cancelled: nothing was copied`), and the steps after it are not run.
In the example, a "no" at the confirmation cancels.

**Skipping.** `Skip = $true` (with a `SkipReason` string) skips a step always. A script block in `Skip` receives the
context and is evaluated when the step's turn comes, so it can use what the earlier steps found. Its `SkipReason` may be a
script block too. A script block that throws fails its step.

The result has `Success`, `Cancelled`, `Steps` (`Name`, `Status`, `Error`, `Output`, `Seconds`) and `Context`.

## Write-Host through the module

`Enable-ConsoleHostRedirect` makes the `Write-Host` calls of the module, or of the script, that calls it, write through
HermesConsoleUI. The output then has no control characters, honours `NO_COLOR`, `#RRGGBB`, theme roles and registered styles, and reaches output handlers
and captures. The code that already calls `Write-Host` needs no change.

```powershell
# At the top of a module
Enable-ConsoleHostRedirect

# At the end, or in the module's Remove hook
Disable-ConsoleHostRedirect
```

The redirection covers only its own scope. Two modules that both redirect, and a third that does not, each keep their own
behaviour: the first two go through the module, the third keeps the real `Write-Host`, and its output is not in a capture
(`Start-ConsoleCapture`). Call the two commands from inside the module or the script, not at the prompt: a redefinition
made at the prompt belongs to the whole session, and the command warns about it.

## Captures and plain text

`Start-ConsoleCapture -Path` keeps a copy of the output and of the answers in a file, line by line. `Stop-ConsoleCapture`
ends it. With a capture, prompts read the typed answer instead of the arrow keys, so the file shows the options and the
answer.

`Set-ConsoleTextMode -Mode Plain`, or the environment variable `HERMESCONSOLEUI_PLAIN=1`, writes the screen as plain text,
with no colors and no escape sequences. Use it for transcripts and logs. The output handlers keep the colors they receive.
