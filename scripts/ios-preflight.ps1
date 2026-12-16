# iOS 工程静态自检（Windows 可跑，不需要 Xcode）
#
# Windows 无法编译 iOS，但很多问题不必等 macOS runner 才发现：
# 括号/引号不配平、类型重名、资源引用缺文件、工程配置跑偏，都能在这里先拦掉。
# 真正的类型检查仍以 .github/workflows/ios-build.yml 的 macOS 编译为准。
#
# 用法：powershell -ExecutionPolicy Bypass -File scripts\ios-preflight.ps1
#       powershell -ExecutionPolicy Bypass -File scripts\ios-preflight.ps1 -Root ..\..\09_iOS

param(
    [string]$Root = ""
)

$ErrorActionPreference = "Stop"

if ([string]::IsNullOrWhiteSpace($Root)) {
    $here = Split-Path -Parent $MyInvocation.MyCommand.Path
    $Root = Join-Path (Split-Path -Parent $here) "ios"
}
if (-not (Test-Path $Root)) {
    Write-Host "找不到 iOS 工程目录：$Root" -ForegroundColor Red
    exit 2
}
$Root = (Resolve-Path $Root).Path

$errors = New-Object System.Collections.Generic.List[string]
$warns = New-Object System.Collections.Generic.List[string]

function Add-Error([string]$msg) { $script:errors.Add($msg) }
function Add-Warn([string]$msg) { $script:warns.Add($msg) }

# ---------- 1. 括号 / 引号配平 ----------
# 粗暴但有效：先去掉块注释、行注释与字符串字面量，再数括号。
function Strip-Swift([string]$text) {
    # 先剥字符串再剥注释：URL 里的 // 会把行注释规则带偏，必须先让字符串消失
    $text = [regex]::Replace($text, '(?s)"""(?:.|\n)*?"""', '""')
    $text = [regex]::Replace($text, '"(?:\\.|[^"\\])*"', '""')
    $text = [regex]::Replace($text, '(?s)/\*.*?\*/', ' ')
    $text = [regex]::Replace($text, '(?m)//.*$', ' ')
    return $text
}

$swiftFiles = Get-ChildItem -Path $Root -Recurse -Filter *.swift | Sort-Object FullName
if ($swiftFiles.Count -eq 0) {
    Add-Error "没有找到任何 .swift 文件（路径：$Root）"
}

foreach ($f in $swiftFiles) {
    $raw = Get-Content -Raw -Encoding UTF8 $f.FullName
    $t = Strip-Swift $raw
    foreach ($pair in @(@('{', '}'), @('(', ')'), @('[', ']'))) {
        $open = ([regex]::Matches($t, [regex]::Escape($pair[0]))).Count
        $close = ([regex]::Matches($t, [regex]::Escape($pair[1]))).Count
        if ($open -ne $close) {
            Add-Error ("括号不配平 {0}{1}: {2} 个，{3} 个（{4}）" -f $pair[0], $pair[1], $open, $close, $f.Name)
        }
    }
    # 行尾未闭合的普通字符串
    $quotes = ([regex]::Matches($t, '"')).Count
    if ($quotes % 2 -ne 0) {
        Add-Warn ("字符串引号数量为奇数，可能有未闭合字符串：{0}" -f $f.Name)
    }
}

# ---------- 2. 顶层类型重名 ----------
# 同一模块内两个 internal/public 类型同名会直接编译失败；private/fileprivate 允许跨文件重名。
$decls = @{}
foreach ($f in $swiftFiles) {
    $raw = Get-Content -Raw -Encoding UTF8 $f.FullName
    foreach ($m in [regex]::Matches($raw, '(?m)^(?<mods>(?:(?:public|internal|private|fileprivate|final|open|indirect)\s+|@\w+\s+)*)(?<kw>struct|enum|class|protocol|actor)\s+(?<name>\w+)')) {
        $mods = $m.Groups['mods'].Value
        $name = $m.Groups['name'].Value
        $isPrivate = $mods -match 'private|fileprivate'
        if (-not $decls.ContainsKey($name)) { $decls[$name] = @() }
        $decls[$name] += [pscustomobject]@{ File = $f.Name; Private = $isPrivate }
    }
}
foreach ($name in $decls.Keys) {
    $entries = $decls[$name]
    if ($entries.Count -le 1) { continue }
    $pub = $entries | Where-Object { -not $_.Private }
    if ($pub.Count -gt 1) {
        Add-Error ("类型重名：{0} 出现在 {1}" -f $name, (($pub | ForEach-Object { $_.File }) -join ', '))
    }
}

