# Pino 接入指南

## Codex 读取方式与诊断

默认读取 ~/.codex/state_5.sqlite 中最近更新的 64 个未归档主会话，按 rollout_path 定位 ~/.codex/sessions 下面的 JSONL。约每两秒增量检查一次。只扫描一周内更新过的日志，超过六小时没有写入的运行中任务不再显示。应用不修改 Codex 记录，不向外发送会话。可单独运行以下只读诊断，输出历史记录计数，不显示标题。

```sh
dist/Pino.app/Contents/MacOS/Pino --check
```

`task_started` 表示本轮开始。同步提问（`request_user_input`）收到对应的调用结果后解除等待。异步提问（`request_user_input_async`）返回的 `accepted: true` 只表示问题已发出。Pino 按调用 ID 和题号匹配用户回复，本轮仍有未答问题时显示「待确认」，全部答完后恢复「运行中」。

本轮结束时清除待确认状态，只有 `task_complete` 计为完成。Pino 无法识别未写入日志的授权弹窗、跳过操作或未提交的草稿。首次接入之前完成的任务不会显示。

每次扫描都只读查询 Codex 的 thread_read_receipts。普通会话仅在 last_published_turn 与完成记录的 turn_id 一致，且 first_unread_turn 为空时自动移除。能读取回执表和会话来源时，自动任务和代理创建的会话（automation、agent_created_thread）只有在 first_unread_turn 非空时才列入「已完成 · 未读」。运行中和等待确认的任务不受影响。点击任务通过 `codex://threads/<id>` 请求系统打开对话，系统接受请求即视为已读。「全部已读」只清理 Pino 的记录。具体跳转取决于已安装客户端。私有日志格式变化时可能需要更新适配器。

## 各工具的接入配置、备份与修复

Qoder 提问时可能只触发 `PreToolUse`。Pino 只对其中的 `AskUserQuestion` 显示「待确认」，收到该工具的 `PostToolUse` 或 `PostToolUseFailure` 后解除等待。旧版已接入的用户升级后，请在「设置 → Agent」中点 Qoder 的「修复」，再新建会话。如果仍未生效，请重启 Qoder。

先把应用放在固定位置。在「设置 → Agent」点「接入」会备份现有文件并追加 Pino 的配置。点「卸载」移除管理记录中匹配的条目。配置未变时恢复原文件，若宿主改写了 JSON，则保留其他条目与相对顺序，格式可能变化。开关仅控制展示。移动应用后使用「更多 → 重新检查」和「修复」。手工添加的命令、已编辑的 Pi 文件、符号链接或不兼容的配置需要手动核对。

备份和安装记录保存在 ~/Library/Application Support/Pino/Installations，里面可能包含原配置中的敏感信息，请勿分享。卸载后仍保留 .bak 文件。命令行也可用 --install qoder 和 --uninstall qoder，已打开的 Pino 需重启以重新载入命令行修改的展示偏好。

