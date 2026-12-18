<p align="center">
  <img src="Resources/Pino.png" width="112" alt="Pino 应用图标">
</p>

<h1 align="center">Pino</h1>

<p align="center">
  在 Mac 屏幕顶部，一眼看清哪些 AI 任务还在运行、哪些需要确认、哪些已经完成。
</p>

<p align="center">
  <a href="https://micate.github.io/pino/">项目主页</a> ·
  <a href="https://raw.githubusercontent.com/micate/pino/updates/Pino.zip"><strong>下载最新版</strong></a> ·
  <a href="https://micate.github.io/pino/changelog.html">更新日志</a> ·
  <a href="https://github.com/micate/pino/tree/updates">所有版本</a> ·
  <a href="docs/updates.md">更新与发布说明</a>
</p>

<p align="center">macOS 14 及以上 · Apple Silicon 和 Intel 通用版</p>

## 同时跟进多个任务

让 Codex 跑测试、让 Claude Code 检查代码时，你可以继续手头的工作。把鼠标移到屏幕顶部中央，就能展开 Pino，查看各个项目的进度。没有刘海的 Mac 会在主屏幕顶部显示一条黑色悬浮条。

- **左侧看进度**。运行中的任务和需要你确认的任务都在这里。需要授权或补充信息时，回到对应客户端处理。
- **右侧看结果**。任务完成后，悬浮条会提醒 5 分钟。错过提醒也没关系，展开面板仍能找到未读任务。
- **接着上次的工作**。点击 Codex 或 Qoder 本地普通任务可回到对应会话。其他任务会尝试打开对应应用或终端。右键可复制会话 ID，Claude Code 还可复制恢复命令。

## 快速开始

1. 下载并解压通用版，将 `Pino.app` 放入「应用程序」后打开。当前版本未经 Apple 公证，macOS 可能阻止首次打开。你也可以[从源码构建](#从源码构建)。
2. 在首次启动引导中选择要显示的 Agent。需要 Hook 的工具可在「设置 → Agent」中点击「接入」，再新建会话或重启对应客户端。
3. 在已接入的工具里提交一个任务，悬停在屏幕顶部或从菜单栏选择「显示任务」。右键点击悬浮条可打开设置，右键点击已完成的任务可标为已读。

Pino 默认按 macOS 的首选语言顺序选择简体中文、繁体中文（含香港、澳门、台湾）、英语、日语或韩语。没有匹配时使用英语。可在首次启动时或「设置 → 通用 → 语言」中手动切换，选择「跟随系统」即可恢复自动识别。

## 支持的工具

| 工具 | 接入方式 | 使用提示 |
| --- | --- | --- |
| Codex | 只读本机会话库和日志 | 支持跳回对话，未写入日志的授权弹窗无法识别 |
| 千问办公 | 优先只读本机会话库 | 已验证 2.6.0 的运行和完成状态，暂无法识别授权等待 |
| Claude | 本地只读和 Code Hook | Cowork 和有本地日志的 Chat 可直接开启，Code 另接 Hook。可尝试打开对应桌面会话（未实测），仅 Code 可复制恢复命令 |
| Grok Build（Cursor）、Qoder | 命令 Hook | Grok Build 桌面端可尝试直达会话（未实测），Qoder 桌面端可跳转到本地普通会话 |
| GitHub Copilot、Antigravity、Gemini CLI | 命令 Hook | Copilot CLI 和 VS Code 共用配置，Antigravity 可选用 macOS 辅助功能尝试定位已加载的会话（未实测） |
| Pi | TypeScript 扩展 | 安装后重新加载扩展 |
| 自定义工具 | 命令行传入 JSON 事件 | 可上报开始、等待、完成等状态 |

**隐私与配置**　Pino 在本机处理任务状态，不上传会话内容。接入 Hook 时会备份并修改对应工具的配置。关闭显示开关后，Hook 仍会运行，需点击「卸载」才能移除。备份可能含有敏感信息，请勿分享。

[查看接入配置、故障排查和自定义工具示例](docs/agents.md)

## 从源码构建

Pino 使用 SwiftUI、AppKit 和系统 SQLite。在安装了 Xcode 的 Mac 上执行

```sh
swift test
bash build.sh
open dist/Pino.app
```

也可以用 Xcode 打开 Package.swift 编辑代码。请运行打包后的应用，菜单栏行为依赖应用包。脚本使用本地临时签名，没有发布签名和公证。重新构建前从菜单栏退出 Pino。
