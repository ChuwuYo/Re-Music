# Run from the project root in PowerShell:
# For example, to release version 0.0.2:
# .\build.ps1 -Version "0.0.2"

param (
    [Parameter(Mandatory=$true)]
    [string]$Version
)

if ($Version -notmatch '^\d+\.\d+\.\d+$') {
    Write-Host "Error: invalid version format, expected x.y.z (for example 0.0.2)" -ForegroundColor Red
    exit 1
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

Write-Host "--- Automated version bump and build ---" -ForegroundColor Cyan

# 1. Format check
Write-Host "Running dart format ..." -ForegroundColor Cyan
dart format .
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

# 4. Read and sync the version in pubspec.yaml and lib/constants.dart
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

# Auto-increment the build number
$newBuildNumber = $oldBuildNumber + 1
$newFullVersion = "$Version+$newBuildNumber"

$newPubspecContent = $pubspecContent -replace "version:\s*[\d\.]+\+\d+", "version: $newFullVersion"
$newConstantsContent = $constantsContent -replace "static const String appVersion = '[^']+';", "static const String appVersion = '$Version';"

# Write back as UTF-8 without BOM
[System.IO.File]::WriteAllText((Resolve-Path $pubspecPath), $newPubspecContent, $utf8NoBom)
[System.IO.File]::WriteAllText((Resolve-Path $constantsPath), $newConstantsContent, $utf8NoBom)

Write-Host "[OK] Version updated: $oldVersionName+$oldBuildNumber -> $newFullVersion (AppConstants.appVersion: $oldAppVersion -> $Version)" -ForegroundColor Green

# 5. Run the Flutter build
Write-Host "Running flutter build windows --release..." -ForegroundColor Cyan

# Record the start time
$startTime = Get-Date

flutter build windows --release

if ($LASTEXITCODE -eq 0) {
    $endTime = Get-Date
    $duration = $endTime - $startTime
    $releaseDir = (Resolve-Path "build\windows\x64\runner\Release").Path
    Write-Host "`n[OK] Build succeeded." -ForegroundColor Green
    Write-Host "Elapsed: $($duration.Minutes)m $($duration.Seconds)s"
    Write-Host "Output: $releaseDir" -ForegroundColor Gray
} else {
    Write-Host "`n[ERROR] Build failed, rolling back version..." -ForegroundColor Red

    # Roll back pubspec.yaml and lib/constants.dart
    $oldFullVersion = "$oldVersionName+$oldBuildNumber"
    $rollbackPubspec = (Get-Content $pubspecPath -Raw -Encoding UTF8) -replace "version:\s*[\d\.]+\+\d+", "version: $oldFullVersion"
    $rollbackConstants = (Get-Content $constantsPath -Raw -Encoding UTF8) -replace "static const String appVersion = '[^']+';", "static const String appVersion = '$oldAppVersion';"
    [System.IO.File]::WriteAllText((Resolve-Path $pubspecPath), $rollbackPubspec, $utf8NoBom)
    [System.IO.File]::WriteAllText((Resolve-Path $constantsPath), $rollbackConstants, $utf8NoBom)

    Write-Host "[OK] Version rolled back: $oldFullVersion (AppConstants.appVersion: $oldAppVersion)" -ForegroundColor Yellow
    exit $LASTEXITCODE
}
