# Run from the project root in PowerShell:
# Release build (bumps pubspec.yaml & lib/constants.dart):
#   .\build.ps1 -Version "0.3.1"
# Release build + zip archive:
#   .\build.ps1 -Version "0.3.1" -PackageZip
# CI / rolling build (no version bump, strict format check, zip output):
#   .\build.ps1 -SkipVersionBump -CheckFormatOnly -PackageZip -ZipPath "dist\BragiMint-windows-x64-nightly.zip"

param (
    [string]$Version = "",
    [switch]$SkipVersionBump,
    [switch]$CheckFormatOnly,
    [switch]$PackageZip,
    [string]$ZipPath = ""
)

if ($SkipVersionBump -and -not [string]::IsNullOrWhiteSpace($Version)) {
    Write-Host "Error: -Version cannot be combined with -SkipVersionBump" -ForegroundColor Red
    exit 1
}

if (-not $PackageZip -and -not [string]::IsNullOrWhiteSpace($ZipPath)) {
    Write-Host "Error: -ZipPath requires -PackageZip" -ForegroundColor Red
    exit 1
}

if (-not $SkipVersionBump) {
    if ([string]::IsNullOrWhiteSpace($Version) -or $Version -notmatch '^\d+\.\d+\.\d+$') {
        Write-Host "Error: invalid version format, expected x.y.z (for example 0.3.1), or pass -SkipVersionBump" -ForegroundColor Red
        exit 1
    }
}

$pubspecPath = "pubspec.yaml"
$constantsPath = "lib\constants.dart"
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)

if (-not (Test-Path $pubspecPath)) {
    Write-Host "Error: pubspec.yaml not found" -ForegroundColor Red
    exit 1
}

if (-not (Test-Path $constantsPath)) {
    Write-Host "Error: lib\constants.dart not found" -ForegroundColor Red
    exit 1
}

Write-Host "--- Automated check and Windows release build ---" -ForegroundColor Cyan

# 1. Format check
if ($CheckFormatOnly) {
    Write-Host "Checking dart format (strict)..." -ForegroundColor Cyan
    dart format --output=none --set-exit-if-changed .
} else {
    Write-Host "Running dart format ..." -ForegroundColor Cyan
    dart format .
}
if ($LASTEXITCODE -ne 0) {
    Write-Host "[ERROR] dart format failed, aborting build." -ForegroundColor Red
    exit $LASTEXITCODE
}

# 2. Static analysis
Write-Host "Running flutter analyze..." -ForegroundColor Cyan
flutter analyze
if ($LASTEXITCODE -ne 0) {
    Write-Host "[ERROR] flutter analyze failed, aborting build." -ForegroundColor Red
    exit $LASTEXITCODE
}

# 3. Unit tests
Write-Host "Running flutter test..." -ForegroundColor Cyan
flutter test
if ($LASTEXITCODE -ne 0) {
    Write-Host "[ERROR] flutter test failed, aborting build." -ForegroundColor Red
    exit $LASTEXITCODE
}

# 4. Read (and optionally bump) version in pubspec.yaml and lib/constants.dart
$pubspecContent = Get-Content $pubspecPath -Raw -Encoding UTF8
$constantsContent = Get-Content $constantsPath -Raw -Encoding UTF8
$pubspecMatched = $pubspecContent -match "version:\s*([\d\.]+)\+(\d+)"
if (-not $pubspecMatched) {
    Write-Host "[ERROR] No valid version (x.y.z+n) found in pubspec.yaml" -ForegroundColor Red
    exit 1
}
$oldVersionName = $Matches[1]
$oldBuildNumber = [int]$Matches[2]

$constantsMatched = $constantsContent -match "static const String appVersion = '([^']+)';"
if (-not $constantsMatched) {
    Write-Host "[ERROR] AppConstants.appVersion not found in lib\constants.dart" -ForegroundColor Red
    exit 1
}
$oldAppVersion = $Matches[1]

