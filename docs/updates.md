# Pino 更新与发布

从 [updates 分支](https://github.com/micate/pino/tree/updates) 下载最新的 Pino ZIP，解压后放进「应用程序」。0.1.0 需要手动升级一次。当前构建使用临时签名，未经 Apple 公证，macOS 可能阻止首次打开。也可按 README 从源码构建。

在「设置 → 更新」中可以查看当前版本、调整更新方式。默认每天检查一次，发现新版会提示。「自动下载并安装更新」默认关闭，开启后会同时启用每日检查，Sparkle 会在后台下载、验证更新并在退出时安装。关闭「每天检查更新」会同时关闭后台下载。

菜单栏的「检查更新…」可随时检查。发现新版本后，该菜单项变为「立即更新」。点击可打开更新窗口，已准备好在退出时安装的更新会直接安装并重启 Pino。

Sparkle 从 `updates` 分支读取 `appcast.xml`，与本机版本比较。确认更新后，Sparkle 从同一分支下载对应的 ZIP，验证签名后安装并重启 Pino。

## 维护更新说明

在 main 分支的 [release-notes](../release-notes) 目录中，每个版本使用一个 UTF-8 HTML 片段，文件名对应 CFBundleShortVersionString。可以复制 [0.3.0.html](../release-notes/0.3.0.html)，按版本号改名后填写用户能感知的变化。无需写版本标题，也不要引用外部资源。

构建时会把所有说明打包进应用。「设置 → 更新 → 更新日志」按版本号从新到旧展示，支持离线阅读。发布脚本只把当前版本的说明嵌入 appcast.xml，供 Sparkle 更新窗口展示。若缺少当前版本的说明或嵌入失败，发布会停止。

官网的[更新日志](https://micate.github.io/pino/changelog.html)也使用这些片段。修改后在仓库根目录运行 `bash changelog.sh > docs/changelog.html`，将生成的页面与版本说明一起提交。发布脚本会检查两者是否一致。发版后按下方步骤同步 gh-pages，并检查最新版本的链接。

## 发布新版本

`main` 存放源码，`updates` 存放更新列表和各版本的 ZIP。普通的 `git push` 不会发布更新。发布时无需切换分支或手动上传压缩包。

在持有 Pino 签名私钥的 Mac 上操作。私钥由 Sparkle 保存在登录钥匙串中，账户名为 dev.micate.Pino。请安全备份，切勿提交。新生成的密钥不能直接为已安装的客户端签发更新。

1. 在 main 上递增 Info.plist 的 CFBundleShortVersionString 和整数 CFBundleVersion，添加对应版本的更新说明，一起提交并保持工作区干净。
2. 运行 `bash release.sh` 测试、构建通用应用并生成已签名的 ZIP 和 appcast.xml。核对输出目录中的内容。
3. 运行 `bash release.sh --publish` 重新测试、构建并校验更新包签名，然后一次性推送 main、版本标签和 updates 分支。origin 应指向 micate/pino。旧压缩包必须保留，以便缓存中的更新列表仍能下载对应版本。
4. 用旧版的「检查更新…」验证提示、安装与重启。GitHub 原始文件可能有几分钟缓存。

## 最新版下载和官网

README 和[项目主页](https://micate.github.io/pino/)统一使用[最新版下载地址](https://raw.githubusercontent.com/micate/pino/updates/Pino.zip)。发布脚本把通过签名校验的 ZIP 同时保存为 Pino.zip，随 appcast 一起推送。Sparkle 继续使用带版本号的 ZIP。发布后比对两个公开下载文件和发布包的 SHA-256。

官网从 gh-pages 分支根目录部署。main 上的 docs 有变化时，先确认差异只包含预期改动，再执行以下命令。保留 docs/.nojekyll，不要强制推送。

```bash
git fetch origin
git diff origin/gh-pages HEAD:docs
# 确认差异后执行
site=$(git commit-tree HEAD:docs -p origin/gh-pages -m "Publish Pino website from main@$(git rev-parse --short HEAD)")
git push origin "${site}:refs/heads/gh-pages"
```

等待 Pages 部署完成，检查官网首屏和页尾的下载按钮，以及仓库 About 的主页链接。
