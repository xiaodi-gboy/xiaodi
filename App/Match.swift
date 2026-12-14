import SwiftUI
import Combine

let seats = ["自己","下家","上家"]
let ranks = Array("3456789TJQKA2").map { String($0).display }
struct Choice: Codable {
    var move: String
    var wins: Int
    var net: Double
    var remaining: Int
}
struct Advice: Decodable {
    var neural: Bool
    var turn: Int
    var winner: Int
    var hand: String
    var counts: [Int]
    var pool: [Int]
    var samples: Int
    var risks: [[Int]]
    var options: [Choice]
    var title: String {
        if winner >= 0 { return seats[winner] + "先走" }
        return options.first?.move.display ?? "等待" + seats[turn]
    }
    var reason: String {
        guard let best = options.first else { return "等待出牌" }
        if best.move.isEmpty { return "无牌可管" }
        if best.remaining == 0 { return "一手出完" }
        if counts[1] == 1 && best.move.count == 1 { return "下家报单 · 顶大" }
        return "余牌可拆 " + String(best.remaining) + " 手"
    }
}
struct Record: Codable, Identifiable {
    var id = UUID()
    var start: String
    var log: [String]
    var points: Int
    var notes: [String]
    var winner: Int?
}
struct Failure: Decodable { var error: String }
struct Config: Codable {
    var aceHigh = true, split = true, short = true
    var bomb = 10, multiple = 1
    var options: Int32?
    var openingThree: Bool?
    var flags: Int32 {
        var bits: Int32 = options ?? 0
        if aceHigh { bits |= 1 }
        if split { bits |= 2 }
        if short { bits |= 4 }
        return bits
    }
}
final class Match: ObservableObject {
    @Published var hand = "" {
        didSet {
            if oldValue != hand {
                token += 1
                pending = false
                answer = nil
                error = ""
                message = "等待分析"
            }
        }
    }
    @Published var first = 0
    @Published var log = [String]()
    @Published var history: [Record] = []
    @Published var rules = Config()
    @Published var ai = UserDefaults.standard.object(forKey:"ai") as? Bool ?? true {
        didSet {
            UserDefaults.standard.set(ai,forKey:"ai")
            if !hand.isEmpty { analyze() }
        }
    }
    @Published var compact = UserDefaults.standard.bool(forKey:"compact") {
        didSet { UserDefaults.standard.set(compact,forKey:"compact") }
    }
    @Published var wideStrip = UserDefaults.standard.object(forKey:"wideStrip") as? Bool ?? true {
        didSet { UserDefaults.standard.set(wideStrip,forKey:"wideStrip") }
    }
    @Published var areas = Feed.load([Crop].self,"areas") ?? Feed.defaults
    @Published var message = "等待发牌"
    @Published var error = ""
    @Published var answer: Advice?
    @Published var live = false {
        didSet { last = Date(); stale = true }
    }
    @Published var pending = false
    @Published var seen = ""
    let pip = Pip()
    private var notes = [String]()
    private var token = 0
    private var last = Date()
    private var stale = true
    private var timer: AnyCancellable?
    private var prior = ["","",""]
    private var worker = DispatchQueue(label: "analysis",qos: .userInitiated)
    var round: Int { history.count % 18 + 1 }
    var valid: Advice? { error.isEmpty && !pending && (!live || !stale) ? answer : nil }

