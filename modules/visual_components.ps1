# HermesConsoleUI - visual components.
#
# Lists, trees, charts, sparklines, panels, boxes and tables.
# Every color parameter defaults to the active theme (see Set-ConsoleTheme).

function Show-ConsoleList {
    <#
    .SYNOPSIS
        Displays a bulleted or numbered list.

    .DESCRIPTION
        Writes one line per item, prefixed with a bullet or, with -Numbered, with its
        position. Lines longer than -Width are cut with an ellipsis. With -ReturnLines the lines are returned
        instead of written, so the list can be placed inside a layout column or a panel.

    .PARAMETER Items
        The items to list. Each item is converted to text.

    .PARAMETER Numbered
        Number the items (1., 2., 3.) instead of using a bullet.

    .PARAMETER Bullet
        Bullet text used when -Numbered is not set. Defaults to a round bullet.

    .PARAMETER Color
        Console color for the items. Defaults to the theme's Highlight color.

    .PARAMETER Width
        Maximum line length, including the prefix. 0 or less disables the limit. Defaults to 40.

    .PARAMETER ReturnLines
        Return the formatted lines instead of writing them to the console.

    .EXAMPLE
        Show-ConsoleList -Items "Apples", "Pears", "Plums"

        Displays three bulleted items.

    .EXAMPLE
        Get-Service | Select-Object -First 5 -ExpandProperty Name | ForEach-Object { $_ } |
            Show-ConsoleList -Numbered

        Displays the first five service names as a numbered list.

    .EXAMPLE
        $lines = Show-ConsoleList -Items "One", "Two" -ReturnLines

        Returns the two formatted lines without writing them.
    #>
    [CmdletBinding()]
    [OutputType([object[]])]
    param(
        [Parameter(Mandatory = $true, ValueFromPipeline = $true)]
        [AllowEmptyCollection()]
        [object[]]$Items,

        [switch]$Numbered,

        [string]$Bullet = [string][char]0x2022,

        [string]$Color,

        [int]$Width = 40,

        [switch]$ReturnLines
    )

    begin {
        $all = [System.Collections.Generic.List[object]]::new()
    }
    process {
        foreach ($item in $Items) { $all.Add($item) }
    }
    end {
        if ($all.Count -eq 0) {
            if ($ReturnLines) { return @() }
            return
        }
        $lines = for ($i = 0; $i -lt $all.Count; $i++) {
            $prefix = if ($Numbered) { ($i + 1).ToString() + '. ' } else { $Bullet + ' ' }
            $fullLine = $prefix + [string]$all[$i]
            if ($Width -gt 0) { $fullLine = Format-ConsoleText -Text $fullLine -Width $Width }
            $fullLine
        }

        if ($ReturnLines) { return @($lines) }

        $Color = Resolve-UIColor -Color $Color -Role Highlight
        foreach ($l in $lines) { Write-HermesHost "  $l" -ForegroundColor $Color }
    }
}

function Write-ConsoleTree {
    <#
    .SYNOPSIS
        Displays a hashtable as a tree.

    .DESCRIPTION
        Writes each key as a branch. A value that is a hashtable becomes a nested branch;
        a string or an array becomes leaves under its key. The last item of each level is drawn
        with a corner and the others with a tee, and the vertical line stops after the last one.
        Use ordered hashtables ([ordered]@{}) to control the order of the branches. With
        -ReturnLines the lines are returned instead of written, for layouts and panels.

    .PARAMETER TreeData
        The tree to display: keys are branch names, values are nested hashtables, strings or arrays.

    .PARAMETER Indent
        Text placed before every line. Defaults to two spaces.

    .PARAMETER ReturnLines
        Return the tree lines instead of writing them to the console.

    .EXAMPLE
        Write-ConsoleTree -TreeData ([ordered]@{ src = [ordered]@{ Core = "Config.ps1", "Localization.ps1" }; tests = "Unit" })

        Displays:
          ├── src
          │   └── Core
          │       ├── Config.ps1
          │       └── Localization.ps1
          └── tests
              └── Unit
    #>
    [CmdletBinding()]
    [OutputType([object[]])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNull()]
        [System.Collections.IDictionary]$TreeData,

        [string]$Indent = '  ',

        [switch]$ReturnLines
    )

    $lines = [System.Collections.Generic.List[object]]::new()
    Add-ConsoleTreeLine -TreeData $TreeData -Prefix $Indent -Lines $lines
    if ($ReturnLines) { return @($lines | ForEach-Object { $_[0] }) }

    $colors = @{ Branch = Resolve-UIColor -Role Primary; Leaf = Resolve-UIColor -Role Muted }
    foreach ($line in $lines) { Write-HermesHost $line[0] -ForegroundColor $colors[$line[1]] }
}

function Add-ConsoleTreeLine {
    <#
    .SYNOPSIS
        Adds the lines of one tree level (text and kind, Branch or Leaf) to a list, for Write-ConsoleTree.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)][System.Collections.IDictionary]$TreeData,
        [Parameter(Mandatory = $true)][AllowEmptyString()][string]$Prefix,
        [Parameter(Mandatory = $true)][AllowEmptyCollection()][System.Collections.Generic.List[object]]$Lines
    )

    $tee = [string][char]0x251C + [char]0x2500 + [char]0x2500 + ' '
    $corner = [string][char]0x2514 + [char]0x2500 + [char]0x2500 + ' '
    $pipe = [string][char]0x2502 + '   '
    $keys = @($TreeData.Keys)
    for ($k = 0; $k -lt $keys.Count; $k++) {
        $last = $k -eq $keys.Count - 1
        $Lines.Add(@(($Prefix + $(if ($last) { $corner } else { $tee }) + $keys[$k]), 'Branch'))
        $childPrefix = $Prefix + $(if ($last) { '    ' } else { $pipe })
        $value = $TreeData[$keys[$k]]
        if ($value -is [System.Collections.IDictionary]) {
            Add-ConsoleTreeLine -TreeData $value -Prefix $childPrefix -Lines $Lines
        }
        elseif ($null -ne $value) {
            $items = @($value)
            for ($n = 0; $n -lt $items.Count; $n++) {
                $Lines.Add(@(($childPrefix + $(if ($n -eq $items.Count - 1) { $corner } else { $tee }) + $items[$n]), 'Leaf'))
            }
        }
    }
}

