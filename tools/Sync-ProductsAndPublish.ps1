param(
    [string]$GitHubOwner = "Qingyumin",
    [string]$PortalDomain = "https://qingyumin.github.io",
    [switch]$PushToGitHub
)

$ErrorActionPreference = 'Stop'

$hubRoot   = Split-Path -Parent $PSScriptRoot
$dshOutput = Split-Path -Parent $hubRoot
$supplyOut = "D:\Project-XERP\xerp-pp-vscode\supply-harness\output"
$signPriv  = Join-Path $dshOutput "swiftclean\build\signing\release-signing-private.xml"

$assetsProdDir = Join-Path $hubRoot "assets\products"
$releasesRoot  = Join-Path $hubRoot "releases"
New-Item -ItemType Directory -Path $assetsProdDir -Force | Out-Null
New-Item -ItemType Directory -Path $releasesRoot -Force | Out-Null

function Get-FileSha256Upper([string]$path) {
    if (-not (Test-Path -LiteralPath $path)) { return "" }
    return (Get-FileHash -LiteralPath $path -Algorithm SHA256).Hash.ToUpperInvariant()
}

function Get-RsaSignature([string]$productId, [string]$version, [string]$sha256Upper) {
    if (-not (Test-Path -LiteralPath $signPriv) -or [string]::IsNullOrWhiteSpace($sha256Upper)) {
        return ""
    }
    $payload = "{0}|{1}|{2}" -f $productId.ToLowerInvariant(), $version.Trim(), $sha256Upper.Trim().ToUpperInvariant()
    $bytes = [System.Text.Encoding]::UTF8.GetBytes($payload)
    $rsa = New-Object System.Security.Cryptography.RSACryptoServiceProvider
    $rsa.FromXmlString([System.IO.File]::ReadAllText($signPriv, [System.Text.Encoding]::UTF8))
    $sha = New-Object System.Security.Cryptography.SHA256Managed
    $sig = [Convert]::ToBase64String($rsa.SignData($bytes, $sha))
    $sha.Dispose()
    $rsa.Dispose()
    return $sig
}

function Copy-SafeAsset([string]$src, [string]$destName) {
    if (Test-Path -LiteralPath $src) {
        $dst = Join-Path $assetsProdDir $destName
        Copy-Item -LiteralPath $src -Destination $dst -Force
        return "./assets/products/$destName"
    }
    return ""
}

Write-Host "[1/4] Syncing real product icons, captures, and SwiftClean single-file payload..." -ForegroundColor Cyan

# 1. Stage SwiftClean single-file binary + graphical user manual directly for 0.5s CDN download & self-update
$scDir = Join-Path $releasesRoot "swiftclean"
New-Item -ItemType Directory -Path $scDir -Force | Out-Null
$scExeSrc = Join-Path $dshOutput "swiftclean\dist\SwiftClean.exe"
$scExeDst = Join-Path $scDir "SwiftClean.exe"
Copy-Item -LiteralPath $scExeSrc -Destination $scExeDst -Force
$scSha256 = Get-FileSha256Upper $scExeDst
$scSize   = (Get-Item -LiteralPath $scExeDst).Length

$scDocsDir = Join-Path $dshOutput "swiftclean\docs"
$scManualSrc = Get-ChildItem -Path $scDocsDir -Filter "*.html" -ErrorAction SilentlyContinue | Select-Object -First 1
if ($scManualSrc) {
    Copy-Item -LiteralPath $scManualSrc.FullName -Destination (Join-Path $scDir "manual.html") -Force
    Copy-Item -LiteralPath $scManualSrc.FullName -Destination (Join-Path $scDir $scManualSrc.Name) -Force
}
$scLiteZipSrc = Join-Path $dshOutput "swiftclean\release\SwiftClean_v8.7.1_Lite.zip"
if (Test-Path -LiteralPath $scLiteZipSrc) {
    Get-ChildItem -Path $scDir -Filter "SwiftClean_v8.*_Lite.zip" -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -ne "SwiftClean_v8.7.1_Lite.zip" } |
        Remove-Item -Force -ErrorAction SilentlyContinue
    Copy-Item -LiteralPath $scLiteZipSrc -Destination (Join-Path $scDir "SwiftClean_v8.7.1_Lite.zip") -Force
}
if (Test-Path -LiteralPath (Join-Path $scDocsDir "images")) {
    New-Item -ItemType Directory -Path (Join-Path $scDir "images") -Force | Out-Null
    Copy-Item -Path (Join-Path $scDocsDir "images\*") -Destination (Join-Path $scDir "images") -Recurse -Force
}

