import SwiftUI

extension Phase {
    var color:Color {
        switch self {
        case .waiting: return .orange
        case .running: return .blue
        case .done: return .green
        }
    }
}

struct Badge: View {
    let agent:Agent
    var phase:Phase? = nil
    var size:CGFloat = 20
    var motion = true
    var count = 1
    var dense = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    private var moving: Bool { motion && !reduceMotion }
    var body:some View {
        Group {
            if let logo = Agent.logos[agent] {
                Image(nsImage:logo).resizable().scaledToFit()
            } else {
                Image(systemName:agent.symbol).resizable().scaledToFit()
            }
        }.frame(width:size,height:size)
            .clipShape(Circle())
            .accessibilityLabel(agent.displayName)
            .overlay {
                if phase == .running && !dense {
                    Circle().trim(from:0,to:0.7).stroke(.blue,lineWidth:size == 16 ? 1.25 : 1.5)
                        .padding(size == 16 ? -1.25 : -2)
                        .keyframeAnimator(initialValue:0.0,repeating:moving) { ring, angle in
                            ring.rotationEffect(.degrees(angle))
                        } keyframes: { _ in
                            LinearKeyframe(360.0,duration:1.6)
                            MoveKeyframe(0.0)
                        }
                        .transition(.opacity)
                }
            }
            .overlay(alignment:.bottomTrailing){
                if dense, let phase, phase != .waiting {
                    Circle().fill(phase.color)
                        .frame(width:5,height:5)
                        .phaseAnimator(moving && phase == .running ? [1.0,0.55] : [1.0]) { dot, opacity in
                            dot.opacity(opacity)
                        } animation: { _ in .easeInOut(duration:1.25) }
                        .padding(1).background(.black,in:Circle()).offset(x:1,y:2)
                        .transition(.opacity)
                } else if let phase, count > 1 && !dense {
                    Text(String(count))
                        .contentTransition(.numericText(value:Double(count)))
                        .font(.system(size:8,weight:.bold).monospacedDigit())
                        .foregroundStyle(.black)
                        .padding(.horizontal,2)
                        .frame(minWidth:10).frame(height:10)
                        .background(phase.color,in:Capsule())
                        .padding(1)
                        .background(.black,in:Capsule())
                        .fixedSize()
                        .alignmentGuide(.trailing) { _ in 7.5 }
                        .offset(y:3)
                        .transition(.scale(scale:0.75).combined(with:.opacity))
                } else if let phase, phase != .running {
                    Image(systemName:phase == .done ? "checkmark.circle.fill":"exclamationmark.circle.fill")
                        .font(.system(size:size*0.47,weight:.bold)).foregroundStyle(.black,phase.color)
                        .padding(1).background(.black,in:Circle()).offset(x:3,y:2)
                        .transition(.scale(scale:0.75).combined(with:.opacity))
                }
            }
    }
}

struct TaskRow:View {
    @ObservedObject var store:Store
    let row:Activity
    @State private var hover = false
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    var body:some View {
        Button {store.open(row)} label:{
            HStack(spacing:11) {
                Badge(agent:row.agent,phase:row.phase,size:23,motion:store.motion)
                VStack(alignment:.leading,spacing:1){
                    Text(store.title(row)).font(.system(size:13)).lineLimit(1)
                    Text(store.privacy ? L("内容已隐藏") : row.sourceLabel + (row.project.isEmpty ? "" : " · "+row.project))
                        .font(.caption).foregroundStyle(.secondary).lineLimit(1)
                }
                Spacer(minLength:4)
                if hover {
                    Image(systemName:"arrow.up.right")
                        .transition(.opacity.combined(with:.scale(scale:0.85)))
                }
                else if row.phase == .waiting {Text(L("需要确认")).font(.caption).foregroundStyle(.orange)}
                else {Text(row.date,style:.relative).font(.caption).foregroundStyle(row.phase.color).lineLimit(1)}
            }.padding(.horizontal,10).frame(height:43).contentShape(Rectangle())
                .environment(\.locale, AppLanguage.current.locale)
                .background(.white.opacity(hover ? 0.11:0),in:RoundedRectangle(cornerRadius:9))
        }.buttonStyle(.plain)
            .contextMenu {
                Button(L("复制会话 ID")){store.copySession(row)}
                if row.isClaudeCode {Button(L("复制恢复命令")){store.copySession(row,resume:true)}}
                if row.phase == .done {Button(L("标为已读")){store.mark([row])}}
            }
            .animation(store.motion && !reduceMotion ? .easeOut(duration:0.14) : nil,value:hover)
            .onHover {hover = $0}
    }
}

