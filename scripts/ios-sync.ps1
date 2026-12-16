# 把工作区的 iOS 工程同步进发布仓库（供 GitHub Actions 的 macOS runner 编译）
#
# Windows 上没有 Xcode，编译只能交给云端 macOS。这个脚本负责把
# f:\迹点点v5\09_iOS 镜像到 <repo>\ios，并跑一遍静态自检。
#
# 用法：powershell -ExecutionPolicy Bypass -File scripts\ios-sync.ps1
#       powershell -ExecutionPolicy Bypass -File scripts\ios-sync.ps1 -Source "F:\迹点点v5\09_iOS"

param(
    [string]$Source = "",
    [switch]$SkipCheck
)

$ErrorActionPreference = "Stop"

$here = Split-Path -Parent $MyInvocation.MyCommand.Path
$repo = Split-Path -Parent $here

if ([string]::IsNullOrWhiteSpace($Source)) {
    # 工作区 f:\迹点点v5 与发布仓库 02_发布仓库\迹点点v5-release 相隔两级
    $Source = Join-Path (Split-Path -Parent (Split-Path -Parent $repo)) "09_iOS"
}
if (-not (Test-Path $Source)) {
    Write-Host "找不到 iOS 源码目录：$Source" -ForegroundColor Red
    exit 2
}
$Source = (Resolve-Path $Source).Path
$Target = Join-Path $repo "ios"

Write-Host ("同步：{0}" -f $Source)
Write-Host ("    → {0}" -f $Target)

# /MIR 镜像：删掉仓库里多出来的旧文件，避免已删代码留在 CI 里继续编译
$null = robocopy $Source $Target /MIR /NFL /NDL /NJH /NJS /NP /XD build build-release artifacts .git 发布产物 /XF *.zip
if ($LASTEXITCODE -ge 8) {
    Write-Host "robocopy 失败（exit $LASTEXITCODE）" -ForegroundColor Red
    exit 1
}

if (-not $SkipCheck) {
    Write-Host ""
    & (Join-Path $here "ios-preflight.ps1") -Root $Target
    if ($LASTEXITCODE -ne 0) { exit $LASTEXITCODE }
}

Write-Host ""
Write-Host "同步完成。提交后推送即触发 build-ios：" -ForegroundColor Green
Write-Host "  git add --sparse ios scripts .github/workflows/ios-build.yml"
Write-Host "  git commit -m `"ci(ios): macOS runner 编译 iOS 工程`""
Write-Host "  git push origin main"
