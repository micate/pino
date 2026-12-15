# Pino 多 Agent 接入方案

## 当前实现与提案的差异

实际使用以 [README](../README.md) 为准。下文保留最初的分批计划。当前增加 Qoder、千问办公、GitHub Copilot、Pi、Antigravity、Gemini CLI 和自定义来源。Copilot CLI 与 VS Code 共用配置，按一个来源展示。Devin、OpenCode、Kiro 等仍待验证。

本机检查发现 Qoder 和千问办公的用户配置中各有六个可复用的事件名称。两者的等待信号不同，分别使用 PermissionRequest 与 Notification.permission_prompt。仅凭 session_id 不能区分这两家和 Claude Code。千问办公的公开文档描述企业 HTTP Hook，本地命令兼容性还需实测。Qoder IDE、QoderWake 不单独推断来源。

通用协议第一版要求 turn 和 seq，接收时间以本机为准。当前未实现实例命名空间、全量历史去重、自动删除过期文件和已读键、子任务等待汇总。没有可靠轮次 ID 的客户端仍可能受到迟到事件影响。Hook 是对响应结束的观察，其他 Hook 强制续跑时可能短暂误报完成。

2026-12-15 · 设计提案。范围是 Mac 本机的编程任务。优先回答三件事：谁在运行，谁需要我操作，谁刚结束且还没看。Pino 不代替用户批准操作，不托管 Agent 进程。

## 接入顺序

按能否定位同一会话、区分主轮次与工具调用、识别取消、复用已有代码排序。下列新增项依据官方文档评估，尚未实机验收。每一项独立发布，缺失的能力在设置里明示。