struct AgentSummary: Identifiable, Equatable {
    let row: Activity
    var count: Int
    struct ID: Hashable {
        let agent: Agent
        let done: Bool
    }
    var id: ID { ID(agent:row.agent,done:row.phase == .done) }
    var countPadding: CGFloat { count > 1 ? 4 + CGFloat(String(count).count-1)*6 : 0 }
    var width: CGFloat { 22 + countPadding }

    static func grouped(_ rows: [Activity]) -> [AgentSummary] {
        var result = [AgentSummary]()
        // Phase order determines which task represents a mixed group.
        for phase in Phase.allCases {
            for row in rows where row.phase == phase {
                let item = AgentSummary(row:row,count:1)
                if let index = result.firstIndex(where: { $0.id == item.id }) {
                    result[index].count += 1
                } else {
                    result.append(item)
                }
            }
        }
        return result
    }
}

struct BadgeStrip {
    static let limit: CGFloat = 108
    let items: [AgentSummary]
    let width: CGFloat
    let pitch: CGFloat?
    let hidden: Int
    let dense: Bool
    let overflowWidth: CGFloat

    init(_ all: [AgentSummary]) {
        let visible = all.count > 6 ? 5 : all.count
        hidden = all.count - visible
        overflowWidth = hidden > 0 ? 22 : 0
        let items = Array(all.prefix(visible))
        self.items = items
        let natural = items.isEmpty ? 0 : items.reduce(CGFloat(8)) { $0 + $1.width }
        width = min(Self.limit,natural)
        dense = natural > width
        pitch = natural > width ? (width - 8 - overflowWidth) / CGFloat(visible) : nil
    }

    func slot(_ item: AgentSummary) -> CGFloat {
        pitch ?? item.width
    }
}

struct Geometry: Equatable {
    static let closedInset: CGFloat = 4
    static let openInset: CGFloat = 8
    let rows: [Activity]
    static let emptyHeight:CGFloat = 34
    let summaries: [AgentSummary]
    var gap:CGFloat
    var bar:CGFloat
    var left:CGFloat
    var right:CGFloat
    var height:CGFloat
    var width:CGFloat {left+gap+right}
    // With no camera cutout, center the entire strip even if only one side has tasks.
    var anchorOffset:CGFloat {gap == 0 ? width/2 : left+gap/2}
    static func make(gap:CGFloat,bar:CGFloat,rows:[Activity],open:Bool,maxHeight:CGFloat) -> Geometry {
        let summaries = AgentSummary.grouped(rows)
        let left = BadgeStrip(summaries.filter { !$0.id.done }).width
        let right = BadgeStrip(summaries.filter { $0.id.done }).width
        // Allow outward motion even when the strip already fills the panel.
        let growth = openInset - closedInset + 4
        let wing = rows.isEmpty ? max(48,(260-gap)/2) : max((354-gap)/2,max(left,right)+growth)
        let groups = Set(rows.map(\.phase)).count
        let content = rows.isEmpty ? emptyHeight : CGFloat(groups*28+rows.count*43+12)
        let idle = gap == 0 && rows.isEmpty
        return Geometry(rows:rows,summaries:summaries,gap:gap,bar:bar,
                        left:open ? wing : (idle ? 36 : left),
                        right:open ? wing : (idle ? 36 : right),
                        height:bar+(open ? min(maxHeight,content):0))
    }
}

private struct ListReveal: AnimatableModifier {
    var animatableData: Double
    func body(content: Content) -> some View {
        let progress = min(1,max(0,(animatableData-0.78)/0.22))
        content.opacity(progress).offset(y:-3*(1-progress))
    }
}

// Fade outgoing items before their neighbours reach the vacated space.
private struct TaskReveal: AnimatableModifier {
    var animatableData: Double
    let start: Double
    let icon: Bool
    func body(content:Content) -> some View {
        let progress = min(1,max(0,(animatableData-start)/(1-start)))
        content.opacity(progress)
            .scaleEffect(icon ? 0.78+0.22*progress : 1)
            .offset(y:icon ? 0 : 3*(1-progress))
    }
    static func transition(icon:Bool) -> AnyTransition {
        func fade(_ start:Double) -> AnyTransition {
            .modifier(active:Self(animatableData:0,start:start,icon:icon),
                      identity:Self(animatableData:1,start:start,icon:icon))
        }
        return .asymmetric(insertion:fade(icon ? 0.68 : 0.5),removal:fade(0.65))
    }
}

