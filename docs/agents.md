# Pino 接入指南

## Codex 读取方式与诊断

默认读取 ~/.codex/state_5.sqlite 中最近更新的 64 个未归档主会话，按 rollout_path 定位 ~/.codex/sessions 下面的 JSONL。约每两秒增量检查一次。只扫描一周内更新过的日志，超过六小时没有写入的运行中任务不再显示。应用不修改 Codex 记录，不向外发送会话。可单独运行以下只读诊断，输出历史记录计数，不显示标题。

```sh
dist/Pino.app/Contents/MacOS/Pino --check
```

task_started 表示运行，request_user_input 函数调用表示等待，匹配的返回值恢复运行。task_complete 才进入完成列表，turn_aborted 不计完成。未写入日志的授权弹窗无法识别。首次接入之前完成的任务不会显示。

每次扫描都只读查询 Codex 的 thread_read_receipts。仅在 last_published_turn 与完成记录的 turn_id 一致，且 first_unread_turn 为空时自动移除。回执缺失、版本不兼容或使用 Claude Code、Cursor 时，保留 Pino 自身的已读逻辑。点击任务通过 `codex://threads/<id>` 请求系统打开对话，系统接受请求即视为已读。「全部已读」只清理 Pino 的记录。具体跳转取决于已安装客户端。私有日志格式变化时可能需要更新适配器。

## 各工具的接入配置、备份与修复

先把应用放在固定位置。在「设置 → Agent」点「接入」会备份现有文件并追加 Pino 的配置。点「卸载」移除管理记录中匹配的条目。配置未变时恢复原文件，若宿主改写了 JSON，则保留其他条目与相对顺序，格式可能变化。开关仅控制展示。移动应用后使用「更多 → 重新检查」和「修复」。手工添加的命令、已编辑的 Pi 文件、符号链接或不兼容的配置需要手动核对。

备份和安装记录保存在 ~/Library/Application Support/Pino/Installations，里面可能包含原配置中的敏感信息，请勿分享。卸载后仍保留 .bak 文件。命令行也可用 --install qoder 和 --uninstall qoder，已打开的 Pino 需重启以重新载入命令行修改的展示偏好。

- [Claude Code](https://code.claude.com/docs/en/hooks) 使用 ~/.claude/settings.json。提交、请求权限、工具返回、停止对应不同状态。右键可复制 claude --resume 命令，在对应项目终端恢复。
- [Cursor](https://cursor.com/docs/agent/hooks) 使用 ~/.cursor/hooks.json。提交后运行，仅 stop 的 completed 才进入右侧。右键可复制会话 ID。
- [Qoder](https://docs.qoder.com/extensions/hooks) 使用 ~/.qoder/settings.json。PermissionRequest 表示等待，PostToolUse 或 PostToolUseFailure 恢复运行。不同 Qoder 客户端只有在实际加载这份配置时才会出现。Pino 按会话 ID 只读查询 Qoder 桌面端的会话标题，匹配不到时显示 ID 前 8 位。点击未归档的本地普通会话时，Pino 通过 `qoder://chat/open` 打开 Qoder 桌面端（已在 0.6.9 验证），等桌面端回执确认已读。自动化任务、仅存在于 CLI 的会话或无法匹配的记录可复制会话 ID。
- 千问办公 2.6.0 优先只读 ~/.qwenworkcn/.harness/flash-cli/qwenwork/qwenwork.db，点「断开」停止读取，不修改千问办公配置。仅查看近一周最多 64 个未归档主会话的标题及最新消息的状态、时间与标识，不提取消息正文。标题为空时显示会话 ID 后 8 位。正常 stop 且有完成时间才报完成。暂不能判断授权等待。私有库结构变化可能影响识别。没有此库时保留实验性本地命令 Hook，需客户端支持；[企业 HTTP Hook](https://docs.qwenwork.cn/desktop/hooks) 不适用。
- [GitHub Copilot](https://code.visualstudio.com/docs/agent-customization/hooks) 使用 ~/.copilot/hooks/pino.json，CLI 和 VS Code 共用。自定义 COPILOT_HOME 时按实际目录保存，配置检查仅查默认路径。
- [Antigravity](https://antigravity.google/docs/hooks/) 将顶层 pino 项合并到 ~/.gemini/config/hooks.json。只对已完全空闲且结束原因为 NO_TOOL_CALL 或 TERMINAL_STEP_TYPE 的任务报完成。[Gemini CLI](https://geminicli.com/docs/hooks/reference/) 单独使用 ~/.gemini/settings.json。
- [Pi](https://docs.pi.dev/latest/extensions) 将「复制扩展」内容保存为 ~/.pi/agent/extensions/pino.ts，重新加载扩展。要求支持 agent_before_settle 与 agent_settled 的版本。新版扩展随状态事件发送会话名，名称会保存在本地事件文件中。未命名时显示 ID 前 8 位。旧版扩展需要更新并重新加载。UI 等待只覆盖扩展触发的阻塞提示。

手工接入可在更多菜单复制配置。把每个事件的数组元素追加到同名数组，缺少的事件才新建。不要覆盖整个 settings.json。旧版无来源的 --hook 仅兼容 Cursor 和 Claude Code。

## 点击任务

无法直接跳转时，Pino 会尝试激活或启动对应应用，例如千问办公。新收到的 Hook 事件会在本机记录可识别的父应用标识，优先打开该终端或编辑器。无需重新安装 Hook 或授予新权限。多个窗口或标签页之间无法保证选中原来的一个，也不会自动执行恢复命令。

仅激活应用不会清除未读。找不到应用时会提示复制。展开任务列表后，右键任一任务可复制会话 ID，Claude Code 还可复制恢复命令。

## 完成提醒与已读同步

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

## 自定义来源与命令示例

打开「自定义」后，可用下面两条命令演示一轮任务。重复演示时换用新的 turn。session 和 turn 使用 1 至 128 个英文字母、数字、下划线或短横线。不同工具请给 session 加不同前缀。seq 为同轮递增正整数。可选 project 仅传目录名，多个同时等待的请求用 request 区分。支持 started、progress、waiting、resolved、completed、failed、cancelled、closed。请先发送 started，只有 completed 进入未读。

~~~sh
PINO="$PWD/dist/Pino.app/Contents/MacOS/Pino"
printf '%s' '{"v":1,"source":"custom","session":"demo","turn":"1","seq":1,"kind":"started"}' | "$PINO" --event
printf '%s' '{"v":1,"source":"custom","session":"demo","turn":"1","seq":2,"kind":"completed"}' | "$PINO" --event
~~~