# 2. Copy real logos and desktop screenshots
$scIcon   = Copy-SafeAsset (Join-Path $dshOutput "swiftclean\assets\logo-color-128.png") "swiftclean-icon.png"
$scScreen = Copy-SafeAsset (Join-Path $dshOutput "swiftclean\docs\images\01_main_clean_live.png") "swiftclean-screen.png"

$ilIcon   = Copy-SafeAsset (Join-Path $supplyOut "inkloom\assets\inkloom-transparent.png") "inkloom-icon.png"
$ilScreen = Copy-SafeAsset (Join-Path $supplyOut "inkloom\docs\images\inkloom-3.1-hero.png") "inkloom-screen.png"

$ikDir    = Join-Path $releasesRoot "inklet"
New-Item -ItemType Directory -Path $ikDir -Force | Out-Null
$ikZipSrc = Join-Path $dshOutput "inklet\release\Inklet-0.11.25-Windows-x64.zip"
$ikZipDst = Join-Path $ikDir "Inklet-0.11.25-Windows-x64.zip"
if (Test-Path -LiteralPath $ikZipSrc) {
    Get-ChildItem -Path $ikDir -Filter "Inklet-*-Windows-x64.zip" -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -notin @("Inklet-0.11.25-Windows-x64.zip", "Inklet-0.11.24-Windows-x64.zip") } |
        Remove-Item -Force -ErrorAction SilentlyContinue
    Copy-Item -LiteralPath $ikZipSrc -Destination $ikZipDst -Force
}
$ikIcon   = Copy-SafeAsset (Join-Path $dshOutput "inklet\assets\inklet.png") "inklet-icon.png"
$ikScreen = Copy-SafeAsset (Join-Path $dshOutput "inklet\open-source\docs\images\reader-overview.png") "inklet-screen.png"
$ikSha256 = Get-FileSha256Upper $ikZipDst
$ikSize   = if (Test-Path -LiteralPath $ikZipDst) { (Get-Item -LiteralPath $ikZipDst).Length } else { 0 }

$itDir = Join-Path $releasesRoot "intext"
New-Item -ItemType Directory -Path $itDir -Force | Out-Null
$itExeSrc = Join-Path $dshOutput "intext\intext.exe"
$itExeDst = Join-Path $itDir "intext.exe"
if (Test-Path -LiteralPath $itExeSrc) {
    Copy-Item -LiteralPath $itExeSrc -Destination $itExeDst -Force
    Copy-Item -LiteralPath $itExeSrc -Destination (Join-Path $itDir "intext-v2.2.0.exe") -Force
}
$itSetupSrc = Join-Path $dshOutput "intext\release\InText-v2.2.0-Setup.exe"
if (Test-Path -LiteralPath $itSetupSrc) {
    Copy-Item -LiteralPath $itSetupSrc -Destination (Join-Path $itDir "InText-v2.2.0-Setup.exe") -Force
}
$itPortSrc = Join-Path $dshOutput "intext\release\InText-v2.2.0-Portable.zip"
if (Test-Path -LiteralPath $itPortSrc) {
    Get-ChildItem -Path $itDir -Filter "InText-v*-Portable.zip" -ErrorAction SilentlyContinue |
        Where-Object { $_.Name -ne "InText-v2.2.0-Portable.zip" } |
        Remove-Item -Force -ErrorAction SilentlyContinue
    Copy-Item -LiteralPath $itPortSrc -Destination (Join-Path $itDir "InText-v2.2.0-Portable.zip") -Force
}
$itIcon   = Copy-SafeAsset (Join-Path $dshOutput "intext\src-tauri\icons\128x128.png") "intext-icon.png"
$itScreen = Copy-SafeAsset (Join-Path $dshOutput "intext\screenshots\m19_01_ebook_epub_toc_live.png") "intext-screen.png"
$itSha256 = Get-FileSha256Upper $itExeDst
$itSize   = if (Test-Path -LiteralPath $itExeDst) { (Get-Item -LiteralPath $itExeDst).Length } else { 0 }