struct Island:View {
    @Namespace private var badgePositions
    @ObservedObject var store:Store
    let layout:Geometry
    let expanded:Bool
    var anchorX:CGFloat
    let animate:Bool
    var duration:Double { expanded ? 0.23 : 0.21 }
    private var iconTransition:AnyTransition {
        TaskReveal.transition(icon:true)
    }
    let onSettings: () -> Void
    func wing(_ left:Bool) -> some View {
        let strip = BadgeStrip(layout.summaries.filter { $0.id.done != left })
        let items = strip.items
        let width = left ? layout.left:layout.right
        return HStack(spacing:0) {
            if left && layout.summaries.isEmpty && expanded {
                Button(action:onSettings) {
                    Image(nsImage:NSApp.applicationIconImage)
                        .resizable().scaledToFit()
                        .frame(width:20,height:20)
                        .frame(width:28,height:layout.bar)
                        .contentShape(Rectangle())
                }
                .buttonStyle(.plain)
                .accessibilityLabel(L("打开 Pino 设置"))
                .help(L("设置") + " (⌘,)")
                .transition(iconTransition)
            } else if left && items.isEmpty && expanded {
                Text("Pino").font(.system(size:15,weight:.semibold)).fixedSize().kerning(-0.45).padding(.leading,10)
                    .transition(iconTransition)
            }
            ForEach(items) { item in
                let slot = strip.slot(item)
                Button {
                    if item.count == 1 { store.open(item.row) }
                    else { store.expanded = true; store.changed() }
                } label: {
                    Badge(agent:item.row.agent,phase:item.row.phase,
                          size:strip.dense ? 15 : 16,
                          motion:store.motion,count:item.count,dense:strip.dense)
                        .background(Circle().fill(.black).padding(-1.5))
                        .padding(.trailing,strip.dense ? 0 : item.countPadding)
                        .frame(width:slot,height:layout.bar).contentShape(Rectangle())
                }.buttonStyle(.plain)
                    .matchedGeometryEffect(id:item.row.id,in:badgePositions,properties:.position)
                    .zIndex(-Double(items.firstIndex(of:item) ?? 0))
                    .help(item.row.agent.displayName + " · " + String(format:L("任务数：%d"),item.count))
                    .transition(.scale(scale:0.8).combined(with:.opacity))
                    .accessibilityLabel(item.count == 1 ? store.title(item.row) : item.row.agent.displayName + " · " + L(item.id.done ? "已完成 · 未读" : "运行中") + " · " + String(format:L("任务数：%d"),item.count))
            }
            if strip.hidden > 0 {
                let more = Text("+\(strip.hidden)").font(.system(size:10,weight:.semibold))
                        .foregroundStyle(items.last?.row.phase == .waiting ? Color.orange : .white)
                        .frame(width:strip.overflowWidth,height:layout.bar).contentShape(Rectangle())
                if expanded {
                    more.accessibilityLabel(String(format:L("另有 %d 个来源"),strip.hidden))
                } else {
                    Button { store.expanded = true; store.changed() } label: { more }
                    .buttonStyle(.plain)
                    .accessibilityLabel(String(format:L("展开其余 %d 个来源"),strip.hidden))
                    .transition(iconTransition)
                }
            }
        }.padding(left ? .leading : .trailing,expanded ? Geometry.openInset : (items.isEmpty ? 0 : Geometry.closedInset))
            .frame(width:width,height:layout.bar,alignment:left ? .leading : .trailing)
    }
    var body:some View {
        VStack(spacing:0){
            HStack(spacing:0) {
                wing(true)
                Color.clear.frame(width:layout.gap,height:layout.bar)
                wing(false)
            }.background {
                Color.clear.contentShape(Rectangle())
                    .onTapGesture {store.expanded.toggle();store.changed()}
            }
            if expanded {
                ScrollView {
                    VStack(spacing:0){
                        if layout.rows.isEmpty {
                            Text(L("暂无进行中或未读的任务"))
                                .font(.system(size:12))
                                .foregroundStyle(.white.opacity(0.4))
                                .frame(maxWidth:.infinity, minHeight:Geometry.emptyHeight, alignment:.center)
                                .transition(TaskReveal.transition(icon:false))
                        }
                        ForEach(Phase.allCases,id:\.self) {phase in
                            let items = layout.rows.filter{$0.phase == phase}
                            if !items.isEmpty {
                                HStack {
                                    Circle().fill(phase.color).frame(width:6,height:6)
                                    Text(L(phase.rawValue))
                                    Spacer()
                                    if phase == .done {Button(L("全部已读")){store.mark(items)}.buttonStyle(.plain)}
                                }.font(.caption).foregroundStyle(.secondary).padding(.horizontal,10).frame(height:28)
                                .transition(TaskReveal.transition(icon:false))
                                ForEach(items) {row in
                                    TaskRow(store:store,row:row)
                                        .transition(TaskReveal.transition(icon:false))
                                }
                            }
                        }
                    }.padding(.horizontal,9)
                }
                .transition(.modifier(active:ListReveal(animatableData:0),identity:ListReveal(animatableData:1)))
            }
        }.frame(width:layout.width,height:layout.height,alignment:.top)
         .background(Color.black).clipShape(UnevenRoundedRectangle(bottomLeadingRadius:expanded ? 20:12,bottomTrailingRadius:expanded ? 20:12))
         // Animate relative to the notch. Window origin changes must be instantaneous.
         .offset(x:-layout.anchorOffset)
         .animation(animate ? .timingCurve(0.3,0.35,0.3,1,duration:duration) : nil,value:layout)
         .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading)
         .offset(x:anchorX)
         .environment(\.colorScheme,.dark)
    }
}

