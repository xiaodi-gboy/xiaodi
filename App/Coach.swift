import SwiftUI
import Charts

@main
struct RunCoachApp: App {
    @StateObject private var match = Match()
    var body: some Scene {
        WindowGroup {
            TabView {
                Board(m:match).tabItem { Label("记牌",systemImage:"suit.spade.fill") }
                Review(m:match).tabItem { Label("复盘",systemImage:"chart.xyaxis.line") }
                SettingsView(m:match).tabItem { Label("设置",systemImage:"slider.horizontal.3") }
            }.tint(.blue)
        }
    }
}
struct PipControl: View {
    @ObservedObject var pip: Pip
    var body: some View {
        Button { pip.toggle() } label: { Image(systemName:"pip.enter") }
            .accessibilityLabel("切换画中画")
        if !pip.warning.isEmpty { Text(pip.warning).font(.caption).foregroundColor(.orange) }
    }
}
struct Board: View {
    @ObservedObject var m: Match
    @State private var move = ""
    @State private var points = "0"
    @State private var reset = false
    @State private var editing = false
    var body: some View {
        NavigationStack {
            List {
                Section {
                    HStack {
                        Label("跑得快",systemImage:"suit.spade.fill").font(.headline)
                        Spacer()
                        Text("3 人 · 16 张 · 18 局").foregroundColor(.secondary)
                    }
                    Toggle(isOn:$m.ai) { Label("AI 智能提示",systemImage:"sparkles") }
                    if m.ai {
                        Picker("显示",selection:$m.compact) {
                            Text("完整 · 3 组").tag(false)
                            Text("精简 · 1 组").tag(true)
                        }.pickerStyle(.segmented)
                    }
                    Button { editing = true } label: {
                        HStack {
                            Text("跑得快规则细节")
                            Spacer()
                            Image(systemName:"chevron.right").font(.caption)
                        }.foregroundColor(.primary)
                    }
                }
                Section {
                    Picker("小窗布局",selection:$m.wideStrip) {
                        Text("横条").tag(true)
                        Text("大字").tag(false)
                    }.pickerStyle(.segmented)
                    Preview(pip:m.pip).aspectRatio(m.wideStrip ? Pip.stripAspect : 780.0/340,contentMode:.fit)
                        .listRowInsets(EdgeInsets()).listRowBackground(Color.black)
                    HStack {
                        Button {
                            m.live.toggle()
                        } label: {
                            Label(m.live ? "暂停记牌" : "开始记牌",systemImage:m.live ? "pause.fill" : "play.fill")
                        }.buttonStyle(.borderedProminent)
                        Spacer()
                        BroadcastButton().frame(width:44,height:44).background(.mint,in:Circle())
                        PipControl(pip:m.pip)
                    }.buttonStyle(.borderless)
                    if !m.error.isEmpty { Text(m.error).foregroundColor(.orange) }
                    if m.live { Text(m.seen.isEmpty ? m.message : m.seen).font(.footnote.monospaced()) }
                }
                Section("第 \(m.round) 局") {
                    Picker("先手",selection:$m.first) {
                        ForEach(0..<3,id:\.self){ i in Text(seats[i]).tag(i) }
                    }.pickerStyle(.segmented).disabled(!m.log.isEmpty)
                    .onChange(of:m.first){ _ in if !m.hand.isEmpty { m.analyze() } }
                    HStack {
                        TextField("初始手牌 · 16 张",text:$m.hand).textInputAutocapitalization(.characters)
                            .autocorrectionDisabled().font(.body.monospaced()).disabled(!m.log.isEmpty)
                        Button { m.analyze() } label: { Image(systemName:"play.fill") }
                            .disabled(m.pending).accessibilityLabel("分析")
                    }.buttonStyle(.borderless)
                    if m.hand.isEmpty {
                        Button("载入示例牌局") { m.live=false; m.first=0; m.hand="334455667789TJQA"; m.analyze() }
                    }
                    if !m.log.isEmpty { Text(m.log.map(\.display).joined(separator:"  /  ")).font(.footnote) }
                    if let a = m.answer, a.winner >= 0 {
                        TextField("实际得分",text:$points).keyboardType(.numbersAndPunctuation)
                        Button("记录本局") { if let n = Int(points) { m.finish(n); points="0" } }
                            .disabled(!(Int(points).map { (-1000000...1000000).contains($0) } ?? false))
                    } else {
                        HStack {
                            TextField("出牌",text:$move).autocorrectionDisabled().textInputAutocapitalization(.characters)
                            Button { m.append(move); move="" } label: { Image(systemName:"plus.circle.fill") }
                            Button("过") { m.append("-") }
                            Button { m.undo() } label: { Image(systemName:"arrow.uturn.backward") }.disabled(m.log.isEmpty)
                        }.buttonStyle(.borderless).disabled(m.pending || m.hand.isEmpty)
                    }
                }
                if m.ai, let a = m.valid, a.winner < 0 { ReportView(a:a,limit:m.compact ? 1 : 3) }
            }
            .navigationTitle("跑得快军师").navigationBarTitleDisplayMode(.inline)
            .sheet(isPresented:$editing) { RuleEditor(m:m,draft:m.rules) }
            .toolbar {
                ToolbarItem(placement:.navigationBarTrailing) {
                    Button { reset=true } label: { Image(systemName:"arrow.counterclockwise") }
                }
            }
            .confirmationDialog("清空当前牌局？",isPresented:$reset){
                Button("清空本局",role:.destructive){ m.clear() }
            }
        }
    }
}
struct ReportView: View {
    let a: Advice
    let limit: Int
    var body: some View {
        Section("基础积分试算 · \(a.samples) 次抽样") {
            Text(a.neural ? "策略网络与模拟" : "规则推演").font(.caption).foregroundColor(.secondary)
            ForEach(0..<min(limit,a.options.count),id:\.self){ i in
                let o = a.options[i]
                VStack(alignment:.leading,spacing:6) {
                    Text(o.move.display).font(.headline).foregroundColor(i==0 ? .blue:.primary)
                    if a.samples >= 8 {
                        Text(String(format:"预计 %+.1f 分    先走 %.0f%%    余 %d 手",o.net,
                                    100*Double(o.wins)/Double(a.samples),o.remaining))
                            .font(.footnote.monospacedDigit())
                    } else { Text("样本不足").foregroundColor(.orange) }
                }
            }
        }
        if a.samples >= 8 {
            Section("持牌概率估算") {
                Grid(horizontalSpacing:24,verticalSpacing:8) {
                    GridRow { Text("牌型"); Text("下家"); Text("上家") }.foregroundColor(.secondary)
                    ForEach([0,1]+Array((2...14).reversed()),id:\.self) { i in
                        GridRow {
                            Text(i==0 ? "炸弹" : i==1 ? "三 A" : ranks[i-2])
                            ForEach(0..<2,id:\.self) { j in Text("\(a.risks[j][i]*100/a.samples)%") }
                        }
                    }
                }.monospacedDigit().frame(maxWidth:.infinity)
            }
        }
    }
}