$fmIcon   = Copy-SafeAsset (Join-Path $supplyOut "formagic\assets\logo.png") "formagic-icon.png"
$fmScreen = Copy-SafeAsset (Join-Path $supplyOut "formagic\docs\images\workbench-overview.png") "formagic-screen.png"

$ffIcon   = Copy-SafeAsset (Join-Path $supplyOut "figfig\assets\figfig-light.png") "figfig-icon.png"

$cdnBase = "https://cdn.jsdelivr.net/gh/$GitHubOwner/$GitHubOwner.github.io@main"
$today   = (Get-Date).ToString("yyyy-MM-dd")

# 3. Unified Product Suite Registry (add any 7th/8th future app here or drop a JSON file to auto-publish!)
$products = @(
    [ordered]@{
        id             = "swiftclean"
        name           = "敏清 SwiftClean"
        series         = "system"
        seriesLabel    = "系统与检索"
        latestVersion  = "8.7.1"
        publishedAt    = $today
        platform       = "Windows 10 / 11 x64"
        footprint      = ("{0:N1} KB 单文件免安装" -f ($scSize / 1024.0))
        license        = "永久免费 · 开源白名单共识"
        tagline        = "极快 · 极准 · 极全 · 极轻 · 零残留的系统盘与数据盘全栈空间治理工具"
        summary        = ("严格基于开源社区验证白名单清理 C 盘缓存，新增 D:/E: 非系统盘只读空间分析与免扰白名单，内置 9 重反向防误删铁锁、跨盘后悔隔离仓原路归位、全盘巨兽透视与系统库软链搬迁，客户端体积仅 {0:N0} KB，支持联网 RSA 验签 1 秒免装热升级。" -f ($scSize / 1024.0))
        icon           = $scIcon
        screenshot     = $scScreen
        downloadUrl    = "$PortalDomain/releases/swiftclean/SwiftClean.exe"
        directFallback = "./releases/swiftclean/SwiftClean.exe"
        repoUrl        = "https://github.com/$GitHubOwner/swiftclean"
        manualUrl      = "./releases/swiftclean/manual.html"
        feedUrl        = "$cdnBase/releases/swiftclean/version.json"
        sha256         = $scSha256
        sizeBytes      = $scSize
        autoUpdateMode = "内置多源探针 + RSA-2048 验签 1 秒单文件自替换"
        changelog      = @(
            "升级图文手册在线/离线智能双模路由：单文件版本一键直达官网高清截图 + GIF 动图手册（零本地临时残留、零裂图），完整便携包自动识别同目录离线版",
            "核心单文件进一步精简瘦身至 767.5 KB（压缩包仅 404 KB），同步校对内置 6 章离线速查字典与 9 重反向防误删铁锁说明",
            "保留启动主动纸感版本升级卡片、多源实时防旧缓存更新探针与 RSA-2048 签名核验，全量通过 67/67 隔离靶场与真机验证"
        )
    },
    [ordered]@{
        id             = "inkloom"
        name           = "Inkloom 墨图"
        series         = "ink"
        seriesLabel    = "Ink 知识与写作"
        latestVersion  = "4.2.0"
        publishedAt    = "2026-11-29"
        platform       = "Windows 10 / 11 x64"
        footprint      = "便携免安装 · MIT 开源"
        license        = "MIT License"
        tagline        = "一念落笔，万象成图 · 本地优先的个人知识管理、学术研读与长篇创作工作台"
        summary        = "以本地纯文本 Markdown 文件夹为唯一数据真源，融合清透双栏书卷写作、Dataview 原位查询、全维双链星图寻路、Excalidraw 空间白板、PDF/EPUB 框选精读、Karpathy 知识编译与 Anki 记忆闪卡。"
        icon           = $ilIcon
        screenshot     = $ilScreen
        downloadUrl    = "$PortalDomain/releases/inkloom/Inkloom-4.2.0-Windows-x64.zip"
        directFallback = "$cdnBase/releases/inkloom/Inkloom-4.2.0-Windows-x64.zip"
        repoUrl        = "https://github.com/$GitHubOwner/inkloom"
        manualUrl      = "$PortalDomain/inkloom/#features"
        feedUrl        = "$cdnBase/releases/inkloom/version.json"
        sha256         = ""
        sizeBytes      = 0
        autoUpdateMode = "统一静态 version.json 清单订阅 + CDN 分发"
        changelog      = @(
            "清透双栏书卷写作舞台，支持 CM6 源码栏双链预览、SVG 思维导图与四版式离线金句卡",
            "内置万象知识星图双向 BFS 寻路、多维属性数据库看板与 Obsidian .canvas 互通白板",
            "支持 OneNote 离线高保真迁入、Windows 原生 OCR 知识编译与 EPUB/DOCX/PDF 出版"
        )
    },
    [ordered]@{
        id             = "inklet"
        name           = "Inklet 墨点"
        series         = "ink"
        seriesLabel    = "Ink 知识与写作"
        latestVersion  = "0.11.25"
        publishedAt    = $today
        platform       = "Windows 10 / 11 x64"
        footprint      = ("{0:N2} MB 轻量便携包 · MIT 开源" -f ($ikSize / 1048576.0))
        license        = "MIT / Apache-2.0"
        tagline        = "智能粘贴转Markdown、挂载文件夹目录树、GFM表格胶囊、全局命令面板与字数浮窗、PDF纸张页码与自动目录、内嵌图提取与孤立资产清理"
        summary        = "轻快落笔，顺手成文。0.11.25 升级 HTML/Excel 智能富文本粘贴转 GFM Markdown、全词与正则捕获组替换及跨文档全文检索、原生挂载本地文件夹懒加载目录树、GFM 表格悬浮列对齐胶囊、Ctrl+Shift+P 全局命令面板与详细字数统计浮窗、PDF/Word 纸张方向页边距与自动目录、一键提取内嵌 Base64 图片与孤立图片清理，并修复状态栏长字数显示间距。"
        icon           = $ikIcon
        screenshot     = $ikScreen
        downloadUrl    = "$PortalDomain/releases/inklet/Inklet-0.11.25-Windows-x64.zip"
        directFallback = "$cdnBase/releases/inklet/Inklet-0.11.25-Windows-x64.zip"
        portableUrl    = "$PortalDomain/releases/inklet/Inklet-0.11.25-Windows-x64.zip"
        repoUrl        = "https://github.com/$GitHubOwner/inklet-windows"
        manualUrl      = "$PortalDomain/inklet/#capabilities"
        feedUrl        = "$cdnBase/releases/inklet/version.json"
        sha256         = $ikSha256
        sizeBytes      = $ikSize
        autoUpdateMode = "启动自动弹窗 + 软件说明双行更新控件 + RSA-2048 验签原地热替换"
        changelog      = @(
            '新增网页/飞书/Word/Excel 智能富文本粘贴转 GFM Markdown（Ctrl+Shift+V 纯文本粘贴）、全词与正则 $1..$9 捕获组替换及跨文档全文检索',
            '新增原生「挂载文件夹」懒加载目录树（支持右键新建/重命名/删除）、GFM 表格悬浮列对齐胶囊、Ctrl+Shift+P 全局命令面板与 # 章节直达、底部字数统计浮窗（修复大字数与 UTF-8 间距重叠）',
            '新增 PDF/Word 纸张幅面/横纵方向/三档页边距/页眉页脚页码与首部自动生成目录，支持一键提取内嵌 Base64 图片与扫描清理孤立未引用图片，以及源码行号/拼写开关、Alt+↑/↓ 行移动与成对符号包裹选区'
        )
    },
    [ordered]@{
        id             = "intext"
        name           = "字里 InText"
        series         = "system"
        seriesLabel    = "系统与检索"
        latestVersion  = "2.2.0"
        publishedAt    = $today
        platform       = "Windows 10 / 11 x64"
        footprint      = ("{0:N1} MB 原生 Rust 便携版" -f ($itSize / 1048576.0))
        license        = "永久免费 · 纯本地离线零上传"
        tagline        = "双胶囊独立直达：左侧毫秒级文件名简拼速搜，右侧字级全文 / OCR / 电子书 / 邮件归档极速深搜"
        summary        = "基于 GramBit 位片矩阵与 HoloSig 转置块签名双引擎，40 万+ 文件名拼音检索 < 0.2ms，64B 紧凑内存池省 69.5% RAM，缓存体积仅为源文档 3%~6%；纯 Rust 原生支持新旧版 Office (.doc/.xls/.ppt)、PDF/扫描件离线 OCR、电子书 (.epub/.mobi/.azw3)、网页归档 (.mhtml)、邮件 (.eml/.msg) 与加密压缩包免解压穿透，内置 RSA-2048 验签在线热更新。"
        icon           = $itIcon
        screenshot     = $itScreen
        downloadUrl    = "$PortalDomain/releases/intext/intext.exe"
        directFallback = "./releases/intext/intext.exe"
        setupUrl       = "$PortalDomain/releases/intext/InText-v2.2.0-Setup.exe"
        portableUrl    = "$PortalDomain/releases/intext/InText-v2.2.0-Portable.zip"
        repoUrl        = "https://github.com/$GitHubOwner/intext"
        manualUrl      = "./intext/#features"
        feedUrl        = "$cdnBase/releases/intext/version.json"
        sha256         = $itSha256
        sizeBytes      = $itSize
        autoUpdateMode = "内置多源免代理探针 + RSA-2048 & SHA-256 验签热更新"
        changelog      = @(
            "M20 在线热更新与独立发布页版：内置多源免代理 OTA 探针（GitHub Pages + jsDelivr + Fastly 自动故障转移）与纯 Rust 原生 RSA-2048 + SHA-256 双重防篡改校验",
            "同步上线「字里 InText」黑金粒子动态感独立官方发布页 (/intext/)，涵盖双舱交互检索演示、全格式能力矩阵与三形态直连下载",
            "全格式零依赖流式直读：覆盖 EPUB/MOBI/AZW3 电子书章节树、MHTML 离线网页、Word/Excel/PPT 97-2003、EML/MSG 邮件内嵌附件及 AES-256 加密归档穿透"
        )
    },
    [ordered]@{
        id             = "formagic"
        name           = "妙排 Formagic"
        series         = "studio"
        seriesLabel    = "排版与设计"
        latestVersion  = "1.1.0"
        publishedAt    = "2026-11-29"
        platform       = "Windows 10 / 11 x64"
        footprint      = "单目录便携客户端 · MIT 开源"
        license        = "MIT License"
        tagline        = "一稿成章，落笔成排 · 微信公众号深度创作、PPT 方案提炼与杂志级内联排版工作台"
        summary        = "无需配置 Node 或 Python 环境，内置精选杂志级五角色色彩主题生成器、去 AI 腔润色、一稿双排（公众号全内联 HTML + 小红书分页图文卡片）以及公众号草稿箱直推能力。"
        icon           = $fmIcon
        screenshot     = $fmScreen
        downloadUrl    = "$PortalDomain/releases/formagic/Formagic-1.1.0-Windows-x64.zip"
        directFallback = "$cdnBase/releases/formagic/Formagic-1.1.0-Windows-x64.zip"
        repoUrl        = "https://github.com/$GitHubOwner/formagic"
        manualUrl      = "$PortalDomain/formagic/#features"
        feedUrl        = "$cdnBase/releases/formagic/version.json"
        sha256         = ""
        sizeBytes      = 0
        autoUpdateMode = "统一静态 version.json 清单订阅 + CDN 分发"
        changelog      = @(
            "支持 Markdown 一键渲染为微信公众号零外部样式丢失的全内联杂志级 HTML",
            "内置 PPT/PDF 方案原页提炼与一稿双排小红书竖版多图卡片自动分页导出",
            "免环境配置桌面便携包，双击 Formagic.exe 即可本地离线排版创作"
        )
    },
    [ordered]@{
        id             = "figfig"
        name           = "FigFig"
        series         = "studio"
        seriesLabel    = "排版与设计"
        latestVersion  = "1.0.0"
        publishedAt    = "2026-11-29"
        platform       = "Windows 10 / 11 x64"
        footprint      = "本地只读解析器 + MCP Server · MIT"
        license        = "MIT License"
        tagline        = "本地设计，轻快查看 · 零云端登录的本地 .fig / .deck 极速只读查看器与 MCP 桥接服务"
        summary        = "采用操作系统级只读文件流与 SHA-256 原稿防改核验，离线毫秒级解码 .fig / .deck 设计归档，支持图层尺寸测量、矢量 SVG / 高清 PNG 提取，并通过标准 MCP 2024-11-05 协议供 AI 编程工具直接读取规格。"
        icon           = $ffIcon
        screenshot     = ""
        downloadUrl    = "$PortalDomain/releases/figfig/FigFig-1.0.0-Windows-x64.zip"
        directFallback = "$cdnBase/releases/figfig/FigFig-1.0.0-Windows-x64.zip"
        repoUrl        = "https://github.com/$GitHubOwner/figfig"
        manualUrl      = "$PortalDomain/figfig/#features"
        feedUrl        = "$cdnBase/releases/figfig/version.json"
        sha256         = ""
        sizeBytes      = 0
        autoUpdateMode = "统一静态 version.json 清单订阅 + CDN 分发"
        changelog      = @(
            "纯本地 Kiwi 二进制解码与实例作用域 SVG 合成预览，100% 物理只读不改源设计稿",
            "内置标准 MCP 2024-11-05 Stdio 服务，供 VS Code Copilot / Claude / Cursor 读取图层规格",
            "支持离线一键导出矢量 SVG、高清倍图 PNG 与原尺寸离线 HTML 标注页"
        )
    }
)

