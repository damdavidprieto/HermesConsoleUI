# Colors by meaning (3.2.0): the built-in styles, every color parameter accepting a style or a role, redefining a
# style, and segments written with New-ConsoleSegment instead of arrays (the array trap).

BeforeAll {
    $script:savedNoColorAll = $env:NO_COLOR
    $env:NO_COLOR = $null
    Get-Module HermesConsoleUI | Remove-Module -Force
    Import-Module (Join-Path $PSScriptRoot '../../HermesConsoleUI.psd1') -Force
    Set-UILocale -Locale 'en-US' -Confirm:$false

    # Collects what an output handler receives: complete lines, and the pieces with their colors.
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

    # The color the handler received for the first piece that contains the text.
    function Get-PieceColor {
        param([string]$Text)
        return ($script:pieces | Where-Object { $_.Text.Contains($Text) } | Select-Object -First 1).Color
    }
}

AfterAll {
    Unregister-ConsoleOutputHandler -Confirm:$false
    Set-ConsoleTheme -ThemeName 'Default' -Confirm:$false
    $env:NO_COLOR = $script:savedNoColorAll
    Get-Module HermesConsoleUI | Remove-Module -Force
}

Describe 'Built-in styles of meaning' -Tag 'CrossPlatform' {
    AfterEach {
        # A redefinition made by a test must not outlive it.
        Register-ConsoleStyle -Name 'Alert' -Default 'Error' -Confirm:$false
        Register-ConsoleStyle -Name 'Ok' -Default 'Success' -Confirm:$false
    }

    It 'registers Ok, Info, Warning, Alert and Muted from the start' {
        $names = Get-ConsoleStyle
        foreach ($name in 'Ok', 'Info', 'Warning', 'Alert', 'Muted') { $names | Should -Contain $name }
    }

    It 'gives each one the color of its theme role' {
        (Get-ConsoleStyle -Name Ok -Value 'x').Color | Should -Be (Get-UIColor -ColorType Success)
        (Get-ConsoleStyle -Name Info -Value 'x').Color | Should -Be (Get-UIColor -ColorType Info)
        (Get-ConsoleStyle -Name Warning -Value 'x').Color | Should -Be (Get-UIColor -ColorType Warning)
        (Get-ConsoleStyle -Name Alert -Value 'x').Color | Should -Be (Get-UIColor -ColorType Error)
        (Get-ConsoleStyle -Name Muted -Value 'x').Color | Should -Be (Get-UIColor -ColorType Muted)
    }

    It 'follows the active theme, because the color is a role' {
        Set-ConsoleTheme -ThemeName 'Cyberpunk' -Confirm:$false
        try { (Get-ConsoleStyle -Name Muted -Value 'x').Color | Should -Be 'DarkGray' }
        finally { Set-ConsoleTheme -ThemeName 'Default' -Confirm:$false }
        (Get-ConsoleStyle -Name Muted -Value 'x').Color | Should -Be 'Gray'
    }

    It 'takes a redefinition with Register-ConsoleStyle, and the new color is used by name' {
        Start-HandlerCapture
        Register-ConsoleStyle -Name 'Alert' -Default 'Magenta' -Confirm:$false
        Write-ConsoleLine @(New-ConsoleSegment -Text 'boom' -Color 'Alert')
        Get-PieceColor 'boom' | Should -Be 'Magenta'
        Unregister-ConsoleOutputHandler -Confirm:$false
    }
}

