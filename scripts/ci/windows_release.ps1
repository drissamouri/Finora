param(
    [Parameter(Mandatory)][ValidatePattern('^\d+\.\d+\.\d+$')][string]$Version,
    [Parameter(Mandatory)][string]$VerificationDirectory
)

$ErrorActionPreference = 'Stop'
$release = (New-Item -ItemType Directory -Force -Path $VerificationDirectory).FullName
$bundle = (Resolve-Path -LiteralPath 'build\windows\x64\runner\Release').Path
$vswhere = Join-Path ${env:ProgramFiles(x86)} 'Microsoft Visual Studio\Installer\vswhere.exe'
$visualStudio = & $vswhere -latest -products '*' -requires Microsoft.VisualStudio.Component.VC.Tools.x86.x64 -property installationPath
if ($LASTEXITCODE -ne 0 -or -not $visualStudio) { throw 'Visual Studio x64 C++ tools are unavailable.' }
$crt = Get-ChildItem -Directory (Join-Path $visualStudio 'VC\Redist\MSVC') |
    Where-Object Name -Match '^\d+(\.\d+)+$' |
    Sort-Object { [version]$_.Name } -Descending |
    ForEach-Object { Get-ChildItem -Directory (Join-Path $_.FullName 'x64') -Filter 'Microsoft.VC*.CRT' -ErrorAction SilentlyContinue } |
    Select-Object -First 1
if (-not $crt) { throw 'The x64 app-local Visual C++ redistributable is missing.' }
Get-ChildItem -LiteralPath $crt.FullName -File -Filter '*.dll' | Copy-Item -Destination $bundle
$required = @('finora.exe', 'flutter_windows.dll', 'msvcp140.dll', 'vcruntime140.dll',
    'vcruntime140_1.dll', 'data\app.so', 'data\icudtl.dat', 'data\flutter_assets\AssetManifest.bin')
foreach ($file in $required) {
    if (-not (Test-Path -LiteralPath (Join-Path $bundle $file) -PathType Leaf)) {
        throw "Release dependency missing: $file"
    }
}
if (-not (Get-ChildItem $bundle -File -Recurse -Filter '*sqlite3mc*.dll')) {
    throw 'The encrypted SQLite native asset is missing.'
}
$compiler = Join-Path ${env:ProgramFiles(x86)} 'Inno Setup 6\ISCC.exe'
if (-not (Test-Path -LiteralPath $compiler)) { throw 'Inno Setup is unavailable.' }
& $compiler "/DReleaseVersion=$Version" "/DBundleDir=$bundle" "/DReleaseDir=$release" 'installer\Finora.iss'
if ($LASTEXITCODE -ne 0) { throw 'Inno Setup compilation failed.' }
$setup = Join-Path $release 'Finora-Setup.exe'
$installer = Start-Process -FilePath $setup -ArgumentList '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART' -Wait -PassThru
if ($installer.ExitCode -ne 0) { throw "Installer exited $($installer.ExitCode)." }

$installed = Join-Path $env:LOCALAPPDATA 'Programs\Finora'
$executable = Join-Path $installed 'finora.exe'
$shortcut = Join-Path $env:APPDATA 'Microsoft\Windows\Start Menu\Programs\Finora.lnk'
if (-not (Test-Path -LiteralPath $shortcut -PathType Leaf)) { throw 'Start menu shortcut is missing.' }
foreach ($file in Get-ChildItem -LiteralPath $bundle -Recurse -File) {
    $relative = [IO.Path]::GetRelativePath($bundle, $file.FullName)
    $copy = Join-Path $installed $relative
    if (-not (Test-Path -LiteralPath $copy) -or
        (Get-FileHash -LiteralPath $copy).Hash -ne (Get-FileHash -LiteralPath $file.FullName).Hash) {
        throw "Installed file is missing or changed: $relative"
    }
}

