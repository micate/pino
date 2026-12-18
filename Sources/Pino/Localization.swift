import SwiftUI

enum AppLanguage: String, CaseIterable {
    case system, simplified = "zh-Hans", traditional = "zh-Hant", english = "en", japanese = "ja", korean = "ko"

    static let key = "interfaceLanguage"
    static func resolve(_ choice: String?, preferred: [String]) -> Self {
        if let choice, let language = Self(rawValue: choice), language != .system { return language }
        for identifier in preferred {
            let language = Locale.Language(identifier: identifier)
            switch language.languageCode?.identifier {
            case "zh", "yue":
                return language.script?.identifier == "Hant" ? .traditional : .simplified
            case "en": return .english
            case "ja": return .japanese
            case "ko": return .korean
            default: continue
            }
        }
        return .english
    }

    static var current: Self {
        resolve(UserDefaults.standard.string(forKey: key), preferred: Locale.preferredLanguages)
    }

    var locale: Locale { Locale(identifier: rawValue) }

    var name: String {
        switch self {
        case .system: L("跟随系统")
        case .simplified: "简体中文"
        case .traditional: "繁體中文"
        case .english: "English"
        case .japanese: "日本語"
        case .korean: "한국어"
        }
    }

    func text(_ key: String) -> String {
        guard let entry = Self.translations[key] else { return key }
        switch self {
        case .traditional: return entry.hant
        case .english: return entry.en
        case .japanese: return entry.ja
        case .korean: return entry.ko
        default: return key
        }
    }

