# 达芬奇Vincent (@Qingyumin) 独立桌面软件发布站与统一热更新中心

本仓库承载官方产品矩阵门户（`https://qingyumin.github.io`）与全部桌面客户端的免服务器静态签名更新源（自动经由 **jsDelivr 全球及国内加速节点** 与 **Cloudflare Pages** 同步分发）。

## 一、已纳管软件矩阵

1. **敏清 SwiftClean (`v9.0.0`)**：`releases/swiftclean/version.json`（865.5 KB 单文件，NTFS 原子硬链无损合并 + 系统黑洞直清 + `$MFT` 秒扫 + 空间比例矩阵图 + 零后台驻留周清 + RSA-2048 验签热升级，专属发布页 `/swiftclean/`）
2. **Inkloom 墨图 (`v4.2.0`)**：`releases/inkloom/version.json`
3. **Inklet 墨点 (`v0.11.18`)**：`releases/inklet/version.json`
4. **字里 InText (`v1.2.0`)**：`releases/intext/version.json`
5. **妙排 Formagic (`v1.1.0`)**：`releases/formagic/version.json`
6. **FigFig (`v1.0.0`)**：`releases/figfig/version.json`

## 二、日常发版与一键同步命令

当任意软件在本地打包出新版本后，仅需运行单条脚本即可自动完成 **复制最新安装包与截图 → 计算 SHA-256 → 读取本地离线私钥生成 RSA-2048 签名 → 更新全站 `catalog.json` 与各产品 `version.json` → 推送上线**：

```powershell
powershell -NoProfile -ExecutionPolicy Bypass -File .\tools\Sync-ProductsAndPublish.ps1 -PushToGitHub
```

## 三、为 Inkloom / Inklet / Formagic 等 Electron / WebView2 / Rust 软件接入新版提示（通用 15 行代码）

任何桌面端（如 `Inkloom`、`Inklet`、`Formagic`）只需在启动后异步调用以下只读探针，即可零成本获得与 **敏清 SwiftClean** 完全一致的国内免代理新版提示能力：

```javascript
async function checkStudioUpdate(productId, currentVer) {
  const urls = [
    `https://cdn.jsdelivr.net/gh/Qingyumin/Qingyumin.github.io@main/releases/${productId}/version.json`,
    `https://qingyumin.pages.dev/releases/${productId}/version.json`,
    `https://qingyumin.github.io/releases/${productId}/version.json`
  ];
  for (const url of urls) {
    try {
      const res = await fetch(`${url}?t=${Date.now()}`, { cache: 'no-store' });
      if (!res.ok) continue;
      const feed = await res.json();
      if (feed.latestVersion && feed.latestVersion.localeCompare(currentVer, undefined, { numeric: true }) > 0) {
        return feed; // 弹出顶部更新提示条：发现 v{feed.latestVersion}，点击跳转 feed.exeUrl 或 feed.webUrl
      }
      return null;
    } catch (_) {}
  }
  return null;
}
```