function Write-ConsoleChart {
    <#
    .SYNOPSIS
        Displays a value as a horizontal bar with its percentage.

    .DESCRIPTION
        Writes "Label: NN% [bar]", where the bar is filled in proportion to Value / Max.
        Values above Max show a full bar. With -Thresholds the color depends on the percentage, for example
        red below 70, yellow below 100 and green at 100. With -ReturnLines the line is returned instead of
        written, for use in layouts and panels. Without -Label only the percentage and the bar are written.

    .PARAMETER Label
        Text shown before the percentage. Optional.

    .PARAMETER Value
        The current value, 0 or more.

    .PARAMETER Max
        The value that represents 100%. Defaults to 100.

    .PARAMETER Color
        Console color for the percentage and bar. Defaults to the theme's Success color.

    .PARAMETER Thresholds
        Colors by percentage: a hashtable from the lowest percentage of each color to the color, such as
        @{ 0 = 'Red'; 70 = 'Yellow'; 100 = 'Green' }. The color of the highest threshold reached is used;
        below all of them, -Color.

    .PARAMETER Style
        A style registered with Register-ConsoleStyle that colors the bar by its percentage, instead of -Thresholds.

    .PARAMETER Width
        Number of characters in the bar. Defaults to 20.

    .PARAMETER NoNewline
        Do not end the line, to write more after the bar.

    .PARAMETER ReturnLines
        Return the formatted line instead of writing it to the console.

    .EXAMPLE
        Write-ConsoleChart -Label "CPU" -Value 45

        Displays "CPU: 45% [█████████░░░░░░░░░░░]".

    .EXAMPLE
        Write-ConsoleChart -Label "Memory" -Value 6144 -Max 8192 -Color Yellow

        Displays memory use as 75% of 8192, in yellow.

    .EXAMPLE
        Write-ConsoleChart -Label "Compliance" -Value 82 -Thresholds @{ 0 = 'Red'; 70 = 'Yellow'; 100 = 'Green' }

        Displays the bar in yellow: 82% reaches 70 but not 100.
    #>
    [CmdletBinding()]
    [OutputType([object[]])]
    param(
        [AllowEmptyString()]
        [string]$Label = '',

        [Parameter(Mandatory = $true)]
        [ValidateRange(0, [int]::MaxValue)]
        [int]$Value,

        [ValidateRange(1, [int]::MaxValue)]
        [int]$Max = 100,

        [string]$Color,

        [System.Collections.IDictionary]$Thresholds,

        [string]$Style,

        [ValidateRange(1, 200)]
        [int]$Width = 20,

        [switch]$NoNewline,

        [switch]$ReturnLines
    )

    $percent = [Math]::Round(($Value / $Max) * 100)
    $filledLen = [Math]::Max(0, [Math]::Min($Width, [Math]::Floor(($Value / $Max) * $Width)))
    $bar = ([string][char]0x2588 * $filledLen) + ([string][char]0x2591 * ($Width - $filledLen))
    $prefix = if ($Label) { "${Label}: " } else { '' }

    if ($ReturnLines) { return @("$prefix$percent% [$bar]") }

    $barColor = Resolve-UIColor -Color $Color -Role Success
    if ($Thresholds) {
        $reached = @($Thresholds.Keys | Where-Object { ($_ -as [double]) -le $percent } | Sort-Object { [double]$_ } -Descending)
        if ($reached.Count) { $barColor = [string]$Thresholds[$reached[0]] }
    }
    if ($Style) {
        $styled = (Resolve-HermesStyleValue -Style (Get-HermesStyle -Name $Style) -Value $percent)[1]
        if ($styled) { $barColor = $styled }
    }
    if ($Label) { Write-HermesHost ('  ' + $Label + ': ') -NoNewline -ForegroundColor (Resolve-UIColor -Role Highlight) }
    else { Write-HermesHost '  ' -NoNewline }
    Write-HermesHost ([string]$percent + '% [' + $bar + ']') -ForegroundColor $barColor -NoNewline:$NoNewline
}