    init() {
        let defaults = UserDefaults.standard
        if let data = defaults.data(forKey: "history"),
           let records = try? JSONDecoder().decode([Record].self,from: data) { history = records }
        if round != 1, let seat = history.last?.winner, (0...2).contains(seat) { first = seat }
        if let data = defaults.data(forKey: "rules"),
           let config = try? JSONDecoder().decode(Config.self,from: data) { rules = config }
        timer = Timer.publish(every: 0.35,on: .main,in: .common).autoconnect().sink { [weak self] _ in self?.tick() }
    }
    func analyze() {
        token += 1
        let id = token, initial = hand.ranks, moves = log.joined(separator: " ")
        let config = rules
        let starter = Int32(first), opening: Int32 = round == 1 && config.openingThree == true ? 1 : 0
        let flags = config.flags | (ai ? 0 : 16384)
        UserDefaults.standard.set(try? JSONEncoder().encode(config),forKey: "rules")
        let path = Bundle.main.url(forResource: "pao_ts",withExtension: "pt")?.deletingLastPathComponent().path ?? ""
        pending = true
        message = "推演中"
        error = ""
        worker.async {
            let json = String(cString: rc_analyze(path,initial,moves,starter,opening,flags,
                                                  Int32(config.bomb),Int32(config.multiple),160,550))
            let bytes = Data(json.utf8)
            let report = try? JSONDecoder().decode(Advice.self,from: bytes)
            let issue = try? JSONDecoder().decode(Failure.self,from: bytes)
            DispatchQueue.main.async {
                guard id == self.token else { return }
                self.pending = false
                self.answer = report
                self.error = issue?.error ?? (report == nil ? "无法读取分析" : "")
                self.message = (report?.winner ?? -1) >= 0 ? "本局结束" : "已同步"
            }
        }
    }
    func append(_ move: String) {
        guard !pending, !move.ranks.isEmpty else { return }
        let actual = move.ranks
        var note = ""
        if let a = answer, let best = a.options.first {
            let played = a.options.first { $0.move.sorted() == (actual == "-" ? "" : actual).sorted() }
            let delta = played.map { best.net - $0.net } ?? 0
            if best.move.sorted() != (actual == "-" ? "" : actual).sorted() {
                note = "第\(log.count+1)步  实出 \(actual.display) · 推荐 \(best.move.display)"
                if delta > 0 && a.samples >= 8 { note += String(format:" · 估差 %.1f",delta) }
            }
        }
        notes.append(note)
        log.append(actual)
        analyze()
    }
    func undo() {
        if !log.isEmpty { log.removeLast(); _ = notes.popLast() }
        live = false
        analyze()
    }
    func clear() {
        token += 1
        pending = false
        answer = nil
        log = []; notes = []; hand = ""; error = ""
        prior = ["","",""]; seen = ""; last = Date()
        message = "等待发牌"
    }
    func finish(_ points: Int) {
        guard let report = answer, report.winner >= 0 else { return }
        history.append(Record(start: hand.ranks,log: log,points: points,notes: notes.filter { !$0.isEmpty },winner:report.winner))
        UserDefaults.standard.set(try? JSONEncoder().encode(history),forKey:"history")
        first = round == 1 ? 0 : report.winner
        clear()
    }
    func calibrate() {
        do { try Feed.save(areas,"areas"); message = "区域已更新" }
        catch { self.error = "共享容器不可用" }
    }

    private func tick() {
        if live && !pending {
            let frames = Feed.load([Frame].self,"feed") ?? []
            for f in frames where f.time > last {
                last = f.time
                guard Date().timeIntervalSince(last) < 3 else { continue }
                stale = !f.status.isEmpty
                if stale { message = f.status; continue }
                guard f.cards.count == 4, f.counts.count == 2 else { continue }
                message = "已同步"
                seen = f.cards.joined(separator:" / ")
                if error.isEmpty { accept(f) }
                if pending { break }
            }
            if Date().timeIntervalSince(last)>3 {
                stale = true
                message = Feed.root == nil ? "共享容器不可用" : "等待广播信号"
            }
        }
        pip.draw(valid,round:round,status:error.isEmpty ? message : "请核对牌局",ai:ai,compact:compact,
                 wide:wideStrip,first:first,log:log,idle:hand.isEmpty && !pending && error.isEmpty)
    }
    private func accept(_ f: Frame) {
        let current = f.cards[0]
        let table = Array(f.cards.dropFirst())
        if hand.isEmpty {
            guard current.count == 16 else { message = "等待16张手牌"; return }
            hand = current
            analyze()
            return
        }
        guard let a = answer, a.winner < 0 else { return }
        if current.isEmpty && (a.turn != 0 || table[0].sorted() != a.hand.sorted()) {
            stale = true
            message = "等待稳定手牌"
            return
        }
        let i = a.turn
        for j in 0...2 where table[j].isEmpty { prior[j] = "" }
        var m = table[i]
        if i == 0 && current.sorted() != a.hand.sorted() {
            var diff = a.hand
            for c in current {
                guard let pos = diff.firstIndex(of:c) else { error = "手牌不一致"; return }
                diff.remove(at:pos)
            }
            guard !diff.isEmpty else { return }
            if !m.isEmpty && m.sorted() != diff.sorted() { error = "出牌不一致"; return }
            m = diff
        } else {
            if current.sorted() != a.hand.sorted() { error = "可能漏记，请核对"; return }
            if i == 0 && m != "-" { return }
        }
        guard !m.isEmpty else { return }
        if m == prior[i] {
            let countChanged = i == 0 ? current.count < a.hand.count :
                (f.counts[i-1] >= 0 && f.counts[i-1] < a.counts[i])
            guard countChanged else { return }
        }
        if i != 0 && f.counts[i-1] >= 0 &&
            a.counts[i] - (m == "-" ? 0 : m.count) != f.counts[i-1] {
            stale = true; message = "校验余牌中"; return
        }
        prior[i] = m
        append(m)
    }
}