struct SourcesView:View {
    @Binding var selection:Set<Agent>
    let status:[Agent:String]
    @State private var actions:[Agent:String] = [:]
    @State private var message = ""
    @State private var failed = false
    private func update(_ agent:Agent, install:Bool) {
        let installer = Installer(agent)
        do {
            try installer.apply(install:install)
            if install {selection.insert(agent)} else if agent != .claude {selection.remove(agent)}
        } catch {
            message = error.localizedDescription
            failed = true
        }
        actions[agent] = installer.state()
    }
    var body:some View {
        ForEach(Agent.allCases,id:\.self){agent in
            HStack {
                    Badge(agent:agent)
                    VStack(alignment:.leading){
                        HStack {
                            Text(agent.displayName)
                            if agent == .qwenWork && QwenSessions.available {Text(L("只读")).font(.caption).foregroundStyle(.secondary)}
                            else if actions[agent] == "已发现" {Text(L("已发现")).font(.caption).foregroundStyle(.secondary)}
                        }
                        Text(selection.contains(agent) ? status[agent] ?? agent.hint : agent == .qwenWork && QwenSessions.available ? L("打开开关即可接入，无需 Hook") : agent.hint)
                            .font(.caption).foregroundStyle(.secondary)
                        if let path = agent.configPath, agent != .qwenWork || !QwenSessions.available {
                            Text(agent == .claude ? L("Cowork、Chat 本地只读 · Code ") + path : path).font(.caption2).foregroundStyle(.secondary).textSelection(.enabled)
                        }
                    }
                    Spacer()
                    if agent == .qwenWork && QwenSessions.available && !Installer(agent).managed {
                        Button(selection.contains(agent) ? L("断开"):L("接入")) {
                            if selection.contains(agent) {selection.remove(agent)} else {selection.insert(agent)}
                        }.buttonStyle(.borderless)
                    } else if agent.configPath != nil {
                        let action = actions[agent] ?? "接入"
                        Button(L(action == "已发现" ? "接入" : action) + (agent == .claude ? " Code" : "")) {
                            update(agent,install:action != "卸载")
                        }.buttonStyle(.borderless)
                        Menu {
                            Button(L("复制配置")) {
                                NSPasteboard.general.clearContents()
                                NSPasteboard.general.setString(Hook.config(agent),forType:.string)
                            }
                            if action == "修复" {Button(L("卸载")){update(agent,install:false)}}
                            Button(L("重新检查")){actions[agent] = Installer(agent).state()}
                        } label: {Image(systemName:"ellipsis.circle")}
                        .menuStyle(.borderlessButton).fixedSize()
                    } else if agent == .custom {
                        Button(L("复制示例")){
                            NSPasteboard.general.clearContents()
                            NSPasteboard.general.setString(Hook.config(agent),forType:.string)
                        }.buttonStyle(.borderless).help(agent.configPath ?? agent.hint)
                    }
                Toggle(agent.displayName,isOn:Binding(get:{selection.contains(agent)},set:{ on in
                    if on {selection.insert(agent)} else {selection.remove(agent)}
                })).labelsHidden()
            }
        }.onAppear {
            for agent in Agent.allCases where agent.configPath != nil {actions[agent] = Installer(agent).state()}
        }.alert(L("无法更新接入配置"),isPresented:$failed) {Button(L("好")) {}} message: {Text(message)}
    }
}