function Write-ConsoleSparkline {
    <#
    .SYNOPSIS
        Displays a series of numbers as an inline mini chart.

    .DESCRIPTION
        Draws one block character per value, from the lowest (shortest block) to the
        highest (full block), to show a trend in a single line. With -ShowMinMax the
        lowest values use the theme's Error color and the highest its Success color.

    .PARAMETER Data
        The numbers to draw, in order.

    .PARAMETER Color
        Console color for the sparkline. Defaults to the theme's Primary color.

    .PARAMETER ShowMinMax
        Color the minimum and maximum values differently.

    .EXAMPLE
        Write-ConsoleSparkline -Data 3, 5, 2, 8, 6, 9

        Displays a six-character sparkline.

    .EXAMPLE
        Write-ConsoleSparkline -Data (Get-Counter '\Processor(_Total)\% Processor Time' -SampleInterval 1 -MaxSamples 10).CounterSamples.CookedValue -ShowMinMax

        Displays ten CPU samples, highlighting the lowest and highest.
    #>
    [CmdletBinding()]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [double[]]$Data,

        [string]$Color,

        [switch]$ShowMinMax
    )

    $Color = Resolve-UIColor -Color $Color -Role Primary
    $chars = 0x2581..0x2588 | ForEach-Object { [string][char]$_ }
    $min = ($Data | Measure-Object -Minimum).Minimum
    $max = ($Data | Measure-Object -Maximum).Maximum
    $range = $max - $min

    if (-not $ShowMinMax -or $range -eq 0) {
        $sparkline = foreach ($value in $Data) {
            if ($range -eq 0) { $chars[4] } else { $chars[[int][Math]::Floor((($value - $min) / $range) * 7)] }
        }
        Write-HermesHost ('  ' + (-join $sparkline)) -ForegroundColor $Color
        return
    }

    Write-HermesHost '  ' -NoNewline
    foreach ($value in $Data) {
        $char = $chars[[int][Math]::Floor((($value - $min) / $range) * 7)]
        $valueColor = if ($value -eq $min) { Resolve-UIColor -Role Error } elseif ($value -eq $max) { Resolve-UIColor -Role Success } else { $Color }
        Write-HermesHost $char -NoNewline -ForegroundColor $valueColor
    }
    Write-HermesHost ''
}

function Write-ConsolePanel {
    <#
    .SYNOPSIS
        Displays the output of a script block inside a bordered panel.

    .DESCRIPTION
        Runs -Content and draws a border around the strings it returns, with an optional
        title in the top border. Lines longer than the panel are cut with an ellipsis. Only returned output
        is captured: text the script block writes with Write-Host appears outside the panel,
        so use components with -ReturnLines (or plain strings) inside it.
        The script block runs with your permissions; do not build it from untrusted input.

    .PARAMETER Title
        Optional title shown in the top border.

    .PARAMETER Content
        Script block whose output becomes the panel lines.

    .PARAMETER BorderStyle
        Border characters: Single (default), Double, Rounded or Heavy.

    .PARAMETER Color
        Console color for the border. Defaults to the theme's Primary color.

    .PARAMETER Width
        Total panel width, from 20 to 120. Defaults to 60.

    .EXAMPLE
        Write-ConsolePanel -Title "Status" -Content { "Service: running"; "Uptime: 3 days" }

        Displays the two lines inside a single-line border titled "Status".

    .EXAMPLE
        Write-ConsolePanel -BorderStyle Rounded -Content { Show-ConsoleList -Items "a", "b" -ReturnLines }

        Displays a list inside a rounded panel.
    #>
    [CmdletBinding()]
    param(
        [string]$Title = '',

        [Parameter(Mandatory = $true)]
        [ValidateNotNull()]
        [scriptblock]$Content,

        [ValidateSet('Single', 'Double', 'Rounded', 'Heavy')]
        [string]$BorderStyle = 'Single',

        [string]$Color,

        [ValidateRange(20, 120)]
        [int]$Width = 60
    )

    $Color = Resolve-UIColor -Color $Color -Role Primary
    $borders = @{
        Single  = 0x250C, 0x2510, 0x2514, 0x2518, 0x2500, 0x2502
        Double  = 0x2554, 0x2557, 0x255A, 0x255D, 0x2550, 0x2551
        Rounded = 0x256D, 0x256E, 0x2570, 0x256F, 0x2500, 0x2502
        Heavy   = 0x250F, 0x2513, 0x2517, 0x251B, 0x2501, 0x2503
    }
    $topLeft, $topRight, $bottomLeft, $bottomRight, $horizontal, $vertical = $borders[$BorderStyle] | ForEach-Object { [string][char]$_ }
    $innerWidth = $Width - 4

    Write-HermesHost ''
    if ($Title) {
        $titleText = if ($Title.Length -gt ($Width - 6)) { $Title.Substring(0, $Width - 6) } else { $Title }
        $leftLen = [Math]::Floor(($Width - $titleText.Length - 4) / 2)
        $rightLen = $Width - $titleText.Length - 4 - $leftLen
        Write-HermesHost ('  ' + $topLeft + ($horizontal * $leftLen) + ' ' + $titleText + ' ' + ($horizontal * $rightLen) + $topRight) -ForegroundColor $Color
    }
    else {
        Write-HermesHost ('  ' + $topLeft + ($horizontal * ($Width - 2)) + $topRight) -ForegroundColor $Color
    }

    $contentLines = @(& $Content | ForEach-Object { ([string]$_) -split "`n" })
    if ($contentLines.Count -eq 0) { $contentLines = @('') }
    foreach ($line in $contentLines) {
        $trimmed = Format-ConsoleText -Text (((ConvertTo-ConsoleSafeText -Text $line).TrimEnd()) -replace "`t", '    ') -Width $innerWidth
        Write-HermesHost ('  ' + $vertical + ' ') -NoNewline -ForegroundColor $Color
        Write-HermesHost $trimmed -NoNewline
        Write-HermesHost (' ' * ($innerWidth - (Measure-ConsoleText -Text $trimmed)) + ' ' + $vertical) -ForegroundColor $Color
    }

    Write-HermesHost ('  ' + $bottomLeft + ($horizontal * ($Width - 2)) + $bottomRight) -ForegroundColor $Color
    Write-HermesHost ''
}

