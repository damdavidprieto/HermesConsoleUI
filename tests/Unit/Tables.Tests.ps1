# Write-ConsoleTable columns (3.2.0): a value that wraps or is cut, percentage bars, a column or a cell with its own
# color, and rows made of segments (a Cell script block), on the same segments as Write-ConsoleLine.

BeforeAll {
    $script:savedNoColorAll = $env:NO_COLOR
    $env:NO_COLOR = $null
    Get-Module HermesConsoleUI | Remove-Module -Force
    Import-Module (Join-Path $PSScriptRoot '../../HermesConsoleUI.psd1') -Force
    Set-UILocale -Locale 'en-US' -Confirm:$false

    function Start-HandlerCapture {
        $script:captured = [System.Collections.Generic.List[string]]::new()
        $script:pieces = [System.Collections.Generic.List[object]]::new()
        $script:pending = ''
        Register-ConsoleOutputHandler -Quiet -Confirm:$false {
            param($Text, $NoNewline, $Color)
            if ($Text) { $script:pieces.Add([pscustomobject]@{ Text = $Text; Color = $Color }) }
            $script:pending += $Text
            if (-not $NoNewline) { $script:captured.Add($script:pending); $script:pending = '' }
        }
    }

    function Get-PieceColor {
        param([string]$Text)
        return ($script:pieces | Where-Object { $_.Text.Contains($Text) } | Select-Object -First 1).Color
    }

    # The rows of a table returned as lines: without the title, the header and the rule.
    function Get-TableRows {
        param([string[]]$Lines)
        return , @($Lines | Select-Object -Skip 2)
    }

    $script:full = [string][char]0x2588
    $script:empty = [string][char]0x2591
    $script:ellipsis = [string][char]0x2026
}

AfterAll {
    Unregister-ConsoleOutputHandler -Confirm:$false
    Unregister-ConsoleStyle -Name 'Gauge' -Confirm:$false
    $env:NO_COLOR = $script:savedNoColorAll
    Get-Module HermesConsoleUI | Remove-Module -Force
}

