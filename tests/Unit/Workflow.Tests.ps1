# Invoke-ConsoleWorkflow, and Read-ConsolePassword with -MinLength and -Repeat (3.1.0).

BeforeAll {
    $script:savedNoColorAll = $env:NO_COLOR
    $env:NO_COLOR = $null
    Get-Module HermesConsoleUI | Remove-Module -Force
    Import-Module (Join-Path $PSScriptRoot '../../HermesConsoleUI.psd1') -Force
    Set-UILocale -Locale 'en-US' -Confirm:$false

    function Start-HandlerCapture {
        $script:captured = [System.Collections.Generic.List[string]]::new()
        $script:pending = ''
        Register-ConsoleOutputHandler -Quiet -Confirm:$false {
            param($Text, $NoNewline, $Color)
            $script:pending += $Text
            if (-not $NoNewline) { $script:captured.Add($script:pending); $script:pending = '' }
        }
    }
    function Get-Screen { return ($script:captured -join "`n") }
}

AfterAll {
    Disable-ConsoleSimulation -Confirm:$false
    Unregister-ConsoleOutputHandler -Confirm:$false
    $env:NO_COLOR = $script:savedNoColorAll
    Get-Module HermesConsoleUI | Remove-Module -Force
}

Describe 'Invoke-ConsoleWorkflow' -Tag 'CrossPlatform' {
    BeforeEach { Start-HandlerCapture }
    AfterEach { Unregister-ConsoleOutputHandler -Confirm:$false }

    It 'lists the steps, explains and runs each one, and passes the context along' {
        $result = Invoke-ConsoleWorkflow -Title 'Make it' -Intro 'Two quick steps.' -Steps @(
            @{ Name = 'First'; Explain = 'Does the first thing.'; Action = { param($c) $c.value = 41 } }
            @{ Name = 'Second'; Explain = 'Does the second thing.'; Action = { param($c) $c.value + 1 } }
        )
        $result.Success | Should -BeTrue
        @($result.Steps.Status) | Should -Be 'Done', 'Done'
        $result.Context.value | Should -Be 41
        @($result.Steps[1].Output) | Should -Be 42
        $screen = Get-Screen
        $screen | Should -Match 'What will happen'
        $screen | Should -Match '\[1/2\] First'
        $screen | Should -Match 'Does the second thing\.'
        $screen | Should -Match '2 of 2 steps done'
    }

    It 'stops at a failure, says why and marks the rest as not run' {
        $result = Invoke-ConsoleWorkflow -Steps @(
            @{ Name = 'A'; Action = { } }
            @{ Name = 'B'; Action = { throw 'it broke' } }
            @{ Name = 'C'; Action = { throw 'must not run' } }
        )
        $result.Success | Should -BeFalse
        @($result.Steps.Status) | Should -Be 'Done', 'Failed', 'NotRun'
        $result.Steps[1].Error | Should -Be 'it broke'
        Get-Screen | Should -Match 'Failed: it broke'
    }

    It 'goes on after a failure with -ContinueOnError' {
        $result = Invoke-ConsoleWorkflow -ContinueOnError -Steps @(
            @{ Name = 'A'; Action = { throw 'x' } }
            @{ Name = 'B'; Action = { } }
        )
        @($result.Steps.Status) | Should -Be 'Failed', 'Done'
    }

    It 'treats a cancellation as the person deciding to stop, not as an error' {
        $result = Invoke-ConsoleWorkflow -Steps @(
            @{ Name = 'Ask'; Action = { throw [System.OperationCanceledException]::new() } }
            @{ Name = 'After'; Action = { throw 'must not run' } }
        )
        $result.Cancelled | Should -BeTrue
        $result.Success | Should -BeFalse
        @($result.Steps.Status) | Should -Be 'Cancelled', 'NotRun'
        Get-Screen | Should -Match 'Cancelled'
        Get-Screen | Should -Not -Match 'Failed'
    }

    It 'skips a step and says why' {
        $result = Invoke-ConsoleWorkflow -Steps @(
            @{ Name = 'Maybe'; Skip = $true; SkipReason = 'already there'; Action = { throw 'must not run' } }
            @{ Name = 'Always'; Action = { } }
        )
        @($result.Steps.Status) | Should -Be 'Skipped', 'Done'
        $result.Success | Should -BeTrue
        Get-Screen | Should -Match 'Skipped: already there'
    }

    It 'rejects a step without a name or an action' {
        { Invoke-ConsoleWorkflow -Steps @(@{ Name = 'No action' }) } | Should -Throw '*Name and an Action*'
    }

    It 'hides the list with -NoPlan' {
        $null = Invoke-ConsoleWorkflow -NoPlan -Steps @(@{ Name = 'A'; Action = { } })
        Get-Screen | Should -Not -Match 'What will happen'
    }

    It 'speaks the language of the locale' {
        Set-UILocale -Locale 'es-ES' -Confirm:$false
        try { $null = Invoke-ConsoleWorkflow -Steps @(@{ Name = 'A'; Action = { } }) }
        finally { Set-UILocale -Locale 'en-US' -Confirm:$false }
        Get-Screen | Should -Match 'Qué va a pasar'
        Get-Screen | Should -Match '1 de 1 pasos hechos'
    }
}

Describe 'Read-ConsolePassword with -MinLength and -Repeat' -Tag 'CrossPlatform' {
    BeforeEach { Start-HandlerCapture }
    AfterEach { Unregister-ConsoleOutputHandler -Confirm:$false; Disable-ConsoleSimulation -Confirm:$false }

    It 'accepts a long enough password typed twice' {
        $secure = Invoke-ConsoleSimulation -Answers 'long-enough-1', 'long-enough-1' { Read-ConsolePassword -Prompt 'New' -MinLength 8 -Repeat }
        $secure | Should -BeOfType [securestring]
        [Net.NetworkCredential]::new('', $secure).Password | Should -Be 'long-enough-1'
    }

    It 'explains a short password and asks again' {
        $secure = Invoke-ConsoleSimulation -Answers 'short', 'long-enough-1' { Read-ConsolePassword -Prompt 'New' -MinLength 8 }
        [Net.NetworkCredential]::new('', $secure).Password | Should -Be 'long-enough-1'
        Get-Screen | Should -Match 'Too short: at least 8 characters'
    }

    It 'explains that the two typings differ and asks again' {
        $secure = Invoke-ConsoleSimulation -Answers 'first-one-1', 'other-one-2', 'same-one-3', 'same-one-3' { Read-ConsolePassword -Prompt 'New' -Repeat }
        [Net.NetworkCredential]::new('', $secure).Password | Should -Be 'same-one-3'
        Get-Screen | Should -Match 'They do not match'
    }

    It 'returns $null after the attempts run out' {
        $secure = Invoke-ConsoleSimulation -Answers 'a', 'b', 'c' { Read-ConsolePassword -Prompt 'New' -MinLength 8 -MaxAttempts 3 }
        $secure | Should -BeNullOrEmpty
        Get-Screen | Should -Match 'No valid password'
    }

    It 'an empty answer cancels at once' {
        $secure = Invoke-ConsoleSimulation -Answers '' { Read-ConsolePassword -Prompt 'New' -MinLength 8 -Repeat }
        $secure | Should -BeNullOrEmpty
    }

    It 'never writes the password on screen' {
        $null = Invoke-ConsoleSimulation -Answers 'Zanahoria9-x', 'Zanahoria9-x' { Read-ConsolePassword -Prompt 'New' -MinLength 8 -Repeat }
        Get-Screen | Should -Not -Match 'Zanahoria9'
    }
}
