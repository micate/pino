# Pino

[下载 macOS 通用版](https://github.com/micate/pino/tree/updates) · [自动更新和发布说明](docs/updates.md)

当前版本未经 Apple 公证，macOS 可能阻止首次打开。也可以按下方步骤从源码构建。

macOS 14 及以上的菜单栏应用，使用 SwiftUI、AppKit 和系统 SQLite。

## 运行

在安装了 Xcode 的 Mac 上执行

```sh
swift test
bash build.sh
open dist/Pino.app
```

也可以用 Xcode 打开 Package.swift 编辑代码。请运行打包后的应用，菜单栏行为依赖应用包。脚本使用本地临时签名，没有发布签名和公证。重新构建前从菜单栏退出 Pino。

首次启动选择来源，完成引导后开始监测。悬停在屏幕中央顶部展开，鼠标停留在展开面板内时按 ⌘, 打开设置。没有任务时，也可以点击面板左上角的 Pino 图标打开设置。右键点击悬浮条始终可以打开设置。没有刘海时，在主屏幕顶部显示黑色悬浮条。菜单栏提供「显示任务」「设置」「关于 Pino」和「退出 Pino」。设置即时保存。

## 更新与发布

Pino 默认每天检查一次更新，发现新版本时会提示。也可以在菜单栏点击「检查更新…」。使用 0.1.0 的用户需要先[手动下载最新版](https://github.com/micate/pino/tree/updates)，解压后替换「应用程序」中的 Pino。

检查更新时，Sparkle 从 `updates` 分支读取 `appcast.xml`，与本机版本比较。确认更新后，Sparkle 从同一分支下载对应的 ZIP，验证签名后安装并重启 Pino。在「设置 → 更新」中开启「自动下载并安装更新」后，Sparkle 会在后台下载并验证更新，等 Pino 退出时安装。

在「设置 → 更新 → 更新日志」中可以离线查看当前版本及历史版本的更新说明。发现新版本时，Sparkle 更新窗口会显示新版说明。

### 发布新版本

`main` 存放源码，`updates` 存放更新列表和各版本的 ZIP。普通的 `git push` 不会发布更新。发布时无需切换分支或手动上传压缩包。

1. 在持有 Pino 签名私钥的 Mac 上，确认 `origin` 指向 `micate/pino`。在 `main` 上递增 `Info.plist` 中的版本号 `CFBundleShortVersionString` 和构建号 `CFBundleVersion`，提交更改并保持工作区干净。
2. 在 [release-notes](release-notes) 中新增并提交与版本号同名的 HTML 文件，例如 `0.3.1.html`。运行 `bash release.sh` 在本地测试并构建通用版，核对输出目录中的 ZIP 和 `appcast.xml` 里的更新说明。
3. 运行 `bash release.sh --publish`。脚本会重新测试和构建，生成更新列表并校验更新包签名，再一次性推送 `main`、版本标签和 `updates` 分支。
4. 用旧版 Pino 点击「检查更新…」，验证更新提示、安装和重启。请保留历史 ZIP，以便仍在使用缓存列表的客户端能下载对应版本。

签名密钥和更新设置详见[自动更新和发布说明](docs/updates.md)。

## Codex

默认读取 ~/.codex/state_5.sqlite 中最近更新的 64 个未归档主会话，按 rollout_path 定位 ~/.codex/sessions 下面的 JSONL。约每两秒增量检查一次。只扫描一周内更新过的日志，超过六小时没有写入的运行中任务不再显示。应用不修改 Codex 记录，不向外发送会话。可单独运行以下只读诊断，输出历史记录计数，不显示标题。

```sh
dist/Pino.app/Contents/MacOS/Pino --check
```

task_started 表示运行，request_user_input 函数调用表示等待，匹配的返回值恢复运行。task_complete 才进入完成列表，turn_aborted 不计完成。未写入日志的授权弹窗无法识别。首次接入之前完成的任务不会显示。

每次扫描都只读查询 Codex 的 thread_read_receipts。仅在 last_published_turn 与完成记录的 turn_id 一致，且 first_unread_turn 为空时自动移除。回执缺失、版本不兼容或使用 Claude Code、Cursor 时，保留 Pino 自身的已读逻辑。点击任务通过 codex://threads/<id> 请求系统打开对话，系统接受请求即视为已读。「全部已读」只清理 Pino 的记录。具体跳转取决于已安装客户端。私有日志格式变化时可能需要更新适配器。

## 可选 Hook

先把应用放在固定位置。在「设置 → Agent」点「接入」会备份现有文件并追加 Pino 的配置。点「卸载」移除管理记录中匹配的条目。配置未变时恢复原文件，若宿主改写了 JSON，则保留其他条目与相对顺序，格式可能变化。开关仅控制展示。移动应用后使用「更多 → 重新检查」和「修复」。手工添加的命令、已编辑的 Pi 文件、符号链接或不兼容的配置需要手动核对。

备份和安装记录保存在 ~/Library/Application Support/Pino/Installations，里面可能包含原配置中的敏感信息，请勿分享。卸载后仍保留 .bak 文件。命令行也可用 --install qoder 和 --uninstall qoder，已打开的 Pino 需重启以重新载入命令行修改的展示偏好。

- [Claude Code](https://code.claude.com/docs/en/hooks) 使用 ~/.claude/settings.json。提交、请求权限、工具返回、停止对应不同状态。点击可复制 claude --resume 命令，在对应项目终端恢复。
- [Cursor](https://cursor.com/docs/agent/hooks) 使用 ~/.cursor/hooks.json。提交后运行，仅 stop 的 completed 才进入右侧。点击可复制会话 ID。

- [Qoder](https://docs.qoder.com/extensions/hooks) 使用 ~/.qoder/settings.json。PermissionRequest 表示等待，PostToolUse 或 PostToolUseFailure 恢复运行。不同 Qoder 客户端只有在实际加载这份配置时才会出现。
- 千问办公 2.6.0 优先只读 ~/.qwenworkcn/.harness/flash-cli/qwenwork/qwenwork.db，点「断开」停止读取，不修改千问办公配置。仅查看近一周最多 64 个未归档主会话的最新消息状态、时间与标识，不提取正文和标题。正常 stop 且有完成时间才报完成。暂不能判断授权等待。私有库结构变化可能影响识别。没有此库时保留实验性本地命令 Hook，需客户端支持；[企业 HTTP Hook](https://docs.qwenwork.cn/desktop/hooks) 不适用。
- [GitHub Copilot](https://code.visualstudio.com/docs/agent-customization/hooks) 使用 ~/.copilot/hooks/pino.json，CLI 和 VS Code 共用。自定义 COPILOT_HOME 时按实际目录保存，配置检查仅查默认路径。
- [Antigravity](https://antigravity.google/docs/hooks/) 将顶层 pino 项合并到 ~/.gemini/config/hooks.json。只对已完全空闲且结束原因为 NO_TOOL_CALL 或 TERMINAL_STEP_TYPE 的任务报完成。[Gemini CLI](https://geminicli.com/docs/hooks/reference/) 单独使用 ~/.gemini/settings.json。
- [Pi](https://docs.pi.dev/latest/extensions) 将「复制扩展」内容保存为 ~/.pi/agent/extensions/pino.ts，重新加载扩展。要求支持 agent_before_settle 与 agent_settled 的版本。扩展仅转发状态，UI 等待只覆盖扩展触发的阻塞提示。

手工接入可在更多菜单复制配置。把每个事件的数组元素追加到同名数组，缺少的事件才新建。不要覆盖整个 settings.json。旧版无来源的 --hook 仅兼容 Cursor 和 Claude Code。

## 完成提醒与已读

完成提醒在悬浮条展示 5 分钟，之后仍可展开面板查看未读任务。运行中和待确认不受这个时限影响。右键单条可标为已读。Pino 不向宿主写回已读。

千问办公通过 agents.db 中的会话映射和已读轮次记录核对最新完成时间。Qoder 桌面端通过 main.sqlite 中的会话未读状态及最新助手回复时间核对，给客户端预留 5 秒落盘时间。两者都使用本机私有格式，时间匹配属于近似判断。Qoder CLI 等没有匹配回执的任务仅使用 Pino 自身的已读状态。

## 验证与卸载

启用来源，重新加载宿主配置后，提交一次普通任务。观察运行、等待和完成状态，右键已完成任务可单独标为已读。Stop 表示本轮回复准备结束，其他 Hook 强制续跑时可能提前显示完成。没有稳定轮次标识时无法完全消除乱序影响。复制 ID 不会清除未读。

以下命令分别检查配置与近期事件数、输出可合并的配置。检查结果不能证明宿主实际加载了配置。

~~~sh
PINO="$PWD/dist/Pino.app/Contents/MacOS/Pino"
"$PINO" --check-agents
"$PINO" --config qoder
"$PINO" --config qwen-work
~~~

Hook 通过标准输入接收事件，上限 4 MiB。只将来源、会话和轮次标识、请求标识、序号、项目目录名、状态与时间等元数据写入 ~/Library/Application Support/Pino/Events。活跃记录 6 小时、完成记录 7 天后不再显示，文件仍在本地。关闭来源仅停止展示。卸载前移除对应 Pino 命令或扩展，保留其他程序配置。应用偏好、已读标记由 UserDefaults 本地保存。隐藏标题仅影响界面。

## 自定义来源

打开「自定义」后，可用下面两条命令演示一轮任务。重复演示时换用新的 turn。session 和 turn 使用 1 至 128 个英文字母、数字、下划线或短横线。不同工具请给 session 加不同前缀。seq 为同轮递增正整数。可选 project 仅传目录名，多个同时等待的请求用 request 区分。支持 started、progress、waiting、resolved、completed、failed、cancelled、closed。请先发送 started，只有 completed 进入未读。

~~~sh
PINO="$PWD/dist/Pino.app/Contents/MacOS/Pino"
printf '%s' '{"v":1,"source":"custom","session":"demo","turn":"1","seq":1,"kind":"started"}' | "$PINO" --event
printf '%s' '{"v":1,"source":"custom","session":"demo","turn":"1","seq":2,"kind":"completed"}' | "$PINO" --event
~~~
