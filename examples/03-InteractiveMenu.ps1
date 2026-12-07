# An interactive menu with actions, confirmation and selection.
# Run from the repository: .\examples\03-InteractiveMenu.ps1  (choose 0 to exit)

Import-Module (Join-Path $PSScriptRoot '..\HermesConsoleUI.psd1') -Force

$items = [ordered]@{
    '1' = 'Show the five busiest processes'
    '2' = 'Pick components to check'
    '3' = 'Choose an environment'
    '4' = 'Pretend to restart a service', 'Simulated', 'Yellow'
    '0' = 'Exit'
}
Write-ConsoleInfo -Message 'Example menu: nothing is changed on your system'

while ($true) {
    $choice = Read-ConsoleMenu -Title 'Maintenance' -Items $items -Default '1' -Cancel '0'
    if ($choice -in $null, '0') { break }
    switch ($choice) {
        '1' {
            Get-Process | Sort-Object CPU -Descending | Select-Object -First 5 |
                Select-Object ProcessName, Id, CPU | Write-ConsoleTable
        }
        '2' {
            # Arrow keys, Space to mark, Enter to accept (numbered prompts without a console).
            $picked = Read-ConsoleSelection -Title 'Components' -Options 'Disk', 'Network', 'Services' -Multiple
            if ($picked) { Show-ConsoleList -Items $picked } else { Write-ConsoleInfo -Message 'Nothing selected' }
        }
        '3' {
            $target = Read-ConsoleSelection -Title 'Deploy to' -Options 'Development', 'Staging', 'Production'
            if ($target) { Write-ConsoleText "Deploying to {Success}$target{/} (simulated)" } else { Write-ConsoleInfo -Message 'Cancelled' }
        }
        '4' {
            if (Read-ConsoleConfirmation -Message 'Restart the service?') {
                Write-ConsoleStatus -Message 'Restart simulated' -Type Success
            }
            else {
                Write-ConsoleStatus -Message 'Cancelled' -Type Warning
            }
        }
    }
}
