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

$ikIcon   = Copy-SafeAsset (Join-Path $supplyOut "inklet\app\dist\inklet.png") "inklet-icon.png"
$ikScreen = Copy-SafeAsset (Join-Path $supplyOut "inklet\promo\wechat\images\guide-overview.png") "inklet-screen.png"

$itScreen = Copy-SafeAsset (Join-Path $dshOutput "intext\screenshots\ui_v3_everything_mode.png") "intext-screen.png"
$itExe    = Join-Path $dshOutput "intext\release\InText-v1.2.0-Portable.zip"
$itSha256 = Get-FileSha256Upper $itExe
if ([string]::IsNullOrWhiteSpace($itSha256)) { $itSha256 = "5BB2937C6F1953A70D31AB7E0F9E3A9349D91321119B48263D715175DB7253D5" }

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
        downloadUrl    = "https://github.com/$GitHubOwner/inkloom/releases/latest"
        directFallback = "https://github.com/$GitHubOwner/inkloom/releases/tag/v4.2.0"
        repoUrl        = "https://github.com/$GitHubOwner/inkloom"
        manualUrl      = "https://github.com/$GitHubOwner/inkloom/blob/main/docs/USER-MANUAL.md"
        feedUrl        = "$cdnBase/releases/inkloom/version.json"
        sha256         = ""
        sizeBytes      = 0
        autoUpdateMode = "统一静态 version.json 清单订阅 + GitHub Releases 分发"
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
        latestVersion  = "0.11.18"
        publishedAt    = "2026-11-29"
        platform       = "Windows x64 / macOS"
        footprint      = "WebView2 轻量便携包 · MIT 开源"
        license        = "MIT / Apache-2.0"
        tagline        = "安静纯粹的本地离线 Markdown 阅读、书刊级排版与有声朗读桌面编辑器"
        summary        = "提供源码 / 双栏 / 阅读三段式胶囊切换、正文与标题等五类独立字体预设（经典书刊 / 现代清晰 / 人文古籍 / 温润手稿）、最高 1920px 自适应宽屏大表渲染与 16 款离线有声书朗读音色。"
        icon           = $ikIcon
        screenshot     = $ikScreen
        downloadUrl    = "https://github.com/$GitHubOwner/inklet-windows/releases/latest"
        directFallback = "https://github.com/$GitHubOwner/inklet-macos"
        repoUrl        = "https://github.com/$GitHubOwner/inklet-windows"
        manualUrl      = "https://github.com/$GitHubOwner/inklet-windows/blob/main/QUICKSTART.md"
        feedUrl        = "$cdnBase/releases/inklet/version.json"
        sha256         = ""
        sizeBytes      = 0
        autoUpdateMode = "统一静态 version.json 清单订阅（Windows & macOS 双端仓库）"
        changelog      = @(
            "升级三段式视图切换胶囊、书刊级 H1~H4 排版阶梯与目录章节即时过滤折叠树",
            "新增五类内容独立字体配置、四套书刊字体预设与右上角非挤压悬浮查找栏",
            "同步维护 Windows 端 (inklet-windows) 与 macOS 端 (inklet-macos) 离线仓库"
        )
    },
    [ordered]@{
        id             = "intext"
        name           = "字里 InText"
        series         = "system"
        seriesLabel    = "系统与检索"
        latestVersion  = "1.2.0"
        publishedAt    = "2026-11-29"
        platform       = "Windows 10 / 11 x64"
        footprint      = "6.7 MB 原生 Rust 便携版"
        license        = "免费桌面工具"
        tagline        = "双胶囊独立直达：左侧毫秒级文件名拼音速搜，右侧字级正文 / OCR / 压缩包极速深搜"
        summary        = "基于 GramBit 位片矩阵与 HoloSig 转置块签名引擎，40 万+ 文件名拼音检索 < 0.6ms，缓存体积仅为源文档 3%~6%；支持系统内置离线图片 OCR、免解压穿透 .zip/.7z/.rar 与全局 Alt+Space 秒开悬浮窗。"
        icon           = ""
        screenshot     = $itScreen
        downloadUrl    = "https://github.com/$GitHubOwner/intext/releases/latest"
        directFallback = "https://github.com/$GitHubOwner"
        repoUrl        = "https://github.com/$GitHubOwner/intext"
        manualUrl      = "https://github.com/$GitHubOwner"
        feedUrl        = "$cdnBase/releases/intext/version.json"
        sha256         = $itSha256
        sizeBytes      = 0
        autoUpdateMode = "统一静态 version.json 清单订阅"
        changelog      = @(
            "双引擎物理分舱：NTFS 文件名零膨胀简拼速搜 + HoloSig 字级全文毫秒级精准召回",
            "支持零依赖原生 Markdown [渲染 | 代码] 双模高亮预览与折叠态双击自动展开详情",
            "直连 Windows 原生离线 OCR 与免解压压缩包流式全文检索，零第三方模型膨胀"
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
        downloadUrl    = "https://github.com/$GitHubOwner/formagic/releases/latest"
        directFallback = "https://github.com/$GitHubOwner/formagic/releases/tag/v1.1.0"
        repoUrl        = "https://github.com/$GitHubOwner/formagic"
        manualUrl      = "https://github.com/$GitHubOwner/formagic/blob/main/docs/USER-MANUAL.md"
        feedUrl        = "$cdnBase/releases/formagic/version.json"
        sha256         = ""
        sizeBytes      = 0
        autoUpdateMode = "统一静态 version.json 清单订阅 + GitHub Releases 分发"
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
        downloadUrl    = "https://github.com/$GitHubOwner/figfig/releases/latest"
        directFallback = "https://github.com/$GitHubOwner/figfig"
        repoUrl        = "https://github.com/$GitHubOwner/figfig"
        manualUrl      = "https://github.com/$GitHubOwner/figfig#readme"
        feedUrl        = "$cdnBase/releases/figfig/version.json"
        sha256         = ""
        sizeBytes      = 0
        autoUpdateMode = "统一静态 version.json 清单订阅 + GitHub Releases 分发"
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
        publishedAt    = $p.publishedAt
        summary        = $p.tagline
        exeUrl         = $p.downloadUrl
        fallbackExeUrl = if ($p.id -eq "swiftclean") { "https://raw.githubusercontent.com/$GitHubOwner/$GitHubOwner.github.io/main/releases/swiftclean/SwiftClean.exe" } else { $p.directFallback }
        webUrl         = if ($p.id -eq "swiftclean") { "$PortalDomain/swiftclean/" } else { "$PortalDomain/#$($p.id)" }
        repoUrl        = $p.repoUrl
        sizeBytes      = $p.sizeBytes
        sha256         = $p.sha256
        rsaSignature   = $sig
        changelog      = $p.changelog
    }

    $verPath = Join-Path $pDir "version.json"
    $verJson = $verManifest | ConvertTo-Json -Depth 6
    [System.IO.File]::WriteAllText($verPath, $verJson, (New-Object System.Text.UTF8Encoding($false)))
    Write-Host ("  -> Feed ready: releases/{0}/version.json (v{1})" -f $p.id, $p.latestVersion) -ForegroundColor Green
}

Write-Host "[3/4] Writing master catalog.json for website & multi-app sync..." -ForegroundColor Cyan

$catalog = [ordered]@{
    studio        = "达芬奇Vincent · 本地优先原生软件发布中心"
    githubOwner   = $GitHubOwner
    authorEmail   = "vincent_sap@163.com"
    authorWeChat  = "seveniear_7"
    portalUrl     = $PortalDomain
    cdnMirrorBase = $cdnBase
    updatedAt     = (Get-Date).ToString("yyyy-MM-dd HH:mm:ss")
    productCount  = $products.Count
    products      = $products
}

$catalogPath = Join-Path $releasesRoot "catalog.json"
[System.IO.File]::WriteAllText($catalogPath, ($catalog | ConvertTo-Json -Depth 8), (New-Object System.Text.UTF8Encoding($false)))
[System.IO.File]::WriteAllText((Join-Path $hubRoot ".nojekyll"), "", (New-Object System.Text.UTF8Encoding($false)))

Write-Host "  -> Master catalog written: $catalogPath ($($products.Count) products)" -ForegroundColor Green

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