function Write-ConsoleBox {
    <#
    .SYNOPSIS
        Displays a message inside an ASCII box.

    .DESCRIPTION
        Draws a "+---+" box around the message. Each line of a multi-line message becomes a
        line in the box. By default the box fits the longest line; with -Width longer lines
        are cut with an ellipsis. ASCII borders render in every console font.

    .PARAMETER Message
        The text to put in the box. Line breaks start new lines.

    .PARAMETER Color
        Console color for the box. Defaults to the theme's Primary color.

    .PARAMETER Width
        Total box width. 0 (the default) sizes the box to the message.

    .PARAMETER ReturnLines
        Return the box lines instead of writing them to the console.

    .EXAMPLE
        Write-ConsoleBox -Message "Backup completed"

        Displays the message in a box sized to fit it.

    .EXAMPLE
        Write-ConsoleBox -Message "Line one`nLine two" -Width 30 -Color Yellow

        Displays a 30-character yellow box with two lines.
    #>
    [CmdletBinding()]
    [OutputType([string[]], [object[]])]
    param(
        [Parameter(Mandatory = $true)]
        [ValidateNotNullOrEmpty()]
        [string]$Message,

        [string]$Color,

        [ValidateRange(0, 500)]
        [int]$Width = 0,

        [switch]$ReturnLines
    )

    $messageLines = @(($Message -replace "`r", '') -split "`n" | ForEach-Object { $_.Trim() })
    $longest = 0
    foreach ($msg in $messageLines) { $longest = [Math]::Max($longest, (Measure-ConsoleText -Text $msg)) }
    $boxWidth = if ($Width -gt 4) { $Width } else { $longest + 4 }
    $inner = $boxWidth - 4
    $border = '+' + ('-' * ($boxWidth - 2)) + '+'

    $lines = [System.Collections.Generic.List[string]]::new()
    $lines.Add($border)
    foreach ($msg in $messageLines) { $lines.Add('| ' + (Format-ConsoleText -Text $msg -Width $inner -Align Left) + ' |') }
    $lines.Add($border)
    $lines = $lines.ToArray()

    if ($ReturnLines) { return $lines }

    $Color = Resolve-UIColor -Color $Color -Role Primary
    Write-HermesHost ''
    foreach ($l in $lines) { Write-HermesHost $l -ForegroundColor $Color }
    Write-HermesHost ''
}

function Write-ConsoleTable {
    <#
    .SYNOPSIS
        Displays objects as a table with aligned columns.

    .DESCRIPTION
        Writes a header row, a line under it and one row per object. Each column reads one property, or the
        segments its Cell script block returns for the row. A column with Width keeps that width; one without it
        is as wide as its longest value or header (up to the MaxColumnWidth of the theme configuration, 80 by
        default), and when the table does not fit in the console window the widest automatic columns are narrowed.
        Longer values are cut with an ellipsis (Fill Cut) or wrapped under themselves (Fill Wrap). Without -Columns,
        one column is created for each property of the first object.

        A column definition (a hashtable or an object) can have:
          Header    the title of the column; it defaults to Property.
          Property  the property that gives the value.
          Width     characters, including the space before the next column. A Bar column includes its space too.
          Align     Left or Right. Columns whose values are all numbers are aligned to the right.
          Map       a hashtable that replaces values by the text to show (Compliant by "OK").
          Colors    a hashtable from value to the color of that cell, so states read as words in color.
          Style     a registered style (Register-ConsoleStyle) that gives the text and the color of each value, also
                    for numbers with thresholds. Map and Colors win over it for the same value.
          Color     the color of every cell of the column: a console color, a theme role, a registered style or
                    "#RRGGBB". The color of a cell (Colors, Style or Cell) wins over it.
          Fill      Cut (the default) or Wrap: a wrapped value continues on the lines below, under itself, and its
                    row takes as many lines as its longest value.
          Bar       $true: the value is a percentage drawn as a bar of Width characters (21 by default), colored by
                    Style or Color. Max is the value of a full bar (100 by default). Show the number in another
                    column of the same property.
          Cell      a script block that receives the row and returns its segments, as Write-ConsoleLine takes them
                    (see New-ConsoleSegment): texts, values with a style, bars. It replaces the value of Property.

        With -ColorMapProperty and -ColorMap, each row is colored according to the value of that property, for
        example green for "Running" and red for "Stopped". The colors of a column and of its cells win over the row.

    .PARAMETER Data
        The objects to display. Accepts pipeline input.

    .PARAMETER Columns
        Column definitions, as described above.

    .PARAMETER Title
        Optional title shown above the table. Alias: Header.

    .PARAMETER ColorMapProperty
        Property whose value selects the row color from -ColorMap.

    .PARAMETER ColorMap
        Hashtable from property value to a color (console color, theme role, registered style or "#RRGGBB"), used with
        -ColorMapProperty.

    .PARAMETER ReturnLines
        Return the lines of the table (header, rule and the lines of the rows, without colors) instead of writing them,
        for panels and layouts.

    .EXAMPLE
        Get-Service | Select-Object -First 5 | Write-ConsoleTable -Columns @(
            @{ Header = "Name"; Property = "Name"; Width = 25 }
            @{ Header = "Status"; Property = "Status"; Width = 10 }
        ) -ColorMapProperty Status -ColorMap @{ Running = "Green"; Stopped = "Red" }

        Displays five services with running ones in green and stopped ones in red.

    .EXAMPLE
        Write-ConsoleTable -Data $results -Columns @(
            @{ Header = 'Rule'; Property = 'Name' }
            @{ Header = 'State'; Property = 'Status'; Map = @{ Compliant = 'OK'; NonCompliant = 'Pending' }; Colors = @{ Compliant = 'Ok'; NonCompliant = 'Alert' } }
        )

        Shows each state as a word in the color of its meaning.

    .EXAMPLE
        Write-ConsoleTable -Data $levels -Columns @(
            @{ Header = 'Level'; Property = 'Name'; Width = 17 }
            @{ Header = 'Coverage'; Property = 'Percent'; Bar = $true; Width = 25; Style = 'Percent' }
            @{ Header = '%'; Property = 'Percent'; Style = 'Percent' }
        )

        The same as one line of Write-ConsoleLine per level, with a bar of 24 characters and the percentage
        after it: @{ Text = $name; Width = 16 }, @{ Bar = $percent; Width = 24; Style = 'Percent' }, @{ Value = $percent; Style = 'Percent' }.

    .EXAMPLE
        Write-ConsoleTable -Data $services -Columns @(
            @{ Header = 'Service'; Property = 'DisplayName'; Width = 30; Fill = 'Wrap' }
            @{ Header = 'State'; Width = 14; Cell = { param($row) New-ConsoleSegment -Value $row.Status -Style State } }
        )

        A row made of segments: the state is a styled segment of its own, and a long service name wraps.

    .EXAMPLE
        Write-ConsoleTable -Data (Get-ChildItem -File | Select-Object Name, Length) -Title "Files"

        Displays the files with one column per property.
    #>
    [CmdletBinding()]
    [OutputType([object[]])]
    param(
        [Parameter(ValueFromPipeline = $true)]
        [AllowNull()]
        [object[]]$Data,

        [object[]]$Columns,

        [Alias('Header')]
        [string]$Title = '',

        [string]$ColorMapProperty = '',

        [hashtable]$ColorMap = @{},

        [switch]$ReturnLines
    )

    begin {
        $rows = [System.Collections.Generic.List[object]]::new()
    }
    process {
        foreach ($item in $Data) { if ($null -ne $item) { $rows.Add($item) } }
    }
    end {
        if ($rows.Count -eq 0) {
            $empty = '  ' + (Get-UIText -Key 'Table.NoData' -Default '(No data to display)')
            if ($ReturnLines) { return @($empty.TrimStart()) }
            Write-HermesHost $empty -ForegroundColor (Resolve-UIColor -Role Muted)
            return
        }

        if (-not $Columns) {
            $Columns = @($rows[0].PSObject.Properties | ForEach-Object { @{ Header = $_.Name; Property = $_.Name } })
        }
        $Columns = @(Resolve-TableColumn -Columns $Columns -Rows $rows)
        $header = -join @(foreach ($col in $Columns) { Format-TableCell -Value $col.Header -Width $col.Width -Align $col.Align })
        $rule = (-join @(foreach ($col in $Columns) { ('-' * ($col.Width - 1)) + ' ' })).TrimEnd()

        if ($ReturnLines) { return Get-TableText -Title $Title -Header $header -Rule $rule -Columns $Columns -RowCount $rows.Count }
        Write-TableBody -Title $Title -Header $header -Rule $rule -Columns $Columns -Rows $rows -ColorMapProperty $ColorMapProperty -ColorMap $ColorMap
    }
}