$ledger = Join-Path $env:APPDATA 'Finora\Finora\finora\finora.sqlite'
$support = Split-Path -Parent (Split-Path -Parent $ledger)
$legacy = Join-Path $env:APPDATA 'GlassLedger\GlassLedger'
$storageName = 'flutter_secure_storage.dat'
$legacyStoreHash = $null
function Assert-EncryptedLedger {
    if (-not (Test-Path -LiteralPath $ledger -PathType Leaf)) { throw 'Finora did not create its user ledger.' }
    $stream = [IO.File]::Open($ledger, 'Open', 'Read', 'ReadWrite')
    try {
        $header = [byte[]]::new(16)
        if ($stream.Read($header, 0, 16) -ne 16 -or [Text.Encoding]::ASCII.GetString($header).StartsWith('SQLite format 3')) {
            throw 'The installed ledger was uninitialized or unencrypted.'
        }
    } finally {
        $stream.Dispose()
    }
}
for ($launch = 1; $launch -le 2; $launch++) {
    $app = Start-Process -FilePath $executable -WorkingDirectory $installed -WindowStyle Hidden -PassThru
    try {
        $deadline = [DateTime]::UtcNow.AddSeconds(40)
        do {
            Start-Sleep -Milliseconds 500
            $app.Refresh()
            if ($app.HasExited) { throw "Finora startup exited $($app.ExitCode)." }
        } until ((Test-Path -LiteralPath $ledger) -and (Get-Item -LiteralPath $ledger).Length -ge 16 -or [DateTime]::UtcNow -ge $deadline)
        Assert-EncryptedLedger
        Start-Sleep -Seconds 3
        $app.Refresh()
        if ($app.HasExited) { throw 'Finora stopped after initializing its ledger.' }
    } finally {
        if (-not $app.HasExited) {
            if (-not $app.CloseMainWindow() -or -not $app.WaitForExit(5000)) {
                Stop-Process -Id $app.Id -ErrorAction SilentlyContinue
                $app.WaitForExit(5000) | Out-Null
            }
        }
    }
    if ($launch -eq 1) {
        $legacyStoreHash = (Get-FileHash -LiteralPath (Join-Path $support $storageName)).Hash
        if (Test-Path -LiteralPath $legacy) {
            throw 'The test runner already has a previous Finora ledger.'
        }
        [IO.Directory]::CreateDirectory((Split-Path -Parent $legacy)) | Out-Null
        [IO.Directory]::Move((Split-Path -Parent $ledger), (Join-Path $support 'glassledger'))
        [IO.Directory]::Move($support, $legacy)
    } elseif ((Test-Path -LiteralPath $legacy) -or
        (Get-FileHash -LiteralPath (Join-Path $support $storageName)).Hash -ne $legacyStoreHash) {
        throw 'The encrypted ledger and its secure settings did not migrate together.'
    }
}
$uninstaller = Start-Process -FilePath (Join-Path $installed 'unins000.exe') -ArgumentList '/VERYSILENT', '/SUPPRESSMSGBOXES', '/NORESTART' -Wait -PassThru
if ($uninstaller.ExitCode -ne 0 -or (Test-Path -LiteralPath $executable) -or (Test-Path -LiteralPath $shortcut)) {
    throw 'Uninstallation did not remove the application and its shortcut.'
}
Assert-EncryptedLedger
$signature = (Get-AuthenticodeSignature $setup).Status
@(
    "Windows $Version", "Runner $env:ImageOS $env:ImageVersion",
    'Windows platform integration test and packaged install, launch twice, encrypted user-storage check, and uninstall passed.',
    'Installed bundle hashes matched. The legacy data directory migrated with its secure storage. Uninstall preserved the encrypted ledger.',
    "Installer Authenticode status $signature",
    "Finora-Setup.exe SHA-256 $((Get-FileHash -LiteralPath $setup -Algorithm SHA256).Hash.ToLowerInvariant())"
) | Set-Content -LiteralPath (Join-Path $release 'windows-verification.txt') -Encoding utf8
