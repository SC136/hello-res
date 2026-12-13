#Requires -Version 7.0
# Build the Android download without exposing signing material to Flutter or Gradle.
$ErrorActionPreference = 'Stop'
Set-StrictMode -Version Latest

$keyHome = Join-Path $HOME '.android\hello-res-release'
$keyStore = Join-Path $keyHome 'hello-res.p12'
$passwordFile = Join-Path $keyHome 'password.dpapi'
$certificate = '57e3c86541674296c2d06514993799499ba8507326a38475977ee744215c004f'
$sdk = $env:ANDROID_HOME ?? (Join-Path $env:LOCALAPPDATA 'Android\Sdk')
$tools = Join-Path $sdk 'build-tools\36.1.0'
$signer = Join-Path $tools 'lib\apksigner.jar'
foreach ($file in $keyStore, $passwordFile, $signer, "$tools\aapt2.exe", "$tools\zipalign.exe") {
    if (!(Test-Path -LiteralPath $file -PathType Leaf)) { throw "Missing $file" }
}

Push-Location (Join-Path $PSScriptRoot '..')
try {
    if ((Get-Content pubspec.yaml -Raw) -notmatch '(?m)^version:\s+([0-9.]+)\+(\d+)\s*$') {
        throw 'Expected version X.Y.Z+N in pubspec.yaml'
    }
    $version = $Matches[1]
    $code = $Matches[2]
    $unsigned = 'build\app\outputs\apk\release\app-release-unsigned.apk'
    $signed = 'build\hello-res-signed.apk'
    $destination = "build\public\Hello-Res-$version-Android.apk"

    flutter build apk --release --dart-define=HELLO_RES_PUBLIC=true
    if ($LASTEXITCODE) { throw 'Flutter build failed' }
    $badging = & "$tools\aapt2.exe" dump badging $unsigned
    if ($LASTEXITCODE -or
        !$badging[0].StartsWith("package: name='dev.swar.hellores' versionCode='$code' versionName='$version'") -or
        !($badging -like "launchable-activity: name='dev.swar.hello_res.MainActivity'*") -or
        ($badging -like 'application-debuggable*')) {
        throw 'Unexpected build ID, version, activity or debug flag'
    }
    $manifest = & "$tools\aapt2.exe" dump xmltree $unsigned --file AndroidManifest.xml
    if ($LASTEXITCODE -or
        !($manifest -match 'android:authorities\(\w+\)="dev\.swar\.hellores\.covers"') -or
        ($manifest -match 'android:authorities\(\w+\)="(?!dev\.swar\.hellores\.)')) {
        throw 'Unexpected Android provider authority'
    }
    & "$tools\zipalign.exe" -c -P 16 4 $unsigned
    if ($LASTEXITCODE) { throw 'APK alignment failed' }

    # The encrypted password is bound to the signing Windows user. Send it
    # directly to apksigner over stdin, never via arguments or a plaintext file.
    $password = [Security.Cryptography.ProtectedData]::Unprotect(
        [IO.File]::ReadAllBytes($passwordFile), $null, 'CurrentUser')
    try {
        [Text.Encoding]::ASCII.GetString($password) |
            java -jar $signer sign --ks $keyStore --ks-key-alias hello-res --ks-pass stdin --v4-signing-enabled false --out $signed $unsigned
        if ($LASTEXITCODE) { throw 'APK signing failed' }
    } finally {
        [Array]::Clear($password, 0, $password.Length)
    }
    $verification = java -jar $signer verify --verbose --print-certs $signed
    if ($LASTEXITCODE -or
        $verification -notcontains "Signer #1 certificate SHA-256 digest: $certificate" -or
        $verification -notcontains 'Number of signers: 1') {
        throw 'APK signature or signing certificate mismatch'
    }
    $null = New-Item -ItemType Directory -Force -Path 'build\public'
    Move-Item -LiteralPath $signed -Destination $destination -Force
    $apk = Get-Item -LiteralPath $destination
    $digest = (Get-FileHash -LiteralPath $destination -Algorithm SHA256).Hash.ToLowerInvariant()
    Write-Output "$($apk.FullName)  ($($apk.Length) bytes)"
    Write-Output "APK SHA-256  $digest"
    Write-Output "Certificate SHA-256  $certificate"
} finally {
    Pop-Location
}