Write-Host "[2/4] Generating per-product RSA-2048 signed version.json feeds..." -ForegroundColor Cyan

foreach ($p in $products) {
    $pDir = Join-Path $releasesRoot $p.id
    New-Item -ItemType Directory -Path $pDir -Force | Out-Null

    $sig = Get-RsaSignature -productId $p.id -version $p.latestVersion -sha256Upper $p.sha256
    $p["rsaSignature"] = $sig

    $verManifest = [ordered]@{
        productId      = $p.id
        name           = $p.name
        latestVersion  = $p.latestVersion
        minVersion     = "0.11.0"
        publishedAt    = $p.publishedAt
        summary        = $p.tagline
        downloadUrl    = $p.downloadUrl
        exeUrl         = $p.downloadUrl
        fallbackUrl    = if ($p.id -eq "swiftclean") { "https://cdn.jsdelivr.net/gh/$GitHubOwner/$GitHubOwner.github.io@main/releases/swiftclean/SwiftClean.exe" } elseif ($p.id -eq "intext") { "https://cdn.jsdelivr.net/gh/$GitHubOwner/$GitHubOwner.github.io@main/releases/intext/intext.exe" } elseif ($p.id -eq "inklet") { "https://cdn.jsdelivr.net/gh/$GitHubOwner/$GitHubOwner.github.io@main/releases/inklet/Inklet-$($p.latestVersion)-Windows-x64.zip" } else { $p.directFallback }
        fallbackExeUrl = if ($p.id -eq "swiftclean") { "https://cdn.jsdelivr.net/gh/$GitHubOwner/$GitHubOwner.github.io@main/releases/swiftclean/SwiftClean.exe" } elseif ($p.id -eq "intext") { "https://cdn.jsdelivr.net/gh/$GitHubOwner/$GitHubOwner.github.io@main/releases/intext/intext.exe" } elseif ($p.id -eq "inklet") { "https://cdn.jsdelivr.net/gh/$GitHubOwner/$GitHubOwner.github.io@main/releases/inklet/Inklet-$($p.latestVersion)-Windows-x64.zip" } else { $p.directFallback }
        setupUrl       = if ($p.Contains("setupUrl")) { $p.setupUrl } else { "" }
        portableUrl    = if ($p.Contains("portableUrl")) { $p.portableUrl } else { "" }
        webUrl         = "$PortalDomain/$($p.id)/"
        sizeBytes      = $p.sizeBytes
        sha256         = $p.sha256
        rsaSignature   = $sig
        notes          = $p.changelog
        changelog      = $p.changelog
    }

    $verPath = Join-Path $pDir "version.json"
    $verJson = $verManifest | ConvertTo-Json -Depth 6
    [System.IO.File]::WriteAllText($verPath, $verJson, (New-Object System.Text.UTF8Encoding($false)))
    Write-Host ("  -> Feed ready: releases/{0}/version.json (v{1})" -f $p.id, $p.latestVersion) -ForegroundColor Green
}