$resolvedVersion = $oldVersionName
$versionBumped = $false
if (-not $SkipVersionBump) {
    # Auto-increment the build number
    $newBuildNumber = $oldBuildNumber + 1
    $newFullVersion = "$Version+$newBuildNumber"

    $newPubspecContent = $pubspecContent -replace "version:\s*[\d\.]+\+\d+", "version: $newFullVersion"
    $newConstantsContent = $constantsContent -replace "static const String appVersion = '[^']+';", "static const String appVersion = '$Version';"

    # Write back as UTF-8 without BOM
    [System.IO.File]::WriteAllText((Resolve-Path $pubspecPath), $newPubspecContent, $utf8NoBom)
    [System.IO.File]::WriteAllText((Resolve-Path $constantsPath), $newConstantsContent, $utf8NoBom)

    $resolvedVersion = $Version
    $versionBumped = $true
    Write-Host "[OK] Version updated: $oldVersionName+$oldBuildNumber -> $newFullVersion (AppConstants.appVersion: $oldAppVersion -> $Version)" -ForegroundColor Green
} else {
    Write-Host "[INFO] Skipping version bump (current version: $oldVersionName+$oldBuildNumber)" -ForegroundColor Yellow
}

function Restore-VersionFiles {
    if (-not $versionBumped) { return }
    Write-Host "Rolling back version..." -ForegroundColor Yellow
    $oldFullVersion = "$oldVersionName+$oldBuildNumber"
    $rollbackPubspec = (Get-Content $pubspecPath -Raw -Encoding UTF8) -replace "version:\s*[\d\.]+\+\d+", "version: $oldFullVersion"
    $rollbackConstants = (Get-Content $constantsPath -Raw -Encoding UTF8) -replace "static const String appVersion = '[^']+';", "static const String appVersion = '$oldAppVersion';"
    [System.IO.File]::WriteAllText((Resolve-Path $pubspecPath), $rollbackPubspec, $utf8NoBom)
    [System.IO.File]::WriteAllText((Resolve-Path $constantsPath), $rollbackConstants, $utf8NoBom)
    Write-Host "[OK] Version rolled back: $oldFullVersion (AppConstants.appVersion: $oldAppVersion)" -ForegroundColor Yellow
}

# 5. Run the Flutter build and optional zip packaging
Write-Host "Running flutter build windows --release..." -ForegroundColor Cyan

# Record the start time
$startTime = Get-Date
$exitCode = 1
$buildSucceeded = $false

try {
    flutter build windows --release
    if ($LASTEXITCODE -ne 0) {
        $exitCode = $LASTEXITCODE
        throw "flutter build windows --release failed with exit code $LASTEXITCODE"
    }
    $buildSucceeded = $true

    $endTime = Get-Date
    $duration = $endTime - $startTime
    $releaseDir = (Resolve-Path "build\windows\x64\runner\Release" -ErrorAction Stop).Path
    Write-Host "`n[OK] Build succeeded." -ForegroundColor Green
    Write-Host "Elapsed: $($duration.Minutes)m $($duration.Seconds)s"
    Write-Host "Output: $releaseDir" -ForegroundColor Gray

    if ($PackageZip) {
        $targetZip = if ([string]::IsNullOrWhiteSpace($ZipPath)) {
            "build\windows\BragiMint-$resolvedVersion-windows-x64.zip"
        } else {
            $ZipPath
        }
        $targetDir = Split-Path -Parent $targetZip
        if (-not [string]::IsNullOrWhiteSpace($targetDir) -and -not (Test-Path $targetDir)) {
            New-Item -ItemType Directory -Path $targetDir -Force -ErrorAction Stop | Out-Null
        }
        if (Test-Path $targetZip) {
            Remove-Item -Path $targetZip -Force -ErrorAction Stop
        }
        Write-Host "Packaging portable zip to $targetZip..." -ForegroundColor Cyan
        Compress-Archive -Path "$releaseDir\*" -DestinationPath $targetZip -CompressionLevel Optimal -Force -ErrorAction Stop
        $resolvedZip = (Resolve-Path $targetZip -ErrorAction Stop).Path
        $sha256 = (Get-FileHash -Path $resolvedZip -Algorithm SHA256 -ErrorAction Stop).Hash.ToLowerInvariant()
        Write-Host "[OK] Archive created: $resolvedZip" -ForegroundColor Green
        Write-Host "SHA-256: $sha256" -ForegroundColor Gray
    }
} catch {
    Write-Host "`n[ERROR] $($_.Exception.Message)" -ForegroundColor Red
    if (-not $buildSucceeded) {
        Restore-VersionFiles
    } else {
        Write-Host "[WARN] Build already succeeded; keeping updated version files." -ForegroundColor Yellow
    }
    exit $exitCode
}
