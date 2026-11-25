param(
    [Parameter(Mandatory)][string]$RecoveryDirectory,
    [Parameter(Mandatory)][string]$ProtectedRecoveryKey
)

$ErrorActionPreference = 'Stop'
$record = Get-Content -LiteralPath (Join-Path $RecoveryDirectory 'signing-recovery.txt')
$expectedCertificate = ($record | Select-String '^Signing certificate SHA-256 ([0-9a-f]{64})$').Matches.Groups[1].Value
if (!$expectedCertificate) { throw 'Recovery record has no signing certificate fingerprint.' }

foreach ($name in @('release.p12', 'password.oaep-sha256')) {
    $pattern = '^([0-9a-f]{64})  ' + [regex]::Escape($name) + '$'
    $expected = ($record | Select-String $pattern).Matches.Groups[1].Value
    $actual = (Get-FileHash -LiteralPath (Join-Path $RecoveryDirectory $name) -Algorithm SHA256).Hash
    if (!$expected -or $actual -ne $expected) { throw "Recovery checksum mismatch for $name." }
}

$wrapped = [IO.File]::ReadAllBytes((Join-Path $RecoveryDirectory 'password.oaep-sha256'))
$protected = [IO.File]::ReadAllBytes((Resolve-Path -LiteralPath $ProtectedRecoveryKey).Path)
$entropy = [Text.Encoding]::UTF8.GetBytes('GlassLedger Android Signing Recovery v1')
$privateBytes = [Security.Cryptography.ProtectedData]::Unprotect(
    $protected, $entropy, [Security.Cryptography.DataProtectionScope]::CurrentUser)
$rsa = [Security.Cryptography.RSA]::Create()
try {
    $read = 0
    $rsa.ImportPkcs8PrivateKey($privateBytes, [ref]$read)
    if ($read -ne $privateBytes.Length) { throw 'Unexpected data in recovery key.' }
    $passwordBytes = $rsa.Decrypt($wrapped, [Security.Cryptography.RSAEncryptionPadding]::OaepSHA256)
    try {
        $password = [Text.Encoding]::ASCII.GetString($passwordBytes)
        if ($password -cnotmatch '^[0-9a-f]{64}$') { throw 'Invalid recovery password format.' }
        $keystore = (Resolve-Path -LiteralPath (Join-Path $RecoveryDirectory 'release.p12')).Path
        $certificate = [Security.Cryptography.X509Certificates.X509Certificate2]::new(
            $keystore, $password,
            [Security.Cryptography.X509Certificates.X509KeyStorageFlags]::EphemeralKeySet)
        try {
            $digest = $certificate.GetCertHashString([Security.Cryptography.HashAlgorithmName]::SHA256)
            if (!$certificate.HasPrivateKey -or $digest -ne $expectedCertificate) {
                throw 'The recovered signing key does not match the expected certificate.'
            }
            Write-Output "Recovered Android signing certificate SHA-256 $($digest.ToLowerInvariant())"
        } finally { $certificate.Dispose() }
    } finally { [Array]::Clear($passwordBytes) }
} finally {
    [Array]::Clear($privateBytes)
    $rsa.Dispose()
}