|批次|来源与依据|接入方式与验收重点|
|---|---|---|
|现有|Codex|保留 SQLite 和 JSONL 只读扫描、匹配轮次的已读回执和深链。日志未记录的权限弹窗不可见。|
|现有|[Claude Code](https://code.claude.com/docs/en/hooks)|保留提交、权限请求、工具返回、停止与恢复命令。补测拒绝权限后继续、停止后被其他 Hook 要求续跑。|
|现有|[Cursor](https://cursor.com/docs/agent/hooks)|保留提交、仅 completed 完成和复制 ID。核对 generation_id 能否隔离迟到的 stop。|
|1|[GitHub Copilot CLI](https://docs.github.com/en/copilot/reference/hooks-reference)|用 userPromptSubmitted 和 agentStop 跟踪主轮次。忽略 subagentStop，sessionEnd 仅收尾。验证错误后是否还发 agentStop。|
|1|[VS Code Copilot](https://code.visualstudio.com/docs/agent-customization/hooks)|复用 Copilot 解析器，单独验证配置作用域、字段大小写和会话 ID。排查全局与项目配置重复触发。|
|1|[Devin Local 与 Devin CLI](https://docs.devin.ai/desktop/devin-local/customizations)|共用配置格式，分别验证会话标识、提交和停止信号。若只有工具事件则暂缓发布。|
|按需|[旧版 Windsurf Cascade](https://docs.windsurf.com/de/windsurf/cascade/hooks)|用 trajectory_id 关联 pre_user_prompt 与 post_cascade_response。验证中断和多步回复，不启用带 transcript 的事件。|
|2|[Pi](https://docs.pi.dev/latest/extensions)|扩展转发 agent_start、agent_settled 和 ui_prompt_start/end。自动重试期间的 agent_end 不报完成。验证等待事件是否确需用户操作。|
|2|[OpenCode](https://opencode.ai/docs/build/plugins/migrate-v1)|做版本化插件，先核对当前 SDK 的运行、错误、权限及父子会话事件。旧版 session.idle 只能证明空闲。|
|2|[Antigravity](https://antigravity.google/docs/hooks/)|首次 PreInvocation 可作为运行证据，PostInvocation 仅代表一次模型调用结束。分别验证 IDE、CLI 的 Stop、续跑与会话标识。|
|2|[Kiro](https://kiro.dev/docs/hooks/types/)|按 CLI 版本和 IDE 分开采样，先验证主任务结束能否和 SubagentStop 分开。|
|按需|[Gemini CLI](https://geminicli.com/docs/hooks/reference/)|BeforeAgent、AfterAgent 配对，验证重试。考虑到[个人用户迁移](https://developers.google.com/gemini-code-assist/docs/deprecations/code-assist-individuals)，优先覆盖 Antigravity。|

待调研池包括 Cline、Roo Code、Factory Droid、Qwen Code、TRAE、CodeBuddy、通义灵码、Aider、Zed、JetBrains Junie。先确认当前可用版本和本地事件接口。对通过编辑器运行的外部 Agent，优先从实际执行方采集，避免编辑器和 CLI 各报一次。云端任务另行评估授权与联网，不纳入本地默认方案。

## 从现有代码迁移

1. 在 Activity.swift 为 Agent 增加稳定英文 ID，将展示名、图标、接入方式、配置位置、可识别状态、返回会话方式集中到来源描述表。保留旧 rawValue 解码与 UserDefaults 选择。Views.swift 的引导和设置共用该表，列表可滚动，新增来源默认关闭。
2. main.swift 支持 `Pino --hook copilot-cli userPromptSubmitted`。由配置明确指定来源和事件，兼容载荷缺少事件名的客户端。有载荷事件名时校验一致性。旧 `--hook` 仅保留 Claude 和 Cursor 兼容路径。Hook.swift 分离各家配置生成器、解析器和写入逻辑。配置按客户端要求生成，保留已有命令，提供移除说明。
3. Codex 继续输出只读快照。Hook 和插件统一输出下表事件，由同一个状态处理器生成 Activity。插件可用 `Pino --event` 从标准输入接收精简 JSON，先作为内部协议。沿用本地 Events 目录，扫描一次后按来源分组。
4. Store.swift 按能力选择打开对话、复制恢复命令或复制 ID。复制不自动标已读，提供单条已读。仅在系统接受深链、收到匹配回执或用户明确标记时清除未读。保留全部已读。

### 内部事件示例

```json
{"v":1,"source":"pi","session":"s1","turn":"t2","kind":"waiting","request":"r1","seq":3,"at":"2026-12-15T04:00:00Z","project":"Pino"}
```

必填 v、source、session、kind。其余字段有可靠值才传。缺时间用接收时间。可选 parent 标识子会话。会话键使用来源、实例作用域和会话 ID，项目名只用于展示。来源无轮次 ID 时，在明确的新提交处分配本地轮次，重复开始信号沿用当前轮次。

|事件|处理规则|
|---|---|
|started / progress|显示运行中。普通工具进度不能清除其他未决请求。|
|waiting / resolved|维护请求集合，最后一个请求解除后恢复运行。缺少请求 ID 时仅采用该来源验证过的恢复信号。|
|completed|仅主轮次正常结束进入未读，含义为本轮回复结束。子任务结束、工具结束、进程退出均不足以推断完成。|
|failed / cancelled / closed|清除对应活跃状态，保留已确认的历史完成记录。无法判断结束原因时仅结束展示。|

同会话默认只显示最新轮次。完成键优先使用会话键和轮次 ID，避免重复投递让已读任务复活。保留旧时间戳键直到旧记录过期。按来源序号或轮次过滤迟到事件。无可靠顺序时不能保证跨轮归属，有歧义就不新增未读。子任务默认隐藏，只有能关联到主任务且明确需要用户处理时才汇总等待。

### 本地可靠性与隐私

- 同一会话跨进程加锁后读取、更新并原子替换快照，文件名用会话键摘要。目录 0700，文件 0600。沿用活跃 6 小时、完成 7 天的窗口，定期清理过期快照和相应已读键。
- 限制标准输入大小，校验字段类型、长度和来源白名单。仅保留状态必需的元数据，丢弃提示词、回复、工具参数和完整路径。命令模板只接受经过该来源校验的 ID。观察失败遵守宿主的放行约定，不输出控制决策。
- 设置区分未配置、等待首个事件、最近收到事件和解析失败。无法读取配置时显示未知。关闭展示后明确说明已安装的 Hook 仍可能写入。提供复制配置、测试和卸载步骤，首版不自动改写其他应用配置。

## 交付与验收

1. 先给现有三家补回归测试，迁移来源路由和已读键。验证旧配置、旧事件文件、旧偏好、首次接入不回放历史、重启后已读不反弹。
2. 以 Copilot CLI 走通第一条新增路径。每家记录客户端版本、配置范围、脱敏样例、真实事件顺序和跳转结果。再接 VS Code 与 Devin Local。没有稳定会话键就暂缓发布，仅有开始和结束信号就只开放两态。
3. 用 Pi 验证插件协议，再接 OpenCode 等。扩展 `--check`，按来源报告最近事件时间、有效记录数和错误类型，不打印内容或 ID。
4. 每次运行 `swift test` 和 `bash build.sh`。用打包应用分别演练并发会话、同会话连续两轮、批准与拒绝、取消、失败、子任务、重复与乱序投递、应用重启、移动应用及卸载 Hook。验收要求为不串来源、不重复提醒、不把已知失败报为完成、关闭 Pino 后宿主仍能正常工作。