Write-Host "[3/4] Enforcing private release isolation (removing public catalog.json)..." -ForegroundColor Cyan

$catalogPath = Join-Path $releasesRoot "catalog.json"
if (Test-Path -LiteralPath $catalogPath) {
    Remove-Item -LiteralPath $catalogPath -Force
}
[System.IO.File]::WriteAllText((Join-Path $hubRoot ".nojekyll"), "", (New-Object System.Text.UTF8Encoding($false)))

Write-Host "  -> Isolated per-product feeds ready ($($products.Count) products, public catalog.json removed)" -ForegroundColor Green

if ($PushToGitHub) {
    Write-Host "[4/4] Committing and pushing to GitHub Pages ($GitHubOwner/$GitHubOwner.github.io)..." -ForegroundColor Cyan
    if (-not (Test-Path -LiteralPath (Join-Path $hubRoot ".git"))) {
        git -C $hubRoot init -b main
        git -C $hubRoot remote add origin "https://github.com/$GitHubOwner/$GitHubOwner.github.io.git"
    }
    git -C $hubRoot config user.name $GitHubOwner
    git -C $hubRoot config user.email "vincent_sap@163.com"
    git -C $hubRoot add -A
    git -C $hubRoot commit -m ("chore(release): sync studio catalog & update feeds ({0})" -f $today)
    git -C $hubRoot push -u origin main
    Write-Host "  -> Published live to https://qingyumin.github.io/ and jsDelivr CDN!" -ForegroundColor Green
} else {
    Write-Host "[4/4] Local staging complete. Run with -PushToGitHub to publish live." -ForegroundColor Yellow
}