Describe 'Write-ConsoleTable columns' -Tag 'CrossPlatform' {
    BeforeEach {
        Set-ConsoleLayout -Reset -MaxWidth 70 -DefaultWidth 70 -Confirm:$false
        Start-HandlerCapture
    }
    AfterEach {
        Unregister-ConsoleOutputHandler -Confirm:$false
        Set-ConsoleLayout -Reset -Confirm:$false
    }

    It 'wraps a value with Fill Wrap under itself, and the other cells of the row stay on its first line' {
        $lines = Write-ConsoleTable -Data ([pscustomobject]@{ Name = 'one two three four five six'; Id = 7 }) -Columns @(
            @{ Header = 'Name'; Property = 'Name'; Width = 12; Fill = 'Wrap' }
            @{ Header = 'Id'; Property = 'Id'; Width = 5 }
        ) -ReturnLines
        $rows = Get-TableRows $lines
        $rows.Count | Should -Be 3
        $rows[0] | Should -Match '^one two\s+7$'
        $rows[1] | Should -Be 'three four'
        $rows[2] | Should -Be 'five six'
    }

    It 'cuts a value that does not fit with an ellipsis, by default' {
        $lines = Write-ConsoleTable -Data ([pscustomobject]@{ Name = 'a very long name indeed' }) -Columns @(
            @{ Header = 'Name'; Property = 'Name'; Width = 8 }
        ) -ReturnLines
        (Get-TableRows $lines)[0] | Should -Be ('a very' + $script:ellipsis)
    }

    It 'a Bar column draws the value as a bar of its width, filled as far as the percentage' {
        $data = @(
            [pscustomobject]@{ P = 0 }
            [pscustomobject]@{ P = 50 }
            [pscustomobject]@{ P = 100 }
        )
        $lines = Write-ConsoleTable -Data $data -Columns @(
            @{ Header = 'Bar'; Property = 'P'; Bar = $true; Width = 12 }
        ) -ReturnLines
        $rows = Get-TableRows $lines
        $rows[0] | Should -Be ($script:empty * 11)
        $rows[1] | Should -Be (($script:full * 6) + ($script:empty * 5))
        $rows[2] | Should -Be ($script:full * 11)
    }

    It 'a Bar without a Width is 21 wide, and an automatic Cell column is as wide as its longest cell' {
        $lines = Write-ConsoleTable -Data ([pscustomobject]@{ P = 40 }) -Columns @(
            @{ Header = 'Bar'; Property = 'P'; Bar = $true }
        ) -ReturnLines
        @($lines)[1] | Should -Be ('-' * 20)
    }

    It 'colors each bar by its style, and the empty part in the muted color' {
        Register-ConsoleStyle -Name 'Gauge' -Thresholds @{ 0 = 'Alert'; 70 = 'Warning'; 100 = 'Ok' } -Format '{0} %' -Confirm:$false
        $data = @(
            [pscustomobject]@{ P = 10 }
            [pscustomobject]@{ P = 100 }
        )
        Write-ConsoleTable -Data $data -Columns @(
            @{ Header = 'Bar'; Property = 'P'; Bar = $true; Width = 12; Style = 'Gauge' }
        ) | Out-Null
        $bars = @($script:pieces | Where-Object { $_.Text.Contains($script:full) })
        $bars[0].Color | Should -Be (Get-UIColor -ColorType Error)
        $bars[1].Color | Should -Be (Get-UIColor -ColorType Success)
        ($script:pieces | Where-Object { $_.Text.Contains($script:empty) } | Select-Object -First 1).Color | Should -Be (Get-UIColor -ColorType Muted)
    }

    It 'a row made of segments: a Cell script block returns the segments of each cell' {
        $data = @(
            [pscustomobject]@{ Name = 'svc-a'; State = 'Running' }
            [pscustomobject]@{ Name = 'svc-b'; State = 'Stopped' }
        )
        $lines = Write-ConsoleTable -Data $data -Columns @(
            @{ Header = 'Service'; Property = 'Name'; Width = 10 }
            @{ Header = 'State'; Width = 12; Cell = { param($row) New-ConsoleSegment -Value $row.State -Style 'Ok' } }
        ) -ReturnLines
        $rows = Get-TableRows $lines
        $rows[0] | Should -Match '^svc-a\s+Running$'
        $rows[1] | Should -Match '^svc-b\s+Stopped$'
        Write-ConsoleTable -Data $data -Columns @(
            @{ Header = 'Service'; Property = 'Name'; Width = 10 }
            @{ Header = 'State'; Width = 12; Cell = { param($row) New-ConsoleSegment -Value $row.State -Style 'Ok' } }
        ) | Out-Null
        Get-PieceColor 'Running' | Should -Be (Get-UIColor -ColorType Success)
    }

    It 'a Cell can hold several segments, such as a bar and a text, laid side by side' {
        $lines = Write-ConsoleTable -Data ([pscustomobject]@{ P = 100 }) -Columns @(
            @{ Header = 'Usage'; Width = 14; Cell = { param($row) @((New-ConsoleSegment -Bar $row.P -Width 8), (New-ConsoleSegment -Text "$($row.P) %")) } }
        ) -ReturnLines
        (Get-TableRows $lines)[0] | Should -Be (($script:full * 8) + '100 %')
    }

    It 'a segment too long for its cell is cut with an ellipsis' {
        $lines = Write-ConsoleTable -Data ([pscustomobject]@{ Name = 'x' }) -Columns @(
            @{ Header = 'Cell'; Width = 6; Cell = { param($row) New-ConsoleSegment -Text 'abcdefghijkl' } }
        ) -ReturnLines
        (Get-TableRows $lines)[0] | Should -Be ('abcd' + $script:ellipsis)
    }

    It 'a column Color is the color of its cells, and a cell color wins over it' {
        $data = @(
            [pscustomobject]@{ Id = 1; Status = 'Up' }
            [pscustomobject]@{ Id = 2; Status = 'Down' }
        )
        Write-ConsoleTable -Data $data -Columns @(
            @{ Header = 'Id'; Property = 'Id'; Width = 5; Color = 'DarkCyan' }
            @{ Header = 'Status'; Property = 'Status'; Width = 8; Colors = @{ Down = 'Alert' } }
        ) | Out-Null
        Get-PieceColor '1' | Should -Be 'DarkCyan'
        Get-PieceColor 'Down' | Should -Be (Get-UIColor -ColorType Error)
    }

    It 'the color of a column wins over the color of the row from -ColorMap' {
        $data = @([pscustomobject]@{ Name = 'svc'; Status = 'Down' })
        Write-ConsoleTable -Data $data -Columns @(
            @{ Header = 'Name'; Property = 'Name'; Width = 8; Color = 'DarkCyan' }
            @{ Header = 'Status'; Property = 'Status'; Width = 8 }
        ) -ColorMapProperty Status -ColorMap @{ Down = 'Alert' } | Out-Null
        Get-PieceColor 'svc' | Should -Be 'DarkCyan'
        Get-PieceColor 'Down' | Should -Be (Get-UIColor -ColorType Error)
    }

    It 'a row in one color is written in one call, as before' {
        Write-ConsoleTable -Data ([pscustomobject]@{ Name = 'plain' }) -Columns @(
            @{ Header = 'Name'; Property = 'Name'; Width = 8 }
        ) | Out-Null
        ($script:captured | Where-Object { $_ -match '^\s+plain\s*$' }).Count | Should -Be 1
    }

    It 'refuses a Fill that is neither Cut nor Wrap' {
        { Write-ConsoleTable -Data ([pscustomobject]@{ Name = 'x' }) -Columns @(@{ Property = 'Name'; Fill = 'Both' }) -ReturnLines } |
            Should -Throw '*must be Cut or Wrap*'
    }
}