- **Claude** 共用一个开关。开启后只读检查本机 Cowork 和 Chat，已有 Claude Code 设置会沿用。只看桌面记录无需安装 Hook。「接入 Code」会额外安装 Code Hook，「卸载 Code」保留桌面开关。
- **Cowork 和本地 Chat** 使用 `~/Library/Application Support/Claude/local-agent-mode-sessions/<账号>/<组织>` 中的 `local_*.json` 和对应目录下的 `audit.jsonl`。只检查最近一周更新的最多 64 份元数据，首次读取每份日志末尾最多 4 MiB，之后增量读取。Pino 从本地文件解析标题、标识和事件状态，不保存对话正文。只跟踪有用户提交记录的主会话。权限请求显示待确认，收到对应响应后恢复运行，主会话返回成功结果才提醒完成。失败结果不提醒，未写结束事件的任务可能残留至 6 小时后。
- 桌面端标为 `chat` 或 `main_chat` 的本地对话归入 Chat，普通本地任务和定时任务归入 Cowork。点击时通过 `claude://claude.ai/cowork/<本地会话 ID>` 请求定位。仅在云端的 Chat 缺少本地状态记录，暂不跟踪。以上依据 19.28495.1 安装包静态分析，未实机验证。
- [Claude Code](https://code.claude.com/docs/en/hooks) 使用 ~/.claude/settings.json。提交、请求权限、工具返回、停止对应不同状态。右键可复制 claude --resume 命令，在对应项目终端恢复。
- Claude 桌面端的 Code 标签页与 CLI 归在 Claude 下的 Code 模式。Pino 按 Hook 的 `session_id` 只读匹配 `~/Library/Application Support/Claude/claude-code-sessions/<账号>/<组织>/local_*.json` 中最近 8 天更新的记录。优先匹配 `cliSessionId`，缺失时使用去掉 `local_` 的 `sessionId`。仅对唯一匹配的未归档会话显示标题，点击时再次核对记录并请求 `claude://code/continue?session=<桌面会话 ID>`。标题不写入事件文件。已识别的终端任务仍回到原终端。该路径来自 19.28495.1 安装包，未经真机验证，需要相应账号已登录且允许深度链接和本机 Code 功能。点击后保留未读状态。
- Grok Build 3.34.23 与 [Cursor](https://cursor.com/docs/agent/hooks) 共用一个来源和 `~/.cursor/hooks.json`，命令行标识仍为 `cursor`。已接入 Cursor 的用户无需重复安装。`beforeSubmitPrompt` 表示运行，只有 `stop` 的 `completed` 表示完成。按 `generation_id` 区分轮次，忽略旧轮次的结束事件。点击桌面任务时，Pino 使用 `cursor://anysphere.cursor-deeplink/agent?id=<conversation_id>` 请求打开已有会话。该路径来自 Grok Build 3.34.23 安装包，尚未实机验证，旧版 Cursor 可能不支持。系统接受链接后仍保留未读状态。终端任务优先唤起原终端。右键可复制会话 ID。
- [Qoder](https://docs.qoder.com/extensions/hooks) 使用 ~/.qoder/settings.json。PermissionRequest 表示等待，PostToolUse 或 PostToolUseFailure 恢复运行。不同 Qoder 客户端只有在实际加载这份配置时才会出现。Pino 按会话 ID 只读查询 Qoder 桌面端的会话标题，标题不可用时显示 ID 前 8 位。Pino 按会话 ID 从 ~/.qoder/logs/sessions 的文件名定位 runs 下的 manifest.json，只在本机判断启动参数，不保存命令或提示词。Pino 会隐藏所有使用 `-p` 或 `--print` 的非交互调用，包括手动执行的命令，无论输出格式如何。交互式会话和无法判断运行方式的事件仍会显示。点击未归档的本地普通会话时，Pino 通过 `qoder://chat/open` 打开 Qoder 桌面端（已在 0.6.9 验证），等桌面端回执确认已读。自动化任务、仅存在于 CLI 的会话或无法匹配的记录可复制会话 ID。
- 千问办公 2.6.0 优先只读 ~/.qwenworkcn/.harness/flash-cli/qwenwork/qwenwork.db，点「断开」停止读取，不修改千问办公配置。仅查看近一周最多 64 个未归档主会话的标题及最新消息的状态、时间与标识，不提取消息正文。优先显示 agents.db 中的桌面端会话标题，找不到时沿用 qwenwork.db 中的标题，两者都为空时显示会话 ID 后 8 位。正常 stop 且有完成时间才报完成。暂不能判断授权等待。私有库结构变化可能影响识别。没有此库时保留实验性本地命令 Hook，需客户端支持；[企业 HTTP Hook](https://docs.qwenwork.cn/desktop/hooks) 不适用。
- [GitHub Copilot](https://code.visualstudio.com/docs/agent-customization/hooks) 使用 ~/.copilot/hooks/pino.json，CLI 和 VS Code 共用。自定义 COPILOT_HOME 时按实际目录保存，配置检查仅查默认路径。
- [Antigravity](https://antigravity.google/docs/hooks/) 将顶层 `pino` 项合并到 `~/.gemini/config/hooks.json`。`PreInvocation` 表示运行，按可用的 `executionId` 区分执行。只有 `Stop` 报告 `fullyIdle: true`、无错误且原因为 `NO_TOOL_CALL` 或 `TERMINAL_STEP_TYPE` 时才提醒完成。针对桌面版 2.41.1，Pino 按事件中的会话 ID 只读查询 `~/.gemini/antigravity/conversation_summaries.db` 的标题，查不到则显示短 ID。标题不写入事件文件。该版本的 `antigravity://open` 只处理项目选择和提示词，未发现按 ID 打开已有会话的外部入口。点击桌面任务会唤起 Antigravity。如果已在「系统设置 → 隐私与安全性 → 辅助功能」授权 Pino，Pino 会尝试在当前窗口中点击 ID 完全匹配的 `/c/<会话 ID>` 链接（实验性，未实机验证）。若侧栏折叠、会话未加载或客户端未提供可访问的链接，可能只能唤起应用。Pino 不主动请求权限，不自动标记已读。右键可复制会话 ID。[Gemini CLI](https://geminicli.com/docs/hooks/reference/) 单独使用 `~/.gemini/settings.json`。
- [Pi](https://docs.pi.dev/latest/extensions) 将「复制扩展」内容保存为 ~/.pi/agent/extensions/pino.ts，重新加载扩展。要求支持 agent_before_settle 与 agent_settled 的版本。新版扩展随状态事件发送会话名，名称会保存在本地事件文件中。未命名时显示 ID 前 8 位。旧版扩展需要更新并重新加载。UI 等待只覆盖扩展触发的阻塞提示。

手工接入可在更多菜单复制配置。把每个事件的数组元素追加到同名数组，缺少的事件才新建。不要覆盖整个 settings.json。旧版无来源的 --hook 仅兼容 Cursor 和 Claude Code。

## 点击任务

无法直接跳转时，Pino 会尝试激活或启动对应应用，例如千问办公。新收到的 Hook 事件会在本机记录可识别的父应用标识，优先打开该终端或编辑器。无需重新安装 Hook 或授予新权限。多个窗口或标签页之间无法保证选中原来的一个，也不会自动执行恢复命令。

仅激活应用不会清除未读。找不到应用时会提示复制。展开任务列表后，右键任一任务可复制会话 ID，Claude Code 还可复制恢复命令。

## 完成提醒与已读同步

完成提醒在悬浮条展示 5 分钟，之后仍可展开面板查看未读任务。运行中和待确认不受这个时限影响。右键单条可标为已读。Pino 不向宿主写回已读。

在 Qoder 桌面端手动终止任务后，即使没有收到 Stop 事件，Pino 也会检查最新一轮的回复状态。如果助手回复标记为 `interrupted`，且更新时间不早于最近一次 Hook 事件，Pino 会隐藏该任务，不计入完成未读。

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

## 自定义来源与命令示例

打开「自定义」后，可用下面两条命令演示一轮任务。重复演示时换用新的 turn。session 和 turn 使用 1 至 128 个英文字母、数字、下划线或短横线。不同工具请给 session 加不同前缀。seq 为同轮递增正整数。可选 project 仅传目录名，多个同时等待的请求用 request 区分。支持 started、progress、waiting、resolved、completed、failed、cancelled、closed。请先发送 started，只有 completed 进入未读。

~~~sh
PINO="$PWD/dist/Pino.app/Contents/MacOS/Pino"
printf '%s' '{"v":1,"source":"custom","session":"demo","turn":"1","seq":1,"kind":"started"}' | "$PINO" --event
printf '%s' '{"v":1,"source":"custom","session":"demo","turn":"1","seq":2,"kind":"completed"}' | "$PINO" --event
~~~
