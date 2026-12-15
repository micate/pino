# Pino 版本发布指引

收到发布请求时，先读 [更新与发布说明](docs/updates.md)，逐项执行并报告验证结果。

1. 在 main 核对远端、工作区及上个版本。递增 Info.plist 的版本号和构建号，新增 release-notes/<版本号>.html。涉及扩展升级或权限变化时写明用户需要做什么。
2. 核对 README、官网和接入文档。最新版统一链接到 updates 分支的 Pino.zip，避免写死版本号。检查 GitHub About 的主页仍为 https://micate.github.io/pino/。
3. 提交后运行 `bash release.sh`，核对测试、双架构、签名、更新说明和下载地址。通过后运行 `bash release.sh --publish`。保留旧版 ZIP 和标签。
4. 如果 docs 有变化，按发布说明同步 gh-pages。仅推送 main 不会更新官网。
5. 验证远端 main、版本标签、updates 和官网。核对线上 appcast 的版本及构建号，下载 Pino.zip 与对应版本的 ZIP，比对二者和本次发布包的 SHA-256。说明未实测的升级步骤。
