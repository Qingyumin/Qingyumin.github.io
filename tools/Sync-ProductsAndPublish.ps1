param(
    [string]$GitHubOwner = "Qingyumin",
    [string]$PortalDomain = "https://qingyumin.github.io",
    [string]$CatalogKey = "seveniear_7",
    [switch]$PrintCatalogCipherOnly,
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

function Copy-IfChanged([string]$src, [string]$dst) {
    if (-not (Test-Path -LiteralPath $src)) { return }
    if (Test-Path -LiteralPath $dst) {
        $sItem = Get-Item -LiteralPath $src
        $dItem = Get-Item -LiteralPath $dst
        if ($sItem.Length -eq $dItem.Length -and (Get-FileSha256Upper $src) -eq (Get-FileSha256Upper $dst)) {
            return
        }
    }
    Copy-Item -LiteralPath $src -Destination $dst -Force
}

function Copy-SafeAsset([string]$src, [string]$destName, [string]$fallbackRel = "") {
    $dst = Join-Path $assetsProdDir $destName
    if (Test-Path -LiteralPath $src) {
        Copy-IfChanged -src $src -dst $dst
        return "./assets/products/$destName"
    }
    if (Test-Path -LiteralPath $dst) {
        return "./assets/products/$destName"
    }
    return $fallbackRel
}

function ConvertTo-EncryptedCatalogBase64([string]$jsonText, [string]$secretKey) {
    $plainBytes = [System.Text.Encoding]::UTF8.GetBytes($jsonText)
    $keyBytes   = [System.Text.Encoding]::UTF8.GetBytes($secretKey)
    $cipher     = New-Object byte[] $plainBytes.Length
    for ($i = 0; $i -lt $plainBytes.Length; $i++) {
        $cipher[$i] = ($plainBytes[$i] -bxor $keyBytes[$i % $keyBytes.Length] -bxor (($i * 31) -band 0xff)) -band 0xff
    }
    return [Convert]::ToBase64String($cipher)
}

Write-Host "[1/5] Syncing real product icons, captures, and release payloads..." -ForegroundColor Cyan

# 1. Stage SwiftClean single-file binary + graphical user manual
$scDir = Join-Path $releasesRoot "swiftclean"
New-Item -ItemType Directory -Path $scDir -Force | Out-Null
$scExeSrc = Join-Path $dshOutput "swiftclean\dist\SwiftClean.exe"
$scExeDst = Join-Path $scDir "SwiftClean.exe"
if (Test-Path -LiteralPath $scExeSrc) {
    Copy-IfChanged -src $scExeSrc -dst $scExeDst
}
$scVerPath = Join-Path $scDir "version.json"
$scVerObj  = if (Test-Path -LiteralPath $scVerPath) { [System.IO.File]::ReadAllText($scVerPath, [System.Text.Encoding]::UTF8) | ConvertFrom-Json } else { $null }
$scVer     = if ($scVerObj -and $scVerObj.latestVersion) { [string]$scVerObj.latestVersion } else { "9.0.0" }
$scLiteSrc = Join-Path $dshOutput ("swiftclean\release\SwiftClean_v" + $scVer + "_Lite.zip")
if (Test-Path -LiteralPath $scLiteSrc) {
    Get-ChildItem -Path $scDir -Filter "SwiftClean_v*_Lite.zip" -ErrorAction SilentlyContinue | Where-Object { $_.Name -ne ("SwiftClean_v" + $scVer + "_Lite.zip") } | Remove-Item -Force
    Copy-IfChanged -src $scLiteSrc -dst (Join-Path $scDir ("SwiftClean_v" + $scVer + "_Lite.zip"))
}
$scSha256 = Get-FileSha256Upper $scExeDst
$scSize   = if (Test-Path -LiteralPath $scExeDst) { (Get-Item -LiteralPath $scExeDst).Length } else { 0 }

$scDocsDir = Join-Path $dshOutput "swiftclean\docs"
$scManualSrc = Get-ChildItem -Path $scDocsDir -Filter "*.html" -ErrorAction SilentlyContinue | Select-Object -First 1
if ($scManualSrc) {
    Copy-IfChanged -src $scManualSrc.FullName -dst (Join-Path $scDir "manual.html")
    Copy-IfChanged -src $scManualSrc.FullName -dst (Join-Path $scDir $scManualSrc.Name)
}
if (Test-Path -LiteralPath (Join-Path $scDocsDir "images")) {
    New-Item -ItemType Directory -Path (Join-Path $scDir "images") -Force | Out-Null
    Get-ChildItem -Path (Join-Path $scDocsDir "images") -File | ForEach-Object {
        Copy-IfChanged -src $_.FullName -dst (Join-Path $scDir ("images\" + $_.Name))
    }
}

# 2. Copy real logos and desktop screenshots
$scIcon   = Copy-SafeAsset (Join-Path $dshOutput "swiftclean\assets\logo-color-128.png") "swiftclean-icon.png" "./assets/products/swiftclean-icon.png"
$ilIcon   = Copy-SafeAsset (Join-Path $supplyOut "inkloom\assets\inkloom-transparent.png") "inkloom-icon.png" "./assets/products/inkloom-icon.png"

$ikDir    = Join-Path $releasesRoot "inklet"
New-Item -ItemType Directory -Path $ikDir -Force | Out-Null
$ikVerPath = Join-Path $ikDir "version.json"
$ikVerObj  = if (Test-Path -LiteralPath $ikVerPath) { [System.IO.File]::ReadAllText($ikVerPath, [System.Text.Encoding]::UTF8) | ConvertFrom-Json } else { $null }
$ikVer     = if ($ikVerObj -and $ikVerObj.latestVersion) { [string]$ikVerObj.latestVersion } else { "0.11.25" }
$ikZipName = "Inklet-$ikVer-Windows-x64.zip"
$ikZipSrc  = Join-Path $dshOutput ("inklet\release\" + $ikZipName)
$ikZipDst  = Join-Path $ikDir $ikZipName
if (Test-Path -LiteralPath $ikZipSrc) {
    Copy-IfChanged -src $ikZipSrc -dst $ikZipDst
}
$ikIcon   = Copy-SafeAsset (Join-Path $dshOutput "inklet\assets\inklet.png") "inklet-icon.png" "./assets/products/inklet-icon.png"
$ikSha256 = Get-FileSha256Upper $ikZipDst
$ikSize   = if (Test-Path -LiteralPath $ikZipDst) { (Get-Item -LiteralPath $ikZipDst).Length } else { 0 }

$itDir    = Join-Path $releasesRoot "intext"
New-Item -ItemType Directory -Path $itDir -Force | Out-Null
$itVerPath = Join-Path $itDir "version.json"
$itVerObj  = if (Test-Path -LiteralPath $itVerPath) { [System.IO.File]::ReadAllText($itVerPath, [System.Text.Encoding]::UTF8) | ConvertFrom-Json } else { $null }
$itVer     = if ($itVerObj -and $itVerObj.latestVersion) { [string]$itVerObj.latestVersion } else { "2.2.0" }
$itExeSrc = Join-Path $dshOutput "intext\intext.exe"
$itExeDst = Join-Path $itDir "intext.exe"
if (Test-Path -LiteralPath $itExeSrc) {
    Copy-IfChanged -src $itExeSrc -dst $itExeDst
    Copy-IfChanged -src $itExeSrc -dst (Join-Path $itDir ("intext-v" + $itVer + ".exe"))
}
$itIcon   = Copy-SafeAsset (Join-Path $dshOutput "intext\src-tauri\icons\128x128.png") "intext-icon.png" "./assets/products/intext-icon.png"
$itSha256 = Get-FileSha256Upper $itExeDst
$itSize   = if (Test-Path -LiteralPath $itExeDst) { (Get-Item -LiteralPath $itExeDst).Length } else { 0 }

$fmIcon   = Copy-SafeAsset (Join-Path $supplyOut "formagic\assets\logo.png") "formagic-icon.png" "./assets/products/formagic-icon.png"
$ffIcon   = Copy-SafeAsset (Join-Path $supplyOut "figfig\assets\figfig-light.png") "figfig-icon.png" "./assets/products/figfig-icon.png"
$siyuIcon = "./assets/products/siyu-icon.svg"

$bpDir    = Join-Path $releasesRoot "boop"
New-Item -ItemType Directory -Path $bpDir -Force | Out-Null
$bpApkSrc = Join-Path $dshOutput "boop\releases\boop-v8.7.0-android.apk"
$bpApkDst = Join-Path $bpDir "boop-v8.7.0-android.apk"
if (Test-Path -LiteralPath $bpApkSrc) {
    Copy-IfChanged -src $bpApkSrc -dst $bpApkDst
    Copy-IfChanged -src $bpApkSrc -dst (Join-Path $bpDir "boop-v8.6.0-android.apk")
}
$bpIcon   = Copy-SafeAsset (Join-Path $dshOutput "boop\public\icon.svg") "boop-icon.svg" "./assets/products/boop-icon.svg"
$bpSha256 = Get-FileSha256Upper $bpApkDst
$bpSize   = if (Test-Path -LiteralPath $bpApkDst) { (Get-Item -LiteralPath $bpApkDst).Length } else { 0 }

$cdnBase = "https://cdn.jsdelivr.net/gh/$GitHubOwner/$GitHubOwner.github.io@main"
$today   = (Get-Date).ToString("yyyy-MM-dd")

# 3. Pure-ASCII JSON metadata definition (immune to Windows PowerShell 5.1 non-BOM codepage issues)
$metaJson = @'
[
  {
    "id": "inklet",
    "category": "ink",
    "series": "Ink \u77e5\u8bc6\u4e0e\u5199\u4f5c",
    "platform": "Windows 10/11 x64 \u00b7 WebView2",
    "footprintTpl": "{0} MB \u8f7b\u91cf\u4fbf\u643a\u5305 \u00b7 MIT",
    "isolationStatus": "\u72ec\u7acb\u53d1\u5e03\u9875 (/inklet/) \u00b7 \u96f6\u8de8\u54c1\u5916\u94fe",
    "autoUpdateMode": "\u542f\u52a8\u68c0\u6d4b + RSA-2048 \u9a8c\u7b7e\u70ed\u66ff\u6362",
    "repoName": "inklet-windows",
    "summary": "\u8f7b\u5feb\u843d\u7b14\uff0c\u987a\u624b\u6210\u6587\u3002\u652f\u6301\u5355\u6587\u4ef6\u672c\u5730\u5386\u53f2\u65f6\u5149\u673a\u3001\u65e0\u95ea\u70c1\u5916\u90e8\u70ed\u91cd\u8f7d\u3001\u4e2d\u82f1\u6df7\u6392\u7f8e\u5316\u4e0e\u6bb5\u843d\u805a\u5149\u706f\u3001GFM \u6d3b\u8868\u683c\u6392\u5e8f\u7edf\u8ba1\u3001\u516c\u5f0f\u56fe\u8868 2x \u9ad8\u6e05\u590d\u5236\u53ca\u4e09\u4e3b\u9898\u72ec\u7acb\u7f51\u9875\u4e66\u5bfc\u51fa\u3002"
  },
  {
    "id": "siyu",
    "category": "ink",
    "series": "\u79c1\u5bc6\u901a\u4fe1\u4e0e\u957f\u6905",
    "platform": "Web \u5168\u5e73\u53f0 \u00b7 \u514d\u5b89\u88c5 PWA",
    "footprintTpl": "\u96f6\u6ce8\u518c \u00b7 \u7aef\u5230\u7aef AES-GCM-256",
    "isolationStatus": "\u72ec\u7acb\u53d1\u5e03\u9875 (/siyu/) + \u5728\u7ebf\u7aef (/siyu/app/)",
    "autoUpdateMode": "\u4e91\u7aef\u9759\u6001\u5206\u53d1 \u00b7 \u6253\u5f00\u5373\u6700\u65b0\u7248",
    "repoUrl": "https://github.com/siyu-whisper/siyu-2.0",
    "summary": "\u5728\u55a7\u56a3\u4e16\u754c\u91cc\uff0c\u7559\u4e00\u5f20\u53ea\u5c5e\u4e8e\u4f60\u4eec\u7684\u79c1\u5bc6\u957f\u6905 \u00b7 \u96f6\u6ce8\u518c\u7aef\u5230\u7aef AES-GCM-256 \u52a0\u5bc6\u9605\u540e\u5373\u711a\u79c1\u804a\uff0c\u5185\u7f6e\u56db\u5883\u4e1c\u65b9\u767d\u566a\u97f3\u4e0e\u9632\u7aa5\u5c4f\u4fdd\u95e8\u7981\u3002"
  },
  {
    "id": "boop",
    "category": "ink",
    "series": "\u540c\u9891\u7545\u804a\u4e0e\u7075\u9b42\u4f34\u804a",
    "platform": "Android APK + Web PWA + \u5c0f\u7ea2\u4e66\u5c0f\u5de5\u5177",
    "footprintTpl": "{0} KB \u539f\u751f APK \u00b7 \u96f6\u624b\u673a\u53f7\u6ce8\u518c",
    "isolationStatus": "\u72ec\u7acb\u53d1\u5e03\u9875 (/boop/admin.html) + \u5728\u7ebf\u7aef (/boop/)",
    "autoUpdateMode": "RSA-2048 \u9a8c\u7b7e APK + \u4e91\u7aef\u70ed\u5206\u53d1",
    "repoName": "boop",
    "summary": "\u5b9e\u65f6\u540c\u9891\u7545\u804a\u4e0e AI \u7075\u9b42\u4f34\u804a\u7a7a\u95f4\u3002\u652f\u6301\u4e94\u5927 AI \u7075\u9b42\u6280\u80fd\uff08\u8131\u53e3\u79c0\u89e3\u538b/\u60c5\u7eea\u6811\u6d1e/\u5fc3\u7406\u54f2\u601d/\u804c\u573a\u751f\u6d3b/\u53cb\u60c5\u6b63\u80fd\u91cf\uff09\u3001\u7075\u611f\u642d\u5b50\u3001\u540c\u5c4f\u53cc\u4eba\u5bf9\u5657\u3001\u5657\u5657\u5171\u9e23\u7eaa\u5ff5\u5361\u4e0e\u5168\u91cf\u4e0a\u4e0b\u6587\u7545\u804a\u3002"
  },
  {
    "id": "swiftclean",
    "category": "system",
    "series": "\u7cfb\u7edf\u4e0e\u7a7a\u95f4\u6cbb\u7406",
    "platform": "Windows 10/11 x64 \u539f\u751f\u5355\u6587\u4ef6",
    "footprintTpl": "{0} KB \u5355\u6587\u4ef6\u514d\u5b89\u88c5",
    "isolationStatus": "\u72ec\u7acb\u53d1\u5e03\u9875 (/swiftclean/) \u00b7 \u96f6\u8de8\u54c1\u5916\u94fe",
    "autoUpdateMode": "\u591a\u6e90\u63a2\u9488 + RSA-2048 \u5355\u6587\u4ef6\u70ed\u66ff\u6362",
    "repoName": "swiftclean",
    "summary": "\u57fa\u4e8e\u5f00\u6e90\u793e\u533a\u9a8c\u8bc1\u767d\u540d\u5355\u6e05\u7406\u7cfb\u7edf\u76d8\u7f13\u5b58\uff0c\u652f\u6301\u975e\u7cfb\u7edf\u76d8\u53ea\u8bfb\u7a7a\u95f4\u5206\u6790\u30019 \u91cd\u53cd\u5411\u9632\u8bef\u5220\u9501\u3001\u8de8\u76d8\u540e\u6094\u9694\u79bb\u4ed3\u5f52\u4f4d\u4e0e\u7cfb\u7edf\u5e93\u65e0\u611f\u8f6f\u94fe\u642c\u8fc1\u3002"
  },
  {
    "id": "intext",
    "category": "system",
    "series": "\u7cfb\u7edf\u4e0e\u5168\u6587\u68c0\u7d22",
    "platform": "Windows 10/11 x64 \u539f\u751f Rust",
    "footprintTpl": "{0} MB \u539f\u751f\u4fbf\u643a\u7248",
    "isolationStatus": "\u72ec\u7acb\u53d1\u5e03\u9875 (/intext/) \u00b7 \u96f6\u8de8\u54c1\u5916\u94fe",
    "autoUpdateMode": "\u591a\u6e90\u514d\u4ee3\u7406\u63a2\u9488 + RSA-2048 \u9a8c\u7b7e\u66f4\u65b0",
    "repoName": "intext",
    "summary": "\u57fa\u4e8e GramBit \u4f4d\u7247\u77e9\u9635\u4e0e HoloSig \u8f6c\u7f6e\u5757\u7b7e\u540d\u53cc\u5f15\u64ce\uff0c40 \u4e07+ \u6587\u4ef6\u540d\u62fc\u97f3\u68c0\u7d22 < 0.2ms\uff0c\u7eaf Rust \u539f\u751f\u652f\u6301 Office\u3001PDF \u79bb\u7ebf OCR\u3001EPUB/MOBI \u7535\u5b50\u4e66\u3001\u90ae\u4ef6\u4e0e\u52a0\u5bc6\u5f52\u6863\u514d\u89e3\u538b\u6df1\u641c\u3002"
  },
  {
    "id": "inkloom",
    "category": "ink",
    "series": "Ink \u77e5\u8bc6\u4e0e\u5199\u4f5c",
    "platform": "Windows 10/11 x64",
    "footprintTpl": "\u4fbf\u643a\u514d\u5b89\u88c5 \u00b7 MIT \u5f00\u6e90",
    "isolationStatus": "\u72ec\u7acb\u53d1\u5e03\u9875 (/inkloom/) \u00b7 \u96f6\u8de8\u54c1\u5916\u94fe",
    "autoUpdateMode": "\u9759\u6001 version.json \u8ba2\u9605 + CDN \u5206\u53d1",
    "repoName": "inkloom",
    "summary": "\u4ee5\u672c\u5730\u7eaf\u6587\u672c Markdown \u6587\u4ef6\u5939\u4e3a\u552f\u4e00\u6570\u636e\u771f\u6e90\uff0c\u878d\u5408\u6e05\u900f\u53cc\u680f\u4e66\u5377\u5199\u4f5c\u3001Dataview \u539f\u4f4d\u67e5\u8be2\u3001\u5168\u7ef4\u53cc\u94fe\u661f\u56fe\u5bfb\u8def\u3001Excalidraw \u767d\u677f\u3001PDF/EPUB \u7cbe\u8bfb\u4e0e Anki \u95ea\u5361\u3002"
  },
  {
    "id": "formagic",
    "category": "ink",
    "series": "\u6392\u7248\u4e0e\u5185\u5bb9\u521b\u4f5c",
    "platform": "Windows 10/11 x64",
    "footprintTpl": "\u5355\u76ee\u5f55\u4fbf\u643a\u5305 \u00b7 MIT \u5f00\u6e90",
    "isolationStatus": "\u72ec\u7acb\u53d1\u5e03\u9875 (/formagic/) \u00b7 \u96f6\u8de8\u54c1\u5916\u94fe",
    "autoUpdateMode": "\u9759\u6001 version.json \u8ba2\u9605 + CDN \u5206\u53d1",
    "repoName": "formagic",
    "summary": "\u65e0\u9700\u914d\u7f6e Node \u6216 Python \u73af\u5883\uff0c\u5185\u7f6e\u7cbe\u9009\u6742\u5fd7\u7ea7\u4e94\u89d2\u8272\u8272\u5f69\u4e3b\u9898\u751f\u6210\u5668\u3001\u53bb AI \u8154\u6da6\u8272\u3001\u4e00\u7a3f\u53cc\u6392\uff08\u516c\u4f17\u53f7\u5168\u5185\u8054 HTML + \u5c0f\u7ea2\u4e66\u5206\u9875\u56fe\u6587\u5361\u7247\uff09\u53ca\u8349\u7a3f\u7bb1\u76f4\u63a8\u80fd\u529b\u3002"
  },
  {
    "id": "figfig",
    "category": "ink",
    "series": "\u8bbe\u8ba1\u4e0e\u5de5\u7a0b\u89e3\u6790",
    "platform": "Windows 10/11 x64",
    "footprintTpl": "\u53ea\u8bfb\u89e3\u6790\u5668 + MCP \u670d\u52a1 \u00b7 MIT",
    "isolationStatus": "\u72ec\u7acb\u53d1\u5e03\u9875 (/figfig/) \u00b7 \u96f6\u8de8\u54c1\u5916\u94fe",
    "autoUpdateMode": "\u9759\u6001 version.json \u8ba2\u9605 + CDN \u5206\u53d1",
    "repoName": "figfig",
    "summary": "\u91c7\u7528\u64cd\u4f5c\u7cfb\u7edf\u7ea7\u53ea\u8bfb\u6587\u4ef6\u6d41\u4e0e SHA-256 \u539f\u7a3f\u9632\u6539\u6838\u9a8c\uff0c\u79bb\u7ebf\u6beb\u79d2\u7ea7\u89e3\u7801 .fig / .deck \u8bbe\u8ba1\u5f52\u6863\uff0c\u652f\u6301\u77e2\u91cf SVG / \u9ad8\u6e05 PNG \u63d0\u53d6\uff0c\u5e76\u901a\u8fc7\u6807\u51c6 MCP \u534f\u8bae\u4f9b AI \u7f16\u7a0b\u5de5\u5177\u76f4\u63a5\u8bfb\u53d6\u89c4\u683c\u3002"
  }
]
'@

$metaList = $metaJson | ConvertFrom-Json

$iconMap = @{
    inklet     = $ikIcon
    siyu       = $siyuIcon
    boop       = $bpIcon
    swiftclean = $scIcon
    intext     = $itIcon
    inkloom    = $ilIcon
    formagic   = $fmIcon
    figfig     = $ffIcon
}

$binaryHashMap = @{
    inklet     = @{ sha256 = $ikSha256; sizeBytes = $ikSize }
    boop       = @{ sha256 = $bpSha256; sizeBytes = $bpSize }
    swiftclean = @{ sha256 = $scSha256; sizeBytes = $scSize }
    intext     = @{ sha256 = $itSha256; sizeBytes = $itSize }
}

Write-Host "[2/5] Syncing per-product RSA-2048 signed version.json feeds..." -ForegroundColor Cyan

$catalogEntries = @()

foreach ($m in $metaList) {
    $id = [string]$m.id
    $pDir = Join-Path $releasesRoot $id
    New-Item -ItemType Directory -Path $pDir -Force | Out-Null

    $verPath = Join-Path $pDir "version.json"
    if (-not (Test-Path -LiteralPath $verPath)) {
        throw "Missing releases/$id/version.json"
    }
    $v = [System.IO.File]::ReadAllText($verPath, [System.Text.Encoding]::UTF8) | ConvertFrom-Json

    $sha  = if ($null -ne $v.sha256) { [string]$v.sha256 } else { "" }
    $size = if ($null -ne $v.sizeBytes) { [long]$v.sizeBytes } else { 0L }
    $pubDate = if ($v.publishedAt) { [string]$v.publishedAt } else { $today }

    if ($binaryHashMap.ContainsKey($id) -and -not [string]::IsNullOrWhiteSpace($binaryHashMap[$id].sha256)) {
        $newSha  = $binaryHashMap[$id].sha256
        $newSize = [long]$binaryHashMap[$id].sizeBytes
        if ($newSha -ne $sha.ToUpperInvariant()) {
            $pubDate = $today
        }
        $sha  = $newSha
        $size = $newSize
    }

    $sig = Get-RsaSignature -productId $id -version ([string]$v.latestVersion) -sha256Upper $sha
    $notesArr = @($v.notes)

    $verManifest = [ordered]@{
        productId      = $id
        name           = [string]$v.name
        latestVersion  = [string]$v.latestVersion
        minVersion     = if ($v.minVersion) { [string]$v.minVersion } else { "0.11.0" }
        publishedAt    = $pubDate
        summary        = [string]$v.summary
        downloadUrl    = [string]$v.downloadUrl
        exeUrl         = if ($v.exeUrl) { [string]$v.exeUrl } else { [string]$v.downloadUrl }
        fallbackUrl    = if ($v.fallbackUrl) { [string]$v.fallbackUrl } else { [string]$v.downloadUrl }
        fallbackExeUrl = if ($v.fallbackExeUrl) { [string]$v.fallbackExeUrl } else { [string]$v.downloadUrl }
        setupUrl       = if ($v.setupUrl) { [string]$v.setupUrl } else { "" }
        portableUrl    = if ($v.portableUrl) { [string]$v.portableUrl } else { "" }
        webUrl         = "$PortalDomain/$id/"
        sizeBytes      = $size
        sha256         = $sha
        rsaSignature   = $sig
        notes          = $notesArr
        changelog      = $notesArr
    }

    $verJson = $verManifest | ConvertTo-Json -Depth 6
    $oldVerJson = if (Test-Path -LiteralPath $verPath) { [System.IO.File]::ReadAllText($verPath, [System.Text.Encoding]::UTF8) } else { "" }
    if ($oldVerJson.Replace("`r`n", "`n").Trim() -ne $verJson.Replace("`r`n", "`n").Trim()) {
        [System.IO.File]::WriteAllText($verPath, $verJson, (New-Object System.Text.UTF8Encoding($false)))
    }
    Write-Host ("  -> Feed synced: releases/{0}/version.json (v{1})" -f $id, $v.latestVersion) -ForegroundColor Green

    $footprintStr = [string]$m.footprintTpl
    if ($id -eq "inklet") {
        $footprintStr = [string]::Format($footprintStr, ("{0:N2}" -f ($size / 1048576.0)))
    } elseif ($id -eq "swiftclean" -or $id -eq "boop") {
        $footprintStr = [string]::Format($footprintStr, ("{0:N1}" -f ($size / 1024.0)))
    } elseif ($id -eq "intext") {
        $footprintStr = [string]::Format($footprintStr, ("{0:N1}" -f ($size / 1048576.0)))
    }

    $repoUrl = if ($m.PSObject.Properties["repoUrl"] -and $m.repoUrl) {
        [string]$m.repoUrl
    } else {
        "https://github.com/$GitHubOwner/$($m.repoName)"
    }

    $catalogEntries += [ordered]@{
        id              = $id
        name            = [string]$v.name
        category        = [string]$m.category
        series          = [string]$m.series
        icon            = $iconMap[$id]
        latestVersion   = [string]$v.latestVersion
        publishedAt     = $pubDate
        platform        = [string]$m.platform
        footprint       = $footprintStr
        isolationStatus = [string]$m.isolationStatus
        pagePath        = "./$id/"
        pageUrl         = "$PortalDomain/$id/"
        feedPath        = "./releases/$id/version.json"
        feedUrl         = "$PortalDomain/releases/$id/version.json"
        cdnFeedUrl      = "$cdnBase/releases/$id/version.json"
        downloadUrl     = [string]$v.downloadUrl
        repoUrl         = $repoUrl
        sizeBytes       = $size
        sha256          = $sha
        rsaSignature    = $sig
        autoUpdateMode  = [string]$m.autoUpdateMode
        summary         = [string]$m.summary
        tagline         = [string]$v.summary
        directFallback  = [string]$verManifest.fallbackUrl
        notes           = $notesArr
    }
}

Write-Host "[3/5] Updating ENCRYPTED_CATALOG inside index.html (eliminating sidebar version lag)..." -ForegroundColor Cyan

$indexPath = Join-Path $hubRoot "index.html"
$catalogJsonCompact = $catalogEntries | ConvertTo-Json -Depth 6 -Compress
$encryptedB64 = ConvertTo-EncryptedCatalogBase64 -jsonText $catalogJsonCompact -secretKey $CatalogKey

if ($PrintCatalogCipherOnly) {
    Write-Output ("CATALOG_B64=" + $encryptedB64)
    exit 0
}

if (Test-Path -LiteralPath $indexPath) {
    $indexHtml = [System.IO.File]::ReadAllText($indexPath, [System.Text.Encoding]::UTF8)
    $pattern = 'var\s+ENCRYPTED_CATALOG\s*=\s*(?:"[^"]*"|\[[\s\S]*?\]\.join\(""\));'
    if ($indexHtml -notmatch $pattern) {
        throw "Could not locate ENCRYPTED_CATALOG declaration in index.html!"
    }
    $chunks = New-Object System.Collections.Generic.List[string]
    for ($i = 0; $i -lt $encryptedB64.Length; $i += 120) {
        $len = [Math]::Min(120, $encryptedB64.Length - $i)
        $chunks.Add(('        "{0}"' -f $encryptedB64.Substring($i, $len)))
    }
    $replacement = "var ENCRYPTED_CATALOG = [`n" + ($chunks -join ",`n") + "`n      ].join("""");"
    $updatedHtml = [System.Text.RegularExpressions.Regex]::Replace($indexHtml, $pattern, $replacement, 1)
    if ($updatedHtml.Replace("`r`n", "`n") -ne $indexHtml.Replace("`r`n", "`n")) {
        [System.IO.File]::WriteAllText($indexPath, $updatedHtml, (New-Object System.Text.UTF8Encoding($false)))
    }
    Write-Host ("  -> ENCRYPTED_CATALOG synced in index.html ({0} products, {1} chars Base64)" -f $catalogEntries.Count, $encryptedB64.Length) -ForegroundColor Green
}

Write-Host "[4/5] Enforcing private release isolation (removing public catalog.json)..." -ForegroundColor Cyan

$catalogPath = Join-Path $releasesRoot "catalog.json"
if (Test-Path -LiteralPath $catalogPath) {
    Remove-Item -LiteralPath $catalogPath -Force
}
$noJekyllPath = Join-Path $hubRoot ".nojekyll"
if (-not (Test-Path -LiteralPath $noJekyllPath)) {
    [System.IO.File]::WriteAllText($noJekyllPath, "", (New-Object System.Text.UTF8Encoding($false)))
}

Write-Host "  -> Isolated per-product feeds ready ($($catalogEntries.Count) products, public catalog.json removed)" -ForegroundColor Green

if ($PushToGitHub) {
    Write-Host "[5/5] Committing and pushing to GitHub Pages ($GitHubOwner/$GitHubOwner.github.io)..." -ForegroundColor Cyan
    $env:GIT_CONFIG_COUNT = $null
    if (-not (Test-Path -LiteralPath (Join-Path $hubRoot ".git"))) {
        git -C $hubRoot init -b main
        git -C $hubRoot remote add origin "https://github.com/$GitHubOwner/$GitHubOwner.github.io.git"
    }
    git -C $hubRoot config user.name $GitHubOwner
    git -C $hubRoot config user.email "vincent_sap@163.com"
    git -C $hubRoot add -A
    $diffCached = git -C $hubRoot status --porcelain
    if (-not [string]::IsNullOrWhiteSpace($diffCached)) {
        git -C $hubRoot commit -m ("chore(release): sync studio catalog & update feeds ({0})" -f $today)
    }
    git -C $hubRoot push -u origin main
    Write-Host "  -> Published live to https://qingyumin.github.io/ and jsDelivr CDN!" -ForegroundColor Green
} else {
    Write-Host "[5/5] Local staging complete. Run with -PushToGitHub to publish live." -ForegroundColor Yellow
}