function Get-TableText {
    <#
    .SYNOPSIS
        The lines of a table without colors: the title, the header, the rule and the lines of every row.
    #>
    [CmdletBinding()]
    [OutputType([string[]])]
    param([string]$Title, [string]$Header, [string]$Rule, [object[]]$Columns, [int]$RowCount)

    $out = [System.Collections.Generic.List[string]]::new()
    if ($Title) { $out.Add($Title) }
    $out.Add($Header.TrimEnd())
    $out.Add($Rule)
    # The check of plain rows is made once per table: a function call per row costs more than the row.
    $plain = @($Columns | Where-Object { -not $_.Plain }).Count -eq 0
    for ($r = 0; $r -lt $RowCount; $r++) {
        if ($plain) {
            $line = [System.Text.StringBuilder]::new()
            foreach ($col in $Columns) { $null = $line.Append($col.Padded[$r]) }
            $out.Add($line.ToString().TrimEnd())
            continue
        }
        $height = Get-TableRowHeight -Columns $Columns -Row $r
        for ($k = 0; $k -lt $height; $k++) {
            $pairs = @(Get-TableRowPiece -Columns $Columns -Row $r -Line $k)
            $out.Add((-join @(foreach ($pair in $pairs) { $pair[0] })).TrimEnd())
        }
    }
    return $out.ToArray()
}

function Test-TableRowPlain {
    <#
    .SYNOPSIS
        True when every cell of a row is one line of text, cut and padded in advance (see Resolve-TableColumn).
    .DESCRIPTION
        With -CheckColors, also true only when no column and no cell of the row has a color of its own: such a row is
        written in its row color, as one piece of text.
    #>
    [CmdletBinding()]
    [OutputType([bool])]
    param([object[]]$Columns, [int]$Row, [switch]$CheckColors)

    foreach ($col in $Columns) {
        if (-not $col.Plain) { return $false }
        if ($CheckColors -and ($col.Color -or $col.CellColors[$Row])) { return $false }
    }
    return $true
}

function Get-TableRowHeight {
    <#
    .SYNOPSIS
        The lines a table row takes: the most lines of any of its cells (one, unless a cell wraps).
    #>
    [CmdletBinding()]
    [OutputType([int])]
    param([object[]]$Columns, [int]$Row)

    $height = 1
    foreach ($col in $Columns) {
        if ($col.Cells -and $col.Cells[$Row].Count -gt $height) { $height = $col.Cells[$Row].Count }
    }
    return $height
}

function Get-TableRowPiece {
    <#
    .SYNOPSIS
        The pairs (text, color) of one line of a table row: each column's line of its cell, padded to the column width.
    .DESCRIPTION
        A pair without a color takes the color of its column, or -DefaultColor (the row color) when the column has none.
    #>
    [CmdletBinding()]
    [OutputType([object[]])]
    param([object[]]$Columns, [int]$Row, [int]$Line, $DefaultColor)

    $pairs = [System.Collections.Generic.List[object]]::new()
    foreach ($col in $Columns) {
        if ($col.Plain) {
            if ($Line -eq 0) {
                $color = if ($col.CellColors[$Row]) { $col.CellColors[$Row] } elseif ($col.Color) { $col.Color } else { $DefaultColor }
                $pairs.Add([object[]]@($col.Padded[$Row], $color))
            }
            else { $pairs.Add([object[]]@((' ' * $col.Width), $null)) }
            continue
        }
        $cellLines = $col.Cells[$Row]
        # An assignment, not an if expression: an expression would unroll a line of one pair into its two texts.
        $content = [object[]]@()
        if ($Line -lt $cellLines.Count) { $content = $cellLines[$Line] }
        foreach ($pair in @(Get-TableCellPiece -Column $col -Content $content)) {
            $color = if ($pair[1]) { $pair[1] } elseif ($col.Color) { $col.Color } else { $DefaultColor }
            $pairs.Add([object[]]@($pair[0], $color))
        }
    }
    return $pairs.ToArray()
}

