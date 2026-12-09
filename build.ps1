# 在项目根目录下，打开 PowerShell 运行：
# 比如你想升级到 0.0.2
# .\build.ps1 -Version "0.0.2"

param (
    [Parameter(Mandatory=$true)]
    [string]$Version
)

if ($Version -notmatch '^\d+\.\d+\.\d+$') {
    Write-Host "错误: 版本号格式无效，应为 x.y.z（例如 0.0.2）" -ForegroundColor Red
    exit 1
}

$pubspecPath = "pubspec.yaml"
$constantsPath = "lib\constants.dart"
$utf8NoBom = New-Object System.Text.UTF8Encoding($false)

if (-not (Test-Path $pubspecPath)) {
    Write-Host "错误: 找不到 pubspec.yaml 文件" -ForegroundColor Red
    exit 1
}

if (-not (Test-Path $constantsPath)) {
    Write-Host "错误: 找不到 lib\constants.dart 文件" -ForegroundColor Red
    exit 1
}

Write-Host "--- 开始自动化版本更新与构建 ---" -ForegroundColor Cyan

# 1. 代码格式化检查
Write-Host "正在执行 dart format ...." -ForegroundColor Cyan
dart format .
if ($LASTEXITCODE -ne 0) {
    Write-Host "❌ 代码格式化未通过，构建终止。" -ForegroundColor Red
    exit $LASTEXITCODE
}

# 2. 静态检查
Write-Host "正在执行 flutter analyze..." -ForegroundColor Cyan
flutter analyze
if ($LASTEXITCODE -ne 0) {
    Write-Host "❌ 静态检查未通过，构建终止。" -ForegroundColor Red
    exit $LASTEXITCODE
}

# 3. 单元测试
Write-Host "正在执行 flutter test..." -ForegroundColor Cyan
flutter test
if ($LASTEXITCODE -ne 0) {
    Write-Host "❌ 单元测试失败，构建终止。" -ForegroundColor Red
    exit $LASTEXITCODE
}

# 4. 读取并同步更新 pubspec.yaml 与 lib/constants.dart 版本号
$pubspecContent = Get-Content $pubspecPath -Raw
$constantsContent = Get-Content $constantsPath -Raw
$pubspecMatched = $pubspecContent -match "version:\s*([\d\.]+)\+(\d+)"
if (-not $pubspecMatched) {
    Write-Host "❌ 错误: 无法在 pubspec.yaml 中找到有效的版本号格式 (x.y.z+n)" -ForegroundColor Red
    exit 1
}
$oldVersionName = $Matches[1]
$oldBuildNumber = [int]$Matches[2]

$constantsMatched = $constantsContent -match "static const String appVersion = '([^']+)';"
if (-not $constantsMatched) {
    Write-Host "❌ 错误: 无法在 lib\constants.dart 中找到 AppConstants.appVersion 定义" -ForegroundColor Red
    exit 1
}
$oldAppVersion = $Matches[1]

# 构建号自动 +1
$newBuildNumber = $oldBuildNumber + 1
$newFullVersion = "$Version+$newBuildNumber"

$newPubspecContent = $pubspecContent -replace "version:\s*[\d\.]+\+\d+", "version: $newFullVersion"
$newConstantsContent = $constantsContent -replace "static const String appVersion = '[^']+';", "static const String appVersion = '$Version';"

# 写回文件 (无 BOM UTF-8，避免引入 UTF-8 BOM)
[System.IO.File]::WriteAllText((Resolve-Path $pubspecPath), $newPubspecContent, $utf8NoBom)
[System.IO.File]::WriteAllText((Resolve-Path $constantsPath), $newConstantsContent, $utf8NoBom)

Write-Host "✓ 版本号已同步更新: $oldVersionName+$oldBuildNumber -> $newFullVersion (AppConstants.appVersion: $oldAppVersion -> $Version)" -ForegroundColor Green

# 5. 执行 Flutter 构建
Write-Host "正在执行 flutter build windows --release..." -ForegroundColor Cyan

# 记录开始时间
$startTime = Get-Date

flutter build windows --release

if ($LASTEXITCODE -eq 0) {
    $endTime = Get-Date
    $duration = $endTime - $startTime
    $releaseDir = (Resolve-Path "build\windows\x64\runner\Release").Path
    Write-Host "`n★ 构建成功！" -ForegroundColor Green
    Write-Host "总耗时: $($duration.Minutes)分 $($duration.Seconds)秒"
    Write-Host "产物位置: $releaseDir" -ForegroundColor Gray
} else {
    Write-Host "`n❌ 构建失败，正在回退版本号..." -ForegroundColor Red

    # 回退 pubspec.yaml 与 lib/constants.dart 到原始值
    $oldFullVersion = "$oldVersionName+$oldBuildNumber"
    $rollbackPubspec = (Get-Content $pubspecPath -Raw) -replace "version:\s*[\d\.]+\+\d+", "version: $oldFullVersion"
    $rollbackConstants = (Get-Content $constantsPath -Raw) -replace "static const String appVersion = '[^']+';", "static const String appVersion = '$oldAppVersion';"
    [System.IO.File]::WriteAllText((Resolve-Path $pubspecPath), $rollbackPubspec, $utf8NoBom)
    [System.IO.File]::WriteAllText((Resolve-Path $constantsPath), $rollbackConstants, $utf8NoBom)

    Write-Host "✓ 版本号已回退: $oldFullVersion (AppConstants.appVersion: $oldAppVersion)" -ForegroundColor Yellow
    exit $LASTEXITCODE
}
