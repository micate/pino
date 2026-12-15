# Pino

[下载 macOS 通用版](https://github.com/micate/pino/tree/updates) · [自动更新和发布说明](docs/updates.md)

当前版本未经 Apple 公证，macOS 可能阻止首次打开。也可以按下方步骤从源码构建。

macOS 14 及以上的菜单栏应用，使用 SwiftUI、AppKit 和系统 SQLite。根目录下的 HTML、CSS、JS 仅供原型对照，不参与原生构建。

## 运行

在安装了 Xcode 的 Mac 上执行

```sh
swift test
bash build.sh
open dist/Pino.app
```

也可以用 Xcode 打开 Package.swift 编辑代码。请运行打包后的应用，菜单栏行为依赖应用包。脚本使用本地临时签名，没有发布签名和公证。重新构建前从菜单栏退出 Pino。

首次启动选择来源，完成引导后开始监测。悬停在屏幕中央顶部展开，鼠标停留在展开面板内时按 ⌘, 打开设置。没有任务时，也可以点击面板左上角的 Pino 图标打开设置。右键点击悬浮条始终可以打开设置。没有刘海时，在主屏幕顶部显示黑色悬浮条。菜单栏提供「显示任务」「设置」「关于 Pino」和「退出 Pino」。设置即时保存。

## Codex

默认读取 ~/.codex/state_5.sqlite 中最近更新的 64 个未归档主会话，按 rollout_path 定位 ~/.codex/sessions 下面的 JSONL。约每两秒增量检查一次。只扫描一周内更新过的日志，超过六小时没有写入的运行中任务不再显示。应用不修改 Codex 记录，不向外发送会话。可单独运行以下只读诊断，输出历史记录计数，不显示标题。

```sh
dist/Pino.app/Contents/MacOS/Pino --check
```

task_started 表示运行，request_user_input 函数调用表示等待，匹配的返回值恢复运行。task_complete 才进入完成列表，turn_aborted 不计完成。未写入日志的授权弹窗无法识别。首次接入之前完成的任务不会显示。

每次扫描都只读查询 Codex 的 thread_read_receipts。仅在 last_published_turn 与完成记录的 turn_id 一致，且 first_unread_turn 为空时自动移除。回执缺失、版本不兼容或使用 Claude Code、Cursor 时，保留 Pino 自身的已读逻辑。点击任务通过 codex://threads/<id> 请求系统打开对话，系统接受请求即视为已读。「全部已读」只清理 Pino 的记录。具体跳转取决于已安装客户端。私有日志格式变化时可能需要更新适配器。

## 可选 Hook

先把应用放在固定位置。从「设置 → Agent」复制相应配置，将 hooks 内事件数组合并进已有配置，保留原来的命令及其他设置。路径变动后重新复制。Pino 不会自动修改其他应用的配置。

- [Claude Code](https://code.claude.com/docs/en/hooks) 使用 ~/.claude/settings.json。提交、请求权限、工具返回、停止对应不同状态。点击可复制 claude --resume 命令，在对应项目终端恢复。
- [Cursor](https://cursor.com/docs/agent/hooks) 使用 ~/.cursor/hooks.json。提交后运行，仅 stop 的 completed 才进入右侧。点击可复制会话 ID。

- [Qoder](https://docs.qoder.com/extensions/hooks) 使用 ~/.qoder/settings.json。PermissionRequest 表示等待，PostToolUse 或 PostToolUseFailure 恢复运行。不同 Qoder 客户端只有在实际加载这份配置时才会出现。
- [千问办公](https://docs.qwenwork.cn/desktop/hooks) 实验性支持 ~/.qwenworkcn/settings.json。只将 notification_type 为 permission_prompt 的 Notification 视为等待。官网描述的是企业 HTTP Hook，Pino 的本地命令仅适用于支持命令 Hook 的版本。请勿把命令填入企业管理后台。
- [GitHub Copilot](https://code.visualstudio.com/docs/agent-customization/hooks) 使用 ~/.copilot/hooks/pino.json，CLI 和 VS Code 共用。自定义 COPILOT_HOME 时按实际目录保存，配置检查仅查默认路径。
- [Antigravity](https://antigravity.google/docs/hooks/) 将顶层 pino 项合并到 ~/.gemini/config/hooks.json。只对已完全空闲且结束原因为 NO_TOOL_CALL 或 TERMINAL_STEP_TYPE 的任务报完成。[Gemini CLI](https://geminicli.com/docs/hooks/reference/) 单独使用 ~/.gemini/settings.json。
- [Pi](https://docs.pi.dev/latest/extensions) 将「复制扩展」内容保存为 ~/.pi/agent/extensions/pino.ts，重新加载扩展。要求支持 agent_before_settle 与 agent_settled 的版本。扩展仅转发状态，UI 等待只覆盖扩展触发的阻塞提示。

Qoder 和千问办公都使用 UserPromptSubmit、Stop 和 SessionEnd。把复制结果中每个事件的数组元素追加到同名数组，缺少的事件才新建。已有同一来源的 Pino 命令时替换旧命令，避免重复安装。不要覆盖整个 settings.json。配置检查会读取默认配置文件，检查命令是否存在，不会执行其中的命令。旧版无来源的 --hook 仅兼容 Cursor 和 Claude Code。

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