# ---------- 3. 资源引用是否有对应文件 ----------
$resDir = Join-Path $Root "Jidiandian\AppResources"
$resFiles = @{}
if (Test-Path $resDir) {
    Get-ChildItem -Path $resDir -File | ForEach-Object { $resFiles[$_.Name] = $true }
} else {
    Add-Error "缺少 Resources 目录：$resDir"
}

foreach ($f in $swiftFiles) {
    $raw = Get-Content -Raw -Encoding UTF8 $f.FullName
    foreach ($m in [regex]::Matches($raw, 'BundleResource\.(?:data|text)\("([^"]+)",\s*"([^"]+)"\)')) {
        $fileName = "{0}.{1}" -f $m.Groups[1].Value, $m.Groups[2].Value
        if (-not $resFiles.ContainsKey($fileName)) {
            Add-Error ("代码里读了 {0}，但 Resources 里没有这个文件（{1}）" -f $fileName, $f.Name)
        }
    }
}

foreach ($required in @("map-land.svg", "map-nanhai.svg", "coords.json", "airports.txt", "scenic.txt", "map-prov.svg", "map-land-light.png", "map-land-dark.png")) {
    if (-not $resFiles.ContainsKey($required)) {
        Add-Error "AppResources 缺少必需资源：$required"
    }
}

# ---------- 4. 工程配置 ----------
$yml = Join-Path $Root "project.yml"
if (-not (Test-Path $yml)) {
    Add-Error "缺少 project.yml（XcodeGen 无法生成工程）"
} else {
    $y = Get-Content -Raw -Encoding UTF8 $yml
    if ($y -notmatch 'TARGETED_DEVICE_FAMILY:\s*"?1"?') {
        Add-Error "project.yml 里 TARGETED_DEVICE_FAMILY 不是 1（会带上 iPad）"
    }
    if ($y -notmatch 'IPHONEOS_DEPLOYMENT_TARGET:\s*"?16') {
        Add-Warn "project.yml 的最低 iOS 版本不是 16.x，请确认是否有意调整"
    }
    foreach ($anchor in @("sources:", "info:")) {
        if ($y -notmatch [regex]::Escape($anchor)) { Add-Error "project.yml 缺少 $anchor 段" }
    }
}

# ---------- 5. 入口检查 ----------
$appEntry = Get-ChildItem -Path $Root -Recurse -Filter *.swift |
    Where-Object { (Get-Content -Raw -Encoding UTF8 $_.FullName) -match '@main' }
if (-not $appEntry) { Add-Error "找不到带 @main 的 App 入口文件" }

# ---------- 输出 ----------
Write-Host ""
Write-Host ("扫描目录：{0}" -f $Root)
Write-Host ("Swift 文件：{0} 个，资源文件：{1} 个" -f $swiftFiles.Count, $resFiles.Count)
Write-Host ""

if ($warns.Count -gt 0) {
    Write-Host ("警告 {0} 条：" -f $warns.Count) -ForegroundColor Yellow
    $warns | ForEach-Object { Write-Host ("  ! " + $_) -ForegroundColor Yellow }
    Write-Host ""
}

if ($errors.Count -gt 0) {
    Write-Host ("错误 {0} 条：" -f $errors.Count) -ForegroundColor Red
    $errors | ForEach-Object { Write-Host ("  x " + $_) -ForegroundColor Red }
    Write-Host ""
    Write-Host "静态自检未通过：先修这些，再推送到 GitHub 让 macOS runner 做真实编译。" -ForegroundColor Red
    exit 1
}

Write-Host "静态自检通过。下一步：推送到 GitHub 触发 build-ios，或到 Mac 上 xcodegen generate 后编译。" -ForegroundColor Green
exit 0