    static let translations: [String: (hant: String, en: String, ja: String, ko: String)] = [
        "已接入": ("已連接", "Connected", "接続済み", "연결됨"),
        "已卸载": ("已移除", "Uninstalled", "削除済み", "제거됨"),
        "只读模式": ("唯讀模式", "Read-only mode", "読み取り専用モード", "읽기 전용 모드"),
        "有效记录：%d": ("有效記錄：%d", "Valid records: %d", "有効な記録：%d 件", "유효한 기록: %d개"),
        "无连接": ("未連接", "Disconnected", "未接続", "연결 안 됨"),
        "尚未确认已读的完成记录": ("尚未標為已讀的完成記錄", "Unread completed tasks", "未読の完了タスク", "읽지 않은 완료 작업"),
        "语言": ("語言", "Language", "言語", "언어"),
        "跟随系统": ("跟隨系統", "System Default", "システム設定に従う", "시스템 설정 따르기"),
        "显示任务": ("顯示任務", "Show Tasks", "タスクを表示", "작업 보기"),
        "设置…": ("設定…", "Settings…", "設定…", "설정…"),
        "关于 Pino": ("關於 Pino", "About Pino", "Pino について", "Pino 정보"),
        "退出 Pino": ("結束 Pino", "Quit Pino", "Pino を終了", "Pino 종료"),
        "设置": ("設定", "Settings", "設定", "설정"),
        "通用": ("一般", "General", "一般", "일반"),
        "更新": ("更新", "Updates", "アップデート", "업데이트"),
        "Agent": ("Agent", "Agents", "エージェント", "에이전트"),
        "自定义": ("自訂", "Custom", "カスタム", "사용자 지정"),
        "千问办公": ("千問辦公", "Qwen Work", "Qwen Work", "Qwen Work"),
        "待确认": ("待確認", "Awaiting confirmation", "確認待ち", "확인 대기 중"),
        "运行中": ("執行中", "Running", "実行中", "실행 중"),
        "已完成 · 未读": ("已完成 · 未讀", "Completed · Unread", "完了 · 未読", "완료 · 읽지 않음"),
        "内容已隐藏": ("內容已隱藏", "Content hidden", "内容は非表示です", "내용 숨김"),
        "需要确认": ("需要確認", "Needs confirmation", "要確認", "확인 필요"),
        "复制会话 ID": ("複製工作階段 ID", "Copy Session ID", "セッション ID をコピー", "세션 ID 복사"),
        "复制恢复命令": ("複製恢復指令", "Copy Resume Command", "再開コマンドをコピー", "재개 명령어 복사"),
        "标为已读": ("標為已讀", "Mark as Read", "既読にする", "읽음으로 표시"),
        "打开 Pino 设置": ("開啟 Pino 設定", "Open Pino Settings", "Pino の設定を開く", "Pino 설정 열기"),
        "任务数：%d": ("任務數：%d", "Tasks: %d", "タスク数：%d", "작업 수: %d"),
        "另有 %d 个来源": ("另有 %d 個來源", "Additional sources: %d", "ほか %d 件のソース", "추가 소스 %d개"),
        "展开其余 %d 个来源": ("展開其餘 %d 個來源", "Show remaining sources (%d)", "残り %d 件のソースを表示", "나머지 소스 %d개 보기"),
        "暂无进行中或未读的任务": ("暫無進行中或未讀的任務", "No active or unread tasks", "進行中または未読のタスクはありません", "진행 중이거나 읽지 않은 작업이 없습니다"),
        "全部已读": ("全部已讀", "Mark All as Read", "すべて既読にする", "모두 읽음으로 표시"),
        "只读": ("唯讀", "Read-only", "読み取り専用", "읽기 전용"),
        "已发现": ("已偵測", "Detected", "検出済み", "감지됨"),
        "打开开关即可接入，无需 Hook": ("開啟即可連接，無需 Hook", "Turn on to connect without hooks", "オンにすると Hook なしで接続", "켜면 Hook 없이 연결됩니다"),
        "Cowork、Chat 本地只读 · Code ": ("Cowork、Chat 本機唯讀 · Code ", "Cowork & Chat read-only · Code ", "Cowork、Chat は読み取り専用 · Code ", "Cowork, Chat 읽기 전용 · Code "),
        "断开": ("中斷連接", "Disconnect", "切断", "연결 해제"),
        "接入": ("連接", "Connect", "接続", "연결"),
        "卸载": ("移除", "Uninstall", "削除", "제거"),
        "修复": ("修復", "Repair", "修復", "복구"),
        "复制配置": ("複製設定", "Copy Configuration", "設定をコピー", "구성 복사"),
        "重新检查": ("重新檢查", "Check Again", "再確認", "다시 확인"),
        "复制示例": ("複製範例", "Copy Example", "例をコピー", "예시 복사"),
        "无法更新接入配置": ("無法更新連接設定", "Couldn’t update connection settings", "接続設定を更新できません", "연결 설정을 업데이트할 수 없습니다"),
        "好": ("好", "OK", "OK", "확인"),
        "悬停展开": ("游標停留時展開", "Expand on hover", "ポインタを合わせて展開", "마우스를 올리면 펼치기"),
        "动态效果": ("動畫效果", "Animations", "アニメーション", "애니메이션"),
        "隐藏任务标题和项目名": ("隱藏任務標題和專案名稱", "Hide task titles and project names", "タスク名とプロジェクト名を隠す", "작업 제목 및 프로젝트 이름 숨기기"),
        "右键点击刘海，或在展开时按 ⌘, 打开设置。": ("在瀏海上按右鍵，或在展開時按 ⌘, 開啟設定。", "Right-click the notch or press ⌘, while expanded to open Settings.", "ノッチを右クリックするか、展開中に ⌘, を押して設定を開きます。", "노치를 우클릭하거나 펼친 상태에서 ⌘,를 눌러 설정을 여세요."),
        "当前版本": ("目前版本", "Current version", "現在のバージョン", "현재 버전"),
        "软件更新": ("軟體更新", "Software Update", "ソフトウェアアップデート", "소프트웨어 업데이트"),
        "开启自动更新后，Pino 会在后台下载新版本，并在退出时安装。": ("開啟自動更新後，Pino 會在背景下載新版本，並在結束時安裝。", "With automatic updates on, Pino downloads updates in the background and installs them when you quit.", "自動更新を有効にすると、バックグラウンドで新版をダウンロードし、終了時にインストールします。", "자동 업데이트를 켜면 백그라운드에서 새 버전을 다운로드하고 종료할 때 설치합니다."),
        "接入会备份配置并追加 Pino 命令。卸载只移除 Pino 管理的内容。开关仅控制显示。修改后请在客户端新建会话，必要时重新启动客户端。": ("連接時會備份設定並加入 Pino 指令。移除時只會刪除 Pino 管理的內容。開關僅控制顯示。變更後請建立新工作階段，必要時重新啟動用戶端。", "Connecting backs up your configuration and adds Pino commands. Uninstall removes only items managed by Pino. Switches control visibility. Start a new session after changes and restart the client if needed.", "接続時に設定をバックアップし、Pino のコマンドを追加します。削除の対象は Pino の管理項目のみです。スイッチは表示を切り替えます。変更後に新しいセッションを開始し、必要に応じてクライアントを再起動してください。", "연결 시 설정을 백업하고 Pino 명령을 추가합니다. 제거 시 Pino가 관리하는 항목만 삭제합니다. 스위치는 표시 여부를 제어합니다. 변경 후 새 세션을 시작하고 필요하면 클라이언트를 다시 시작하세요."),
        "欢迎使用 Pino": ("歡迎使用 Pino", "Welcome to Pino", "Pino へようこそ", "Pino에 오신 것을 환영합니다"),
        "悬停在屏幕顶部查看任务，点击返回 Codex 会话。\nPino 只在本机读取任务状态。": ("將游標移至螢幕頂端查看任務，按一下返回 Codex 工作階段。\nPino 只在本機讀取任務狀態。", "Hover at the top of the screen to see tasks. Click to return to a Codex session.\nPino reads task status only on this Mac.", "画面上部にポインタを合わせてタスクを確認し、クリックして Codex セッションに戻ります。\nPino はこの Mac 上でのみタスクの状態を読み取ります。", "화면 상단에 마우스를 올려 작업을 보고 클릭해 Codex 세션으로 돌아가세요.\nPino는 이 Mac에서만 작업 상태를 읽습니다."),
        "选择要显示的 Agent": ("選擇要顯示的 Agent", "Choose agents to show", "表示するエージェントを選択", "표시할 에이전트 선택"),
        "已完成的任务移到右侧": ("已完成的任務移到右側", "Completed tasks move to the right", "完了したタスクは右に移動します", "완료된 작업은 오른쪽으로 이동합니다"),
        "运行中和待确认的任务在左侧": ("執行中和待確認的任務在左側", "Running and pending tasks appear on the left", "実行中と確認待ちのタスクは左に表示されます", "실행 중이거나 확인 대기 중인 작업은 왼쪽에 표시됩니다"),
        "示例任务 · 实际列表仅显示本机活动": ("範例任務 · 實際清單僅顯示本機活動", "Example task · Only local activity appears in your list", "表示例 · 実際の一覧にはこの Mac の活動のみ表示されます", "예시 작업 · 실제 목록에는 로컬 활동만 표시됩니다"),
        "上一步": ("上一步", "Back", "戻る", "이전"),
        "继续": ("繼續", "Continue", "続ける", "계속"),
        "开始使用 Pino": ("開始使用 Pino", "Start Using Pino", "Pino を使い始める", "Pino 시작하기"),
        "模拟完成任务": ("模擬完成任務", "Simulate Completion", "完了をシミュレート", "완료 시뮬레이션"),
        "检查更新…": ("檢查更新…", "Check for Updates…", "アップデートを確認…", "업데이트 확인…"),
        "立即更新": ("立即更新", "Update Now", "今すぐ更新", "지금 업데이트"),
        "每天检查更新": ("每天檢查更新", "Check for updates daily", "毎日アップデートを確認", "매일 업데이트 확인"),
        "自动下载并安装更新": ("自動下載並安裝更新", "Automatically download and install updates", "アップデートを自動でダウンロードしてインストール", "업데이트 자동 다운로드 및 설치"),
        "更新日志": ("更新日誌", "Release Notes", "更新履歴", "업데이트 내역"),
        "完成": ("完成", "Done", "完了", "완료"),
        "暂无更新日志": ("暫無更新日誌", "No release notes available", "更新履歴はありません", "업데이트 내역이 없습니다"),
        "在对应项目终端中执行恢复命令。": ("在對應專案的終端機執行恢復指令。", "Run the resume command in the project’s terminal.", "プロジェクトのターミナルで再開コマンドを実行してください。", "프로젝트 터미널에서 재개 명령어를 실행하세요."),
        "无法直接定位此会话，可复制会话 ID。": ("無法直接開啟此工作階段，可複製其 ID。", "This session can’t be opened directly. You can copy its ID.", "直接開けないため、セッション ID をコピーできます。", "이 세션을 직접 열 수 없습니다. 세션 ID를 복사할 수 있습니다."),
        "取消": ("取消", "Cancel", "キャンセル", "취소"),
        "配置格式不兼容、已被修改或存在同名命令。请检查配置，原文件未覆盖。": ("設定格式不相容、已修改或有同名指令。請檢查設定，原始檔未被覆寫。", "Check for an incompatible format, configuration changes or duplicate commands. The original file was preserved.", "形式の非互換、設定の変更、コマンド名の重複がないか確認してください。元のファイルは保持されています。", "호환되지 않는 형식, 설정 변경 또는 중복 명령을 확인하세요. 원본 파일은 유지됩니다."),
        "只读访问本机会话": ("唯讀存取本機工作階段", "Read-only access to local sessions", "ローカルセッションの読み取り専用", "로컬 세션 읽기 전용"),
        "Cowork、Chat 只读本地记录 · Code 使用 Hook": ("Cowork、Chat 唯讀本機記錄 · Code 使用 Hook", "Cowork & Chat read local history · Code uses hooks", "Cowork、Chat はローカル履歴を参照 · Code は Hook を使用", "Cowork, Chat은 로컬 기록 읽기 · Code는 Hook 사용"),
        "标准输入 · JSON v1": ("標準輸入 · JSON v1", "Standard input · JSON v1", "標準入力 · JSON v1", "표준 입력 · JSON v1"),
        "安装 TypeScript 扩展": ("安裝 TypeScript 擴充功能", "Install the TypeScript extension", "TypeScript 拡張機能をインストール", "TypeScript 확장 설치"),
        "CLI 和 VS Code 共用 · 运行与完成": ("CLI 和 VS Code 共用 · 執行與完成", "CLI & VS Code · Running and completed", "CLI と VS Code 共通 · 実行と完了", "CLI 및 VS Code 공용 · 실행 및 완료"),
        "Hook · 运行与完成": ("Hook · 執行與完成", "Hooks · Running and completed", "Hook · 実行と完了", "Hook · 실행 및 완료"),
        "Hook · 运行、待确认与完成": ("Hook · 執行、待確認與完成", "Hooks · Running, pending and completed", "Hook · 実行、確認待ち、完了", "Hook · 실행, 확인 대기 및 완료"),
        "等待事件": ("等待事件", "Waiting for events", "イベント待ち", "이벤트 대기 중"),
        "未找到配置": ("找不到設定", "Configuration not found", "設定が見つかりません", "구성을 찾을 수 없음"),
        "配置不可读": ("無法讀取設定", "Can’t read configuration", "設定を読み取れません", "구성을 읽을 수 없음"),
        "未检测到 Pino 扩展": ("未偵測到 Pino 擴充功能", "Pino extension not detected", "Pino 拡張機能が見つかりません", "Pino 확장이 감지되지 않음"),
        "等待扩展事件": ("等待擴充功能事件", "Waiting for extension events", "拡張機能のイベント待ち", "확장 이벤트 대기 중"),
        "配置格式无法识别": ("無法辨識設定格式", "Unknown configuration format", "不明な設定形式", "알 수 없는 구성 형식"),
        "Pino Hook 已停用": ("Pino Hook 已停用", "Pino hook disabled", "Pino Hook は無効です", "Pino Hook 비활성화됨"),
        "未检测到 Pino Hook": ("未偵測到 Pino Hook", "Pino hook not detected", "Pino Hook が見つかりません", "Pino Hook이 감지되지 않음"),
        "等待 Hook 事件": ("等待 Hook 事件", "Waiting for hook events", "Hook イベント待ち", "Hook 이벤트 대기 중"),
        "仅配置 %d/%d 个事件": ("僅設定 %d/%d 個事件", "Events configured: %d/%d", "設定済みイベント：%d/%d", "구성된 이벤트: %d/%d"),
        "已连接 · 本机会话": ("已連接 · 本機工作階段", "Connected · Local sessions", "接続済み · ローカルセッション", "연결됨 · 로컬 세션"),
        "未能读取本机会话库": ("無法讀取本機工作階段資料庫", "Can’t read local session database", "ローカルセッションのデータベースを読み取れません", "로컬 세션 데이터베이스를 읽을 수 없음"),
        "已连接 · 只读本机会话": ("已連接 · 唯讀本機工作階段", "Connected · Read-only local sessions", "接続済み · ローカルセッションの読み取り専用", "연결됨 · 로컬 세션 읽기 전용"),
        "会话库不可读，尝试 Hook": ("無法讀取工作階段資料庫，正在嘗試 Hook", "Can’t read sessions, trying hooks", "セッションを読み取れないため Hook を試行中", "세션을 읽을 수 없어 Hook 시도 중"),
        "最近事件 · ": ("最近事件 · ", "Last event · ", "最新イベント · ", "최근 이벤트 · "),
        "桌面记录 %d 条 · Code ": ("桌面記錄 %d 筆 · Code ", "Desktop records: %d · Code ", "デスクトップ履歴 %d 件 · Code ", "데스크톱 기록 %d개 · Code "),
        "Codex 会话": ("Codex 工作階段", "Codex session", "Codex セッション", "Codex 세션"),
        "本机会话": ("本機工作階段", "Local session", "ローカルセッション", "로컬 세션"),
    ]
}

func L(_ key: String) -> String {
    AppLanguage.current.text(key)
}

struct LanguagePicker: View {
    @AppStorage(AppLanguage.key) private var language = AppLanguage.system

    var body: some View {
        Picker(L("语言"), selection: Binding(get: { language }, set: { choice in
            language = choice
            NotificationCenter.default.post(name: .pinoLanguageChanged, object: nil)
        })) {
            ForEach(AppLanguage.allCases, id: \.self) { option in
                Text(option.name).tag(option)
            }
        }
    }
}

extension Notification.Name {
    static let pinoLanguageChanged = Notification.Name("dev.micate.Pino.languageChanged")
}