function Get-TableCellPiece {
    <#
    .SYNOPSIS
        The pairs of one line of a cell, padded so that the cell takes exactly its column width.
    .DESCRIPTION
        The last column of a cell is its separating space: the text is aligned in the room left, and one space ends it.
    #>
    [CmdletBinding()]
    [OutputType([object[]])]
    param($Column, [object[]]$Content)

    $room = $Column.Width - 1
    $used = 0
    foreach ($pair in $Content) { $used += Measure-ConsoleText -Text ([string]$pair[0]) }
    $spare = [Math]::Max(0, $room - $used)
    $out = [System.Collections.Generic.List[object]]::new()
    if ($Column.Align -eq 'Right') {
        if ($spare -gt 0) { $out.Add([object[]]@((' ' * $spare), $null)) }
        foreach ($pair in $Content) { $out.Add($pair) }
        $out.Add([object[]]@(' ', $null))
    }
    else {
        foreach ($pair in $Content) { $out.Add($pair) }
        $out.Add([object[]]@((' ' * ($spare + 1)), $null))
    }
    return $out.ToArray()
}

function Format-TableCell {
    <#
    .SYNOPSIS
        Pads or cuts a value to a column width, keeping one space between columns.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param($Value, [int]$Width, [string]$Align = 'Left')

    if ($Width -lt 2) { $Width = 2 }
    $side = if ($Align -eq 'Right') { 'Right' } else { 'Left' }
    return (Format-ConsoleText -Text ([string]$Value) -Width ($Width - 1) -Align $side) + ' '
}

function Write-TableBody {
    <#
    .SYNOPSIS
        Writes the title, the header, the rule and the rows of a table in the colors of the theme.
    .DESCRIPTION
        Each line of a row is written as one line of colored pieces. A cell's own color comes first, then the color
        of its column, then the row's color from -ColorMap.
    #>
    [CmdletBinding()]
    param(
        [string]$Title,
        [string]$Header,
        [string]$Rule,
        [object[]]$Columns,
        $Rows,
        [string]$ColorMapProperty,
        [hashtable]$ColorMap
    )

    $headerColor = Resolve-UIColor -Role Secondary
    $rowColor = Resolve-UIColor -Role Highlight
    $rowColors = @{}
    foreach ($key in $ColorMap.Keys) { $rowColors[[string]$key] = Resolve-HermesSegmentColor -Color ([string]$ColorMap[$key]) }

    Write-HermesHost ''
    if ($Title) { Write-HermesHost ('  ' + $Title) -ForegroundColor (Resolve-UIColor -Role Primary) }
    Write-HermesHost ('  ' + $Header) -ForegroundColor $headerColor
    Write-HermesHost ('  ' + $Rule) -ForegroundColor (Resolve-UIColor -Role Muted)

    $plain = @($Columns | Where-Object { -not $_.Plain }).Count -eq 0
    for ($r = 0; $r -lt $Rows.Count; $r++) {
        $color = $rowColor
        if ($ColorMapProperty) {
            $key = [string]$Rows[$r].$ColorMapProperty
            if ($rowColors.ContainsKey($key)) { $color = $rowColors[$key] }
        }
        $colored = $false
        if ($plain) { foreach ($col in $Columns) { if ($col.Color -or $col.CellColors[$r]) { $colored = $true; break } } }
        if ($plain -and -not $colored) {
            $line = [System.Text.StringBuilder]::new('  ')
            foreach ($col in $Columns) { $null = $line.Append($col.Padded[$r]) }
            Write-HermesHost $line.ToString() -ForegroundColor $color
            continue
        }
        $height = Get-TableRowHeight -Columns $Columns -Row $r
        for ($k = 0; $k -lt $height; $k++) {
            $pieces = [System.Collections.Generic.List[object]]::new()
            $pieces.Add([object[]]@('  ', $null))
            foreach ($piece in @(Get-TableRowPiece -Columns $Columns -Row $r -Line $k -DefaultColor $color)) { $pieces.Add($piece) }
            # A row in one color is one write, as before; only rows with several colors are written in pieces.
            $text = [System.Text.StringBuilder]::new()
            $common = $null
            $mixed = $false
            foreach ($piece in $pieces) {
                $null = $text.Append($piece[0])
                if ($piece[1]) {
                    if ($null -eq $common) { $common = $piece[1] } elseif ($common -ne $piece[1]) { $mixed = $true }
                }
            }
            if ($mixed) { Write-HermesSegment -Segments $pieces.ToArray() }
            elseif ($common) { Write-HermesHost $text.ToString() -ForegroundColor $common }
            else { Write-HermesHost $text.ToString() }
        }
    }
    Write-HermesHost ''
}

