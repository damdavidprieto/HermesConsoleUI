# HermesConsoleUI localization: UI strings per locale.
#
# Provides internationalization (i18n) support for the UI framework.
# Loads locale-specific resource files and provides string lookup.

# Module-level variables
$script:LocaleResources = @{}
$script:ActiveLocale = $null
$script:FallbackLocale = 'en-US'

function Resolve-UILocaleName {
    <#
    .SYNOPSIS
        The loaded locale for a culture name: the same name, or else one of the same language
        (es-MX uses es-ES), or $null.
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param([string]$Name)

    if ([string]::IsNullOrEmpty($Name)) { return $null }
    foreach ($loaded in $script:LocaleResources.Keys) { if ($loaded -ieq $Name) { return $loaded } }
    $language = ($Name -split '-')[0]
    $sameLanguage = @($script:LocaleResources.Keys | Where-Object { ($_ -split '-')[0] -ieq $language } | Sort-Object)
    if ($sameLanguage.Count) { return $sameLanguage[0] }
    return $null
}

function Initialize-Localization {
    <#
    .SYNOPSIS
        Initializes the localization system.

    .DESCRIPTION
        Loads locale resource files and sets the active locale based on system culture.

    .PARAMETER LocalePath
        Optional path to the locales directory. Defaults to config/locales relative to module root.

    .PARAMETER DefaultLocale
        Optional default locale to use. If not specified, uses system culture. A culture without its own
        file uses one of the same language (es-MX uses es-ES), and otherwise en-US.

    .EXAMPLE
        Initialize-Localization

        Initializes localization with system default locale.
    #>
    [CmdletBinding()]
    param(
        [string]$LocalePath = $null,
        [string]$DefaultLocale = $null
    )

    # Determine locale path
    if (-not $LocalePath) {
        $moduleRoot = Split-Path -Parent (Split-Path -Parent $PSScriptRoot)
        $LocalePath = Join-Path $moduleRoot 'config\locales'
    }

    # Determine active locale
    if ($DefaultLocale) {
        $script:ActiveLocale = $DefaultLocale
    } else {
        try {
            $script:ActiveLocale = (Get-Culture).Name
        } catch {
            $script:ActiveLocale = $script:FallbackLocale
        }
    }

    # Load all available locale files
    if (Test-Path $LocalePath) {
        $localeFiles = Get-ChildItem -Path $LocalePath -Filter '*.json'
        foreach ($file in $localeFiles) {
            $localeName = [System.IO.Path]::GetFileNameWithoutExtension($file.Name)
            try {
                # -Encoding UTF8: the file is read as UTF-8 whether or not it starts with a byte order mark.
                $content = Get-Content -LiteralPath $file.FullName -Raw -Encoding UTF8 | ConvertFrom-Json
                $script:LocaleResources[$localeName] = $content
                Write-Verbose "Loaded locale: $localeName"
            } catch {
                Write-Warning "Failed to load locale file: $($file.Name) - $_"
            }
        }
    } else {
        Write-Warning "Locale path not found: $LocalePath"
    }

    # The same locale, or one of the same language, or the fallback.
    $resolved = Resolve-UILocaleName -Name $script:ActiveLocale
    if ($resolved) { $script:ActiveLocale = $resolved }
    else {
        Write-Verbose "Active locale '$script:ActiveLocale' not found, using fallback '$script:FallbackLocale'"
        $script:ActiveLocale = $script:FallbackLocale
    }

    Write-Verbose "Localization initialized. Active locale: $script:ActiveLocale"
}