Describe 'Every color parameter accepts a style or a role' -Tag 'CrossPlatform' {
    BeforeEach { Start-HandlerCapture }
    AfterEach { Unregister-ConsoleOutputHandler -Confirm:$false }

    It 'a segment takes a style name as its color, and a style as its style' {
        Write-ConsoleLine @((New-ConsoleSegment -Text 'by color' -Color 'Ok'), (New-ConsoleSegment -Value 'x' -Style 'Alert'))
        Get-PieceColor 'by color' | Should -Be (Get-UIColor -ColorType Success)
        Get-PieceColor 'x' | Should -Be (Get-UIColor -ColorType Error)
    }

    It 'Write-ConsoleText takes a style in -Color, in -PrefixColor and in a mark' {
        Write-ConsoleText -Plain -Color 'Muted' 'plain muted'
        Get-PieceColor 'plain muted' | Should -Be (Get-UIColor -ColorType Muted)
        Write-ConsoleText -Plain -Prefix 'pre ' -PrefixColor 'Alert' 'after'
        Get-PieceColor 'pre ' | Should -Be (Get-UIColor -ColorType Error)
        Write-ConsoleText 'a {Ok}good{/} and {Warning}careful{/} and {Gray}gray{/}'
        Get-PieceColor 'good' | Should -Be (Get-UIColor -ColorType Success)
        Get-PieceColor 'careful' | Should -Be (Get-UIColor -ColorType Warning)
        Get-PieceColor 'gray' | Should -Be 'Gray'
    }

    It 'Write-ConsoleText keeps a mark that is not a color as text' {
        Write-ConsoleText 'not {a color} here'
        $script:captured[-1] | Should -Be 'not {a color} here'
    }

    It 'a menu option takes a style in its mark' {
        Show-ConsoleMenu -Title 'Menu' -Options '{Alert}Delete everything', 'Keep' -NoClear | Out-Null
        Get-PieceColor 'Delete everything' | Should -Be (Get-UIColor -ColorType Error)
    }

    It 'a read menu takes a style as the color of an option' {
        Invoke-ConsoleSimulation -NonInteractive -Answers 'a' {
            Read-ConsoleMenu -Title 'Menu' -Items ([ordered]@{ a = @{ Label = 'Audit'; Color = 'Alert' }; b = 'Keep' }) | Out-Null
        }
        Get-PieceColor 'Audit' | Should -Be (Get-UIColor -ColorType Error)
    }

    It 'a table takes a style in a column color, in Colors and in the row color map' {
        $data = @([pscustomobject]@{ Name = 'svc-a'; State = 'Running' }, [pscustomobject]@{ Name = 'svc-b'; State = 'Stopped' })
        Write-ConsoleTable -Data $data -Columns @(
            @{ Header = 'Name'; Property = 'Name'; Color = 'Muted' }
            @{ Header = 'State'; Property = 'State'; Colors = @{ Running = 'Ok' } }
        ) -ColorMapProperty State -ColorMap @{ Stopped = 'Alert' }
        Get-PieceColor 'svc-a' | Should -Be (Get-UIColor -ColorType Muted)
        Get-PieceColor 'Running' | Should -Be (Get-UIColor -ColorType Success)
        Get-PieceColor 'Stopped' | Should -Be (Get-UIColor -ColorType Error)
    }

    It 'a sparkline takes a style in its color parameter' {
        Write-ConsoleSparkline -Data 1, 2, 3 -Color 'Info' | Out-Null
        ($script:pieces | Where-Object { $_.Text.Trim() } | Select-Object -First 1).Color | Should -Be (Get-UIColor -ColorType Info)
    }

    It 'a name that is neither a color, a role nor a style fails where it is given' {
        { Write-ConsoleText -Plain -Color 'Chartreuse' 'x' } | Should -Throw '*is not a console color, a theme role, a registered style or #RRGGBB*'
        { Write-ConsoleLine @(@{ Text = 'x'; Color = 'Chartreuse' }) } | Should -Throw '*not a console color*'
    }

    It 'a style without a color cannot be used as a color' {
        Register-ConsoleStyle -Name 'OnlyValues' -Map @{ a = 'A' } -Confirm:$false
        { Write-ConsoleLine @(@{ Text = 'x'; Color = 'OnlyValues' }) } | Should -Throw '*has no color of its own*'
        Unregister-ConsoleStyle -Name 'OnlyValues' -Confirm:$false
    }

    It 'a threshold that names a style follows the redefinition of that style, as a color does' {
        Register-ConsoleStyle -Name 'Warning' -Default 'Magenta' -Confirm:$false
        try {
            Register-ConsoleStyle -Name 'Gauge2' -Thresholds @{ 0 = 'Alert'; 70 = 'Warning' } -Confirm:$false
            (Get-ConsoleStyle -Name Gauge2 -Value 80).Color | Should -Be 'Magenta'
            (Get-ConsoleStyle -Name Warning -Value 'x').Color | Should -Be 'Magenta'
        }
        finally {
            Register-ConsoleStyle -Name 'Warning' -Default 'Warning' -Confirm:$false
            Unregister-ConsoleStyle -Name 'Gauge2' -Confirm:$false
        }
        (Get-ConsoleStyle -Name Warning -Value 'x').Color | Should -Be (Get-UIColor -ColorType Warning)
    }

    It 'a style can name another style for its thresholds, and a cycle of styles is an error' {
        Register-ConsoleStyle -Name 'Gauge' -Thresholds @{ 0 = 'Alert'; 70 = 'Warning'; 100 = 'Ok' } -Format '{0} %' -Confirm:$false
        (Get-ConsoleStyle -Name Gauge -Value 30).Color | Should -Be (Get-UIColor -ColorType Error)
        (Get-ConsoleStyle -Name Gauge -Value 100).Color | Should -Be (Get-UIColor -ColorType Success)
        Register-ConsoleStyle -Name 'Loop1' -Default 'Ok' -Confirm:$false
        Register-ConsoleStyle -Name 'Loop1' -Default 'Loop1' -Confirm:$false
        { Get-ConsoleStyle -Name Loop1 -Value 'x' } | Should -Throw '*refers to itself*'
        Unregister-ConsoleStyle -Name 'Loop1' -Confirm:$false
        Unregister-ConsoleStyle -Name 'Gauge' -Confirm:$false
    }
}