struct Preferences:View {
    @ObservedObject var store:Store
    enum Page:String,CaseIterable {
        case general = "通用"
        case agents = "Agent"
        case updates = "更新"

        var symbol: String {
            switch self {
            case .general: "gearshape"
            case .agents: "cpu"
            case .updates: "arrow.triangle.2.circlepath"
            }
        }
    }
    let page:Page
    let updates:AppUpdates?
    var body:some View {
        Form {
            switch page {
            case .general:
                Section {
                    LanguagePicker()
                    Toggle(L("悬停展开"),isOn:$store.hover)
                    Toggle(L("动态效果"),isOn:$store.motion)
                    Toggle(L("隐藏任务标题和项目名"),isOn:$store.privacy)
                } footer: {
                    Text(L("右键点击刘海，或在展开时按 ⌘, 打开设置。"))
                }
            case .updates:
                if let updates {
                    Section {
                        if let version = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String {
                            LabeledContent(L("当前版本"), value: version)
                        }
                        UpdateOptions(updates: updates).id(AppLanguage.current)
                    } header: {
                        Text(L("软件更新"))
                    } footer: {
                        Text(L("开启自动更新后，Pino 会在后台下载新版本，并在退出时安装。"))
                    }
                }
            case .agents:
                Section {
                    SourcesView(selection:$store.enabled,status:store.status).id(AppLanguage.current)
                } footer: {
                    Text(L("接入会备份配置并追加 Pino 命令。卸载只移除 Pino 管理的内容。开关仅控制显示。修改后请在客户端新建会话，必要时重新启动客户端。")).textSelection(.enabled)
                }
            }
        }.formStyle(.grouped).toggleStyle(.switch)
    }
}

struct Welcome:View {
    @AppStorage(AppLanguage.key) private var language = AppLanguage.system
    @State var selection:Set<Agent>
    @State private var step = 0
    @State private var done = false
    var finish:(Set<Agent>)->Void
    var body:some View {
        VStack(spacing:16) {
            Spacer()
            if step == 0 {
                Image(nsImage:NSApp.applicationIconImage)
                    .resizable().frame(width:96,height:96).accessibilityHidden(true)
                LanguagePicker().fixedSize()
                Text(L("欢迎使用 Pino")).font(.largeTitle.bold())
                Text(L("悬停在屏幕顶部查看任务，点击返回 Codex 会话。\nPino 只在本机读取任务状态。"))
                    .multilineTextAlignment(.center).lineSpacing(4).foregroundStyle(.secondary)
            } else if step == 1 {
                Text(L("选择要显示的 Agent")).font(.title2.bold())
                Form {SourcesView(selection:$selection,status:[:])}.formStyle(.grouped).toggleStyle(.switch)
            } else {
                let agent = Agent.allCases.first(where:selection.contains) ?? .codex
                HStack {
                    if !done {Badge(agent:agent,phase:.running)}
                    Spacer()
                    if done {Badge(agent:agent,phase:.done)}
                }.padding(12).frame(width:230).background(.black,in:Capsule())
                Text(done ? L("已完成的任务移到右侧"):L("运行中和待确认的任务在左侧")).font(.title3.bold())
                Text(L("示例任务 · 实际列表仅显示本机活动")).foregroundStyle(.secondary)
            }
            Spacer()
            HStack {
                if step > 0 {Button(L("上一步")){step -= 1;done = false}}
                Spacer()
                Button(step < 2 ? L("继续"):done ? L("开始使用 Pino"):L("模拟完成任务")){
                    if step < 2 {step += 1} else if !done {withAnimation{done = true}} else {finish(selection)}
                }.keyboardShortcut(.defaultAction).disabled(step == 1 && selection.isEmpty)
            }
            .controlSize(.large)
        }.padding(24).frame(width:540,height:460).id(language)
    }
}