function Resolve-TableColumn {
    <#
    .SYNOPSIS
        Completes the column definitions of Write-ConsoleTable: widths, alignment, and the lines of every cell.
    .DESCRIPTION
        Columns without Width get the length of their longest value or header plus one (at most the theme's
        MaxColumnWidth); a Bar column without Width is 21 wide, and a Cell column is as wide as its longest cell.
        If the table is wider than the console window, the widest automatic columns are narrowed, down to 6
        characters. Columns without Align are aligned right when every value is a number. Last, the cells are laid
        out: each cell has one line per line of text, each as wide as its column.
    #>
    [CmdletBinding()]
    [OutputType([pscustomobject[]], [object[]])]
    param(
        [Parameter(Mandatory = $true)][object[]]$Columns,
        [Parameter(Mandatory = $true)][object[]]$Rows
    )

    $maxWidth = 80
    $configured = Get-UIConfig -Section 'UILibrary.Components.Table.MaxColumnWidth' -WarningAction SilentlyContinue
    if ($configured -as [int]) { $maxWidth = [int]$configured }
    $numeric = [System.Collections.Generic.HashSet[type]]::new([type[]]@([byte], [sbyte], [int16], [uint16], [int], [uint32], [long], [uint64], [single], [double], [decimal]))

    # Pass 1: what each column shows in each row (its text, its segments, or its number), and the width it needs.
    $specs = [System.Collections.Generic.List[object]]::new()
    foreach ($col in $Columns) {
        $property = Get-ColumnValue $col 'Property'
        $header = Get-ColumnValue $col 'Header'
        if ($null -eq $header) { $header = $property }
        $cell = Get-ColumnValue $col 'Cell'
        $bar = [bool](Get-ColumnValue $col 'Bar')
        $map = Get-ColumnValue $col 'Map'
        $colors = Get-ColumnValue $col 'Colors'
        $styleName = Get-ColumnValue $col 'Style'
        $style = if ($styleName) { Get-HermesStyle -Name $styleName } else { $null }
        $fill = [string](Get-ColumnValue $col 'Fill')
        if ($fill -and $fill -notin 'Cut', 'Wrap') { throw [System.ArgumentException]::new("Fill of a table column must be Cut or Wrap, not '$fill'.") }
        $max = [double](Get-ColumnValue $col 'Max')
        if ($max -le 0) { $max = 100 }

        $texts = [string[]]::new($Rows.Count)
        $segments = [object[]]::new($Rows.Count)
        $values = [object[]]::new($Rows.Count)
        $cellColors = [string[]]::new($Rows.Count)
        $longest = Measure-ConsoleText -Text ([string]$header)
        $allNumbers = $true
        $present = 0
        $wide = $false
        $padded = [string[]]::new($Rows.Count)
        for ($r = 0; $r -lt $Rows.Count; $r++) {
            $value = $null
            if ($property) { $value = $Rows[$r].$property }
            $values[$r] = $value
            if ($null -ne $value) { $present++; if (-not $numeric.Contains($value.GetType())) { $allNumbers = $false } }
            $key = [string]$value
            if ($cell) {
                $segments[$r] = @(& $cell $Rows[$r])
                $cellWidth = Get-SegmentsTextWidth -Segments $segments[$r]
                if ($cellWidth -gt $longest) { $longest = $cellWidth }
                continue
            }
            if ($bar) {
                if ($style) { $cellColors[$r] = (Resolve-HermesStyleValue -Style $style -Value $value)[1] }
                if ($colors -and $colors.Contains($key)) { $cellColors[$r] = Resolve-HermesSegmentColor -Color ([string]$colors[$key]) }
                continue
            }
            $text = if ($map -and $map.Contains($key)) { [string]$map[$key] } else { $key }
            if ($style) {
                $resolved = Resolve-HermesStyleValue -Style $style -Value $value
                if (-not ($map -and $map.Contains($key))) { $text = [string]$resolved[0] }
                $cellColors[$r] = $resolved[1]
            }
            if ($colors -and $colors.Contains($key)) { $cellColors[$r] = Resolve-HermesSegmentColor -Color ([string]$colors[$key]) }
            if ($script:HermesControlRegex.IsMatch($text)) { $text = ConvertTo-ConsoleSafeText -Text $text }
            $text = $text.Replace("`n", ' ').Replace("`t", ' ')
            $texts[$r] = $text
            # Measured only when it has wide characters: measuring every cell costs more than the rest of the table.
            $textWidth = $text.Length
            if ($script:HermesWideRegex.IsMatch($text)) { $wide = $true; $textWidth = Measure-ConsoleText -Text $text }
            if ($textWidth -gt $longest) { $longest = $textWidth }
        }
        if (($map -or ($style -and $style.Map.Count)) -or $bar -or $cell) { $allNumbers = $false }

        $width = Get-ColumnValue $col 'Width'
        $auto = -not ($width -as [int])
        if ($auto) { $width = if ($bar) { 21 } else { [Math]::Min([Math]::Max([int]$longest + 1, 4), $maxWidth) } }
        if ([int]$width -lt 2) { $width = 2 }
        $align = Get-ColumnValue $col 'Align'
        if (-not $align) { $align = if ($present -and $allNumbers) { 'Right' } else { 'Left' } }

        $specs.Add([pscustomobject]@{
                Header = $header; Property = $property; Width = [int]$width; Align = $align; Auto = $auto
                Color = (Resolve-HermesSegmentColor -Color ([string](Get-ColumnValue $col 'Color')))
                Fill = $(if ($fill) { $fill } else { 'Cut' }); Bar = $bar; Max = $max; Cell = $cell; Style = $style
                Texts = $texts; Segments = $segments; Values = $values; CellColors = $cellColors; Cells = $null
                Plain = ((-not $cell) -and (-not $bar) -and ($fill -ne 'Wrap') -and (-not $wide)); Padded = $padded
            })
    }

    # Fit the console window: two spaces of indent, and the last column needs no trailing space.
    # The widest automatic column loses one character at a time, down to 6.
    $available = (Get-ConsoleWidth) - 3
    if ($available -gt 0) {
        $total = 0
        foreach ($spec in $specs) { $total += $spec.Width }
        while ($total -gt $available) {
            $widest = $null
            foreach ($spec in $specs) { if ($spec.Auto -and $spec.Width -gt 6 -and ($null -eq $widest -or $spec.Width -gt $widest.Width)) { $widest = $spec } }
            if ($null -eq $widest) { break }
            $widest.Width--
            $total--
        }
    }

    # Pass 2: the lines of every cell, each as wide as its column (one space of the column is the separator).
    foreach ($spec in $specs) {
        $room = $spec.Width - 1
        $cells = [object[]]::new($Rows.Count)
        for ($r = 0; $r -lt $Rows.Count; $r++) {
            if ($spec.Plain) {
                # One line of text, cut and padded here, so that the render writes it without building pairs.
                $text = $spec.Texts[$r]
                if ($text.Length -gt $room) { $text = $text.Substring(0, [Math]::Max(0, $room - 1)) + [string][char]0x2026 }
                $spec.Padded[$r] = if ($spec.Align -eq 'Right') { $text.PadLeft($room) + ' ' } else { $text.PadRight($spec.Width) }
                continue
            }
            $lines = [System.Collections.Generic.List[object]]::new()
            if ($spec.Cell) {
                # Assigned, then indexed: the lines of the function are read as the module reads them elsewhere.
                $cellLines = ConvertTo-HermesLine -Segments $spec.Segments[$r] -Width $room -Indent 0 -Separator '' -CutLast
                for ($k = 0; $k -lt @($cellLines).Count; $k++) { $lines.Add((Limit-TableLine -Line $cellLines[$k] -Width $room)) }
            }
            elseif ($spec.Bar) {
                $number = if ($null -eq $spec.Values[$r]) { $null } else { $spec.Values[$r] -as [double] }
                $ratio = if ($null -eq $number) { 0 } else { [Math]::Min([Math]::Max($number, 0), $spec.Max) / $spec.Max }
                $filled = [int][Math]::Round($room * $ratio)
                $pieces = [System.Collections.Generic.List[object]]::new()
                if ($filled -gt 0) { $pieces.Add([object[]]@((([string][char]0x2588) * $filled), $spec.CellColors[$r])) }
                if ($room -gt $filled) { $pieces.Add([object[]]@((([string][char]0x2591) * ($room - $filled)), (Resolve-UIColor -Role Muted))) }
                $lines.Add($pieces.ToArray())
            }
            elseif ($spec.Fill -eq 'Wrap') {
                $source = [System.Collections.Generic.List[object]]::new()
                $source.Add([object[]]@($spec.Texts[$r], $spec.CellColors[$r]))
                $wrappedLines = Split-ConsoleTextLine -Segments $source -Width $room -Indent 0
                for ($k = 0; $k -lt @($wrappedLines).Count; $k++) { $lines.Add([object[]]@($wrappedLines[$k])) }
            }
            else {
                $text = $spec.Texts[$r]
                if ((Measure-ConsoleText -Text $text) -gt $room) {
                    $text = if ($script:HermesWideRegex.IsMatch($text)) { Format-ConsoleText -Text $text -Width $room -Align Left } else { $text.Substring(0, [Math]::Max(0, $room - 1)) + [string][char]0x2026 }
                }
                $line = [System.Collections.Generic.List[object]]::new()
                $line.Add([object[]]@($text, $spec.CellColors[$r]))
                $lines.Add($line.ToArray())
            }
            $cells[$r] = $lines.ToArray()
        }
        # Not an if expression: it would unroll the rows of the cells into their lines.
        $spec.Cells = $null
        if (-not $spec.Plain) { $spec.Cells = $cells }
    }
    return $specs.ToArray()
}