struct RuleEditor: View {
    @ObservedObject var m: Match
    @State var draft: Config
    @Environment(\.dismiss) private var dismiss

    private func chip(_ label: String,_ bit: Int32,negative: Bool = false) -> some View {
        let selected = ((draft.flags & bit) != 0) != negative
        return Button {
            var bits = (draft.options ?? 0) ^ bit
            if bit == 64 && !selected { bits &= ~32 }
            if bit == 32 && selected { bits &= ~64 }
            if bit == 8192 && !selected { bits &= ~1024 }
            if bit == 1024 && selected { bits &= ~8192 }
            draft.options = bits
        } label: {
            HStack(spacing:4) {
                if selected { Image(systemName:"checkmark").font(.caption.bold()) }
                Text(label).font(.subheadline).minimumScaleFactor(0.8).lineLimit(1)
            }.frame(maxWidth:.infinity,minHeight:42)
                .background(selected ? Color.primary : Color(uiColor:.secondarySystemFill),in:RoundedRectangle(cornerRadius:8))
                .foregroundColor(selected ? Color(uiColor:.systemBackground) : Color.primary)
        }.buttonStyle(.plain).accessibilityValue(selected ? "已选" : "未选")
    }
    private let columns = [GridItem(.adaptive(minimum:126),spacing:8)]
    var body: some View {
        NavigationStack {
            Form {
                Section("预设") {
                    HStack {
                        Button("微乐经典") { draft = Config() }
                        Spacer()
                        Button("三家加倍") { draft = Config(); draft.multiple = 4 }
                    }.buttonStyle(.bordered)
                }
                Section("三张与飞机") {
                    LazyVGrid(columns:columns) {
                        chip("三不带",8)
                        chip("三带一",16)
                        chip("三带二",32,negative:true)
                        chip("仅带一对",64)
                        chip("飞机不带翅膀",128)
                        chip("飞机带翅膀",256,negative:true)
                    }
                }
                Section("四张") {
                    LazyVGrid(columns:columns) {
                        chip("四带二",512)
                        chip("四带三",1024,negative:true)
                        chip("四带三算炸",8192)
                    }
                }
                Section("特殊规则") {
                    LazyVGrid(columns:columns) {
                        chip("允许不出",4096)
                        chip("三 A 算炸",2048,negative:true)
                    }
                    Toggle("首局开门见三",isOn:Binding(get:{ draft.openingThree ?? false },set:{ draft.openingThree = $0 }))
                    Toggle("三 A 最大",isOn:$draft.aceHigh).disabled((draft.flags & 2048) != 0)
                    Toggle("允许拆炸",isOn:$draft.split)
                    Toggle("末手允许少带",isOn:$draft.short)
                    LabeledContent("先手",value:"上轮先跑")
                    LabeledContent("报单",value:"必大")
                }
                Section("计分") {
                    Stepper("炸弹每家 \(draft.bomb) 分",value:$draft.bomb,in:0...100)
                    Stepper("余牌倍数 ×\(draft.multiple)",value:$draft.multiple,in:1...16)
                    LabeledContent("反关",value:"暂未计入")
                }
            }
            .navigationTitle("跑得快规则").navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement:.cancellationAction) { Button("取消"){ dismiss() } }
                ToolbarItem(placement:.confirmationAction) {
                    Button("保存") {
                        m.rules = draft
                        UserDefaults.standard.set(try? JSONEncoder().encode(draft),forKey:"rules")
                        if !m.hand.isEmpty { m.analyze() }
                        dismiss()
                    }
                }
            }
        }
    }
}
struct SettingsView: View {
    @ObservedObject var m: Match
    @State private var zone = 0
    @State private var editing = false
    @State private var useTemplate = Feed.load(Bool.self,"templateEnabled") ?? false
    @State private var saveFailed = false
    var body: some View {
        NavigationStack {
            Form {
                Section("三人 16 张 · 18 局") {
                    Button("跑得快规则细节"){ editing=true }
                }
                Section("识牌模式") {
                    Toggle("微乐模板",isOn:Binding(get:{ useTemplate },set:{ enabled in
                        do {
                            try Feed.save(enabled,"templateEnabled")
                            useTemplate = enabled
                            saveFailed = false
                        } catch { saveFailed = true }
                    }))
                    if saveFailed { Text("无法写入共享容器").foregroundColor(.orange) }
                }
                if !useTemplate {
                Section("识别区域") {
                    Picker("区域",selection:$zone) {
                        ForEach(0..<6,id:\.self) { i in
                            Text(["手牌","自己出牌","下家出牌","上家出牌","下家余牌","上家余牌"][i]).tag(i)
                        }
                    }
                    GeometryReader { geo in
                        let c = m.areas[zone]
                        Rectangle().fill(.mint.opacity(0.4))
                            .frame(width:c.rect.width*geo.size.width,height:c.rect.height*geo.size.height)
                            .offset(x:c.x*geo.size.width,y:c.y*geo.size.height)
                    }.aspectRatio(2.16,contentMode:.fit).background(.black)
                    HStack { Text("左"); Slider(value:$m.areas[zone].x,in:0...0.99) }
                    HStack { Text("上"); Slider(value:$m.areas[zone].y,in:0...0.99) }
                    HStack { Text("宽"); Slider(value:$m.areas[zone].w,in:0.01...1) }
                    HStack { Text("高"); Slider(value:$m.areas[zone].h,in:0.01...1) }
                    Button("保存区域"){ m.calibrate() }
                    Button("恢复初始区域"){ m.areas=Feed.defaults; m.calibrate() }
                }
                }
            }.navigationTitle("亲友房")
                .sheet(isPresented:$editing) { RuleEditor(m:m,draft:m.rules) }
        }
    }
}
struct Review: View {
    @ObservedObject var m: Match
    var body: some View {
        let start = max(0,(m.history.count-1)/18*18)
        let rows = Array(m.history.dropFirst(start))
        NavigationStack {
            List {
                Section("本轮净分  \(rows.map(\.points).reduce(0,+))") {
                    Chart(rows.indices,id:\.self) { i in
                        let sum = rows.prefix(i+1).reduce(0){ $0 + $1.points }
                        LineMark(x:.value("局",i+1),y:.value("积分",sum)).symbol(.circle).foregroundStyle(.mint)
                    }.frame(height:160)
                }
                ForEach(m.history.indices.reversed(),id:\.self) { i in
                    let r = m.history[i]
                    DisclosureGroup("第 \(i/18+1) 轮  ·  第 \(i%18+1) 局    \(r.points) 分") {
                        Text(r.start.display)
                        Text(r.log.map(\.display).joined(separator:" / ")).font(.caption)
                        ForEach(r.notes,id:\.self){ note in Text(note).foregroundColor(.orange).font(.caption) }
                    }
                }
            }.navigationTitle("复盘")
        }
    }
}
