param(
    [string]$Flutter = 'flutter',
    [string]$Dart = 'dart',
    [ValidateSet('None', 'Android', 'Windows', 'All')]
    [string]$Platform = 'None',
    [string]$Device = ''
)

$ErrorActionPreference = 'Stop'
$env:FLUTTER_SUPPRESS_ANALYTICS = 'true'
$env:DART_SUPPRESS_ANALYTICS = 'true'

function Invoke-Checked([string]$Executable, [string[]]$Arguments) {
    & $Executable @Arguments
    if ($LASTEXITCODE -ne 0) {
        throw "$Executable $($Arguments -join ' ') failed with exit code $LASTEXITCODE."
    }
}

Push-Location (Split-Path -Parent $PSScriptRoot)
try {
    Invoke-Checked $Flutter @('pub', 'get')
    Invoke-Checked $Dart @('run', 'build_runner', 'build')
    Invoke-Checked $Dart @('format', '--output=none', '--set-exit-if-changed', 'lib', 'test', 'integration_test')
    Invoke-Checked $Flutter @('analyze')
    Invoke-Checked $Flutter @('test')
    if ($Device) {
        Invoke-Checked $Flutter @('test', 'integration_test', '-d', $Device)
    }
    if ($Platform -in @('Android', 'All')) {
        if (Test-Path -LiteralPath 'android/key.properties') {
            Invoke-Checked $Flutter @('build', 'apk', '--release')
        } else {
            Invoke-Checked $Flutter @('build', 'apk', '--debug')
        }
    }
    if ($Platform -in @('Windows', 'All')) {
        Invoke-Checked $Flutter @('build', 'windows', '--release')
    }
} finally {
    Pop-Location
}