function Get-SegmentsTextWidth {
    <#
    .SYNOPSIS
        The width of segments laid side by side without a separator: a segment with a Width or a Bar takes that width,
        any other takes the width of its text.
    #>
    [CmdletBinding()]
    [OutputType([int])]
    param([object[]]$Segments)

    $total = 0
    foreach ($segment in @($Segments)) {
        if ($null -eq $segment) { continue }
        $s = ConvertTo-HermesSegment -Segment $segment
        $total += if ($null -ne $s.Bar -or $s.Width -gt 0) { [Math]::Max($s.Width, 0) } else { Measure-ConsoleText -Text $s.Text }
    }
    return $total
}

function Limit-TableLine {
    <#
    .SYNOPSIS
        The pairs of a cell line cut to a width: the pair that does not fit is cut with an ellipsis, and the rest is dropped.
    #>
    [CmdletBinding()]
    [OutputType([object[]])]
    param([object[]]$Line, [int]$Width)

    $out = [System.Collections.Generic.List[object]]::new()
    $used = 0
    foreach ($pair in @($Line)) {
        $text = [string]$pair[0]
        $textWidth = Measure-ConsoleText -Text $text
        if ($used + $textWidth -le $Width) {
            $out.Add([object[]]@($text, $pair[1]))
            $used += $textWidth
            continue
        }
        $room = $Width - $used
        if ($room -gt 0) {
            $cut = Format-ConsoleText -Text $text -Width $room -Align Left
            if ($cut) { $out.Add([object[]]@($cut, $pair[1])) }
        }
        break
    }
    return , $out.ToArray()
}

function Get-ColumnValue {
    <#
    .SYNOPSIS
        Reads a setting from a column definition given as a hashtable or as an object.
    #>
    [CmdletBinding()]
    param($Column, [string]$Name)

    if ($Column -is [System.Collections.IDictionary]) { return $Column[$Name] }
    $property = $Column.PSObject.Properties[$Name]
    if ($property) { return $property.Value }
    return $null
}