Describe 'New-ConsoleSegment and the array trap' -Tag 'CrossPlatform' {
    BeforeEach { Set-ConsoleLayout -Reset -MaxWidth 60 -DefaultWidth 60 -Confirm:$false }
    AfterEach { Set-ConsoleLayout -Reset -Confirm:$false }

    It 'refuses array segments that PowerShell merged into one list, and says how to write them' {
        {
            Write-ConsoleLine @(
                @('Disk', 'Red')
                @('Free', 'Green')
            ) -ReturnLines
        } | Should -Throw '*array segments were probably merged*'
    }

    It 'refuses a single array segment written inside @( ) the same way' {
        { Write-ConsoleLine @(@('Disk', 'Red')) -ReturnLines } | Should -Throw '*probably merged*'
    }

    It 'accepts each array segment with a comma in front, one array on each line' {
        $lines = Write-ConsoleLine @(
            ,@('Disk', 'Red')
            ,@('Free', 'Green')
        ) -ReturnLines
        @($lines)[0] | Should -Be '  Disk Free'
    }

    It 'refuses the comma form written on one line, where the first array is wrapped instead of separated' {
        { Write-ConsoleLine @( ,@('Disk', 'Red') ,@('Free', 'Green') ) -ReturnLines } | Should -Throw '*whose text is another array*'
    }

    It 'writes the same line with New-ConsoleSegment, and no comma is needed' {
        $lines = Write-ConsoleLine @(
            New-ConsoleSegment -Text 'Disk' -Color Red
            New-ConsoleSegment -Text 'Free' -Color Green
        ) -ReturnLines
        @($lines)[0] | Should -Be '  Disk Free'
    }

    It 'takes hashtables with a color name as text, which are never merged' {
        $lines = Write-ConsoleLine @(@{ Text = 'Red' }, @{ Text = 'Green' }) -ReturnLines
        @($lines)[0] | Should -Be '  Red Green'
    }

    It 'returns a hashtable with only the settings given' {
        $segment = New-ConsoleSegment -Text 'a' -Width 4
        $segment | Should -BeOfType ([hashtable])
        @($segment.Keys | Sort-Object) | Should -Be @('Text', 'Width')
        $segment.Width | Should -Be 4
    }

    It 'checks its values as a segment would' {
        { New-ConsoleSegment -Text 'a' -Fill Both } | Should -Throw
        { New-ConsoleSegment -Text 'a' -Align Center } | Should -Throw
        { New-ConsoleSegment -Text 'a' -Width -1 } | Should -Throw
    }

    It 'a segment made under a condition is $null when false, and is skipped' {
        $lines = Write-ConsoleLine @(
            New-ConsoleSegment -Text 'first'
            $(if ($false) { New-ConsoleSegment -Text 'risk' -Color Alert })
            New-ConsoleSegment -Text 'last'
        ) -ReturnLines
        @($lines)[0] | Should -Be '  first last'
    }

    It 'writes a label, a bar and a value, as the line of the guide' {
        $lines = Write-ConsoleLine @(
            New-ConsoleSegment -Text 'L2' -Width 4
            New-ConsoleSegment -Bar 50 -Width 10 -Style 'Ok'
            New-ConsoleSegment -Value 50
        ) -ReturnLines
        @($lines)[0] | Should -Match '^  L2   '
        ([regex]::Matches(@($lines)[0], [string][char]0x2588).Count) | Should -Be 5
    }

    It 'Write-ConsoleGrid and Write-ConsoleKeyValue take segments made with New-ConsoleSegment' {
        $grid = Write-ConsoleGrid -ColumnWidth 12 -ReturnLines @(
            , @((New-ConsoleSegment -Text 'one' -Width 6), (New-ConsoleSegment -Text 'x' -Color Ok))
        )
        @($grid)[0] | Should -Match '^  one +x'
        $keys = Write-ConsoleKeyValue -ReturnLines ([ordered]@{ State = (New-ConsoleSegment -Value 'Stopped' -Style 'Alert'); Name = 'svc' })
        @($keys)[0] | Should -Match 'State'
        @($keys)[0] | Should -Match 'Stopped'
    }
}