function Get-LocalizedString {
    <#
    .SYNOPSIS
        Retrieves a localized string by key path.

    .DESCRIPTION
        Looks up a localized string using dot-notation key path (e.g., "Menu.SelectPrompt").
        Falls back to default locale if key not found in active locale.

    .PARAMETER Key
        The key path to the localized string (e.g., "Menu.ExitPrompt").

    .PARAMETER Locale
        Optional locale to use instead of active locale.

    .PARAMETER DefaultValue
        Optional default value to return if key not found.

    .EXAMPLE
        Get-LocalizedString -Key "Menu.SelectPrompt"

        Returns "Select an option" (in active locale).

    .EXAMPLE
        Get-LocalizedString -Key "Menu.SelectPrompt" -Locale "es-ES"

        Returns "Selecciona una opción".
    #>
    [CmdletBinding()]
    [OutputType([string], [object])]
    param(
        [Parameter(Mandatory=$true)]
        [ValidateNotNullOrEmpty()]
        [string]$Key,

        [string]$Locale = $null,

        [string]$DefaultValue = ''
    )

    # Use specified locale or active locale
    $targetLocale = if ($Locale) { $Locale } else { $script:ActiveLocale }

    # Get resource for target locale
    $resource = $script:LocaleResources[$targetLocale]

    # If not found, try fallback locale
    if (-not $resource -and $targetLocale -ne $script:FallbackLocale) {
        Write-Verbose "Locale '$targetLocale' not found, using fallback"
        $resource = $script:LocaleResources[$script:FallbackLocale]
        $targetLocale = $script:FallbackLocale
    }

    # If still not found, return default value
    if (-not $resource) {
        Write-Warning "No locale resources available"
        return $DefaultValue
    }

    # Navigate nested keys (e.g., "Menu.SelectPrompt" -> Menu -> SelectPrompt)
    $keys = $Key -split '\.'
    $value = $resource

    foreach ($k in $keys) {
        $property = if ($value -is [PSCustomObject]) { $value.PSObject.Properties[$k] } else { $null }
        if ($null -ne $property) {
            $value = $property.Value
        } else {
            Write-Verbose "Key '$Key' not found in locale '$targetLocale'"
            # Try fallback locale if we haven't already
            if ($targetLocale -ne $script:FallbackLocale) {
                return Get-LocalizedString -Key $Key -Locale $script:FallbackLocale -DefaultValue $DefaultValue
            }
            return $DefaultValue
        }
    }

    return $value
}

function Set-UILocale {
    <#
    .SYNOPSIS
        Changes the active UI locale.

    .DESCRIPTION
        Sets the active locale for the UI framework. The locale must be available
        (have a corresponding JSON file loaded).

    .PARAMETER Locale
        The locale code to activate (e.g., "en-US", "es-ES", "fr-FR"). A code without its own file uses one
        of the same language: "es-MX" or "es" activates "es-ES".

    .EXAMPLE
        Set-UILocale -Locale "es-ES"

        Changes UI language to Spanish.
    #>
    [CmdletBinding(SupportsShouldProcess = $true)]
    param(
        [Parameter(Mandatory=$true)]
        [ValidateNotNullOrEmpty()]
        [string]$Locale
    )

    $resolved = Resolve-UILocaleName -Name $Locale
    if ($resolved) {
        if (-not $PSCmdlet.ShouldProcess("locale '$resolved'", 'Set active UI locale')) { return }
        $script:ActiveLocale = $resolved
        Write-Verbose "Active locale changed to: $resolved"
    } else {
        $available = $script:LocaleResources.Keys -join ', '
        throw "Locale '$Locale' not available. Available locales: $available"
    }
}

function Get-UILocale {
    <#
    .SYNOPSIS
        Gets the current active UI locale.

    .DESCRIPTION
        Returns the currently active locale code.

    .EXAMPLE
        Get-UILocale

        Returns "en-US" (or current active locale).
    #>
    [CmdletBinding()]
    [OutputType([string])]
    param()

    return $script:ActiveLocale
}

function Get-AvailableLocale {
    <#
    .SYNOPSIS
        Gets list of available locales.

    .DESCRIPTION
        Returns the codes of the loaded locales, which can be passed to Set-UILocale.
        The old name Get-AvailableLocales still works as an alias.

    .EXAMPLE
        Get-AvailableLocale

        Returns @("en-US", "es-ES", "fr-FR")
    #>
    [CmdletBinding()]
    [OutputType([string[]], [object[]])]
    param()

    return @($script:LocaleResources.Keys)
}
