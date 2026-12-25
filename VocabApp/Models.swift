import Foundation
import AVFoundation

struct Word: Codable, Identifiable, Hashable {
    var w: String
    var p: String
    var t: String
    var e: String = ""   // 例句
    var r: String = ""   // 词根词缀拆解
    var id: String { w.lowercased() }

    enum CodingKeys: String, CodingKey { case w, p, t, e, r }
    init(w: String, p: String, t: String, e: String = "", r: String = "") {
        self.w = w; self.p = p; self.t = t; self.e = e; self.r = r
    }
    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        w = try c.decode(String.self, forKey: .w)
        p = try c.decodeIfPresent(String.self, forKey: .p) ?? ""
        t = try c.decodeIfPresent(String.self, forKey: .t) ?? ""
        e = try c.decodeIfPresent(String.self, forKey: .e) ?? ""
        r = try c.decodeIfPresent(String.self, forKey: .r) ?? ""
    }
}

struct WordLibrary: Codable, Identifiable {
    var id: String
    var name: String
    var words: [Word]
    var isCustom: Bool = false
}

struct Progress: Codable {
    var level: Int = 0          // 0 未学, 1...6 复习阶段, 7 已掌握
    var due: Date = Date()
    var seen: Int = 0
    var wrong: Int = 0
    var fuzzy: Int = 0
    var streak: Int = 0         // 连续答对次数
    var ease: Double = 2.5      // 记忆强度系数：忘得越多越低，复习间隔越短、出现越频繁
    var intervalDays: Double = 0
}

final class Store: ObservableObject {
    @Published var libraries: [WordLibrary] = []
    @Published var currentLibraryID: String = "gaokao" { didSet { saveSettings() } }
    @Published var progress: [String: Progress] = [:]
    @Published var favorites: Set<String> = []
    @Published var dailyGoal: Int = 30 { didSet { saveSettings() } }
    @Published var todayDone: Int = 0
    @Published var autoPronounce: Bool = true {
        didSet { UserDefaults.standard.set(autoPronounce, forKey: "autoPronounce") }
    }
    @Published var autoSpell: Bool = false {
        didSet { UserDefaults.standard.set(autoSpell, forKey: "autoSpell") }
    }

    private let intervals = [0, 1, 2, 4, 7, 15, 30] // 天
    private var loading = true

    var currentLibrary: WordLibrary {
        libraries.first(where: { $0.id == currentLibraryID }) ?? libraries.first ?? WordLibrary(id: "empty", name: "空词库", words: [])
    }

    init() {
        if UserDefaults.standard.object(forKey: "autoPronounce") != nil {
            autoPronounce = UserDefaults.standard.bool(forKey: "autoPronounce")
        }
        autoSpell = UserDefaults.standard.bool(forKey: "autoSpell")
        loadBundled()
        loadCustom()
        loadState()
        loading = false
    }

    // MARK: - 数据加载
    private func loadBundled() {
        guard let url = Bundle.main.url(forResource: "words", withExtension: "json"),
              let data = try? Data(contentsOf: url),
              let libs = try? JSONDecoder().decode([WordLibrary].self, from: data) else { return }
        libraries = libs
    }

    private func documentsURL(_ name: String) -> URL {
        FileManager.default.urls(for: .documentDirectory, in: .userDomainMask)[0].appendingPathComponent(name)
    }

    private func loadCustom() {
        guard let data = try? Data(contentsOf: documentsURL("custom.json")),
              let libs = try? JSONDecoder().decode([WordLibrary].self, from: data) else { return }
        libraries += libs
    }

    private func saveCustom() {
        let custom = libraries.filter { $0.isCustom }
        if let data = try? JSONEncoder().encode(custom) {
            try? data.write(to: documentsURL("custom.json"))
        }
    }

    private struct State: Codable {
        var progress: [String: Progress]
        var favorites: [String]
        var currentLibraryID: String
        var dailyGoal: Int
        var todayKey: String
        var todayDone: Int
    }

    private func loadState() {
        guard let data = try? Data(contentsOf: documentsURL("state.json")),
              let s = try? JSONDecoder().decode(State.self, from: data) else { return }
        progress = s.progress
        favorites = Set(s.favorites)
        currentLibraryID = s.currentLibraryID
        dailyGoal = s.dailyGoal
        todayDone = (s.todayKey == Self.todayKey) ? s.todayDone : 0
    }

    private func saveSettings() { saveState() }

    func saveState() {
        guard !loading else { return }
        let s = State(progress: progress, favorites: Array(favorites),
                      currentLibraryID: currentLibraryID, dailyGoal: dailyGoal,
                      todayKey: Self.todayKey, todayDone: todayDone)
        if let data = try? JSONEncoder().encode(s) {
            try? data.write(to: documentsURL("state.json"))
        }
    }

    static var todayKey: String {
        let f = DateFormatter(); f.dateFormat = "yyyy-MM-dd"
        return f.string(from: Date())
    }

    // MARK: - 学习队列
    func key(_ libraryID: String, _ word: Word) -> String { libraryID + "|" + word.id }

    /// 今日队列：到期复习优先，其次新词补足每日目标
    func todayQueue() -> [Word] {
        let lib = currentLibrary
        let now = Date()
        var due: [Word] = []
        var fresh: [Word] = []
        for word in lib.words {
            if let p = progress[key(lib.id, word)] {
                if p.level < 7 && p.due <= now { due.append(word) }
            } else {
                fresh.append(word)
            }
        }
        // 忘得越多的词排越前：先按到期时间，再按记忆强度系数从低到高
        due.sort {
            let a = progress[key(lib.id, $0)], b = progress[key(lib.id, $1)]
            if a?.due != b?.due { return (a?.due ?? now) < (b?.due ?? now) }
            return (a?.ease ?? 2.5) < (b?.ease ?? 2.5)
        }
        let newCount = max(0, dailyGoal - due.count)
        let newWords = Array(fresh.prefix(newCount))
        // 新词穿插进复习队列，每 3 个复习词放 1 个新词，避免一口气全是生词
        var mixed: [Word] = []
        var di = 0, ni = 0
        while di < due.count || ni < newWords.count {
            for _ in 0..<3 where di < due.count { mixed.append(due[di]); di += 1 }
            if ni < newWords.count { mixed.append(newWords[ni]); ni += 1 }
        }
        return mixed
    }

    func learnedCount(in lib: WordLibrary) -> Int {
        lib.words.filter { progress[key(lib.id, $0)] != nil }.count
    }

    func masteredCount(in lib: WordLibrary) -> Int {
        lib.words.filter { (progress[key(lib.id, $0)]?.level ?? 0) >= 7 }.count
    }

    func dueCount(in lib: WordLibrary) -> Int {
        let now = Date()
        return lib.words.filter {
            guard let p = progress[key(lib.id, $0)] else { return false }
            return p.level < 7 && p.due <= now
        }.count
    }

    enum Grade { case unknown, fuzzy, known }

    func grade(_ word: Word, _ g: Grade) {
        let k = key(currentLibraryID, word)
        var p = progress[k] ?? Progress()
        p.seen += 1
        switch g {
        case .unknown:
            // 遗忘：记忆强度下调，阶段回退，10 分钟后再来；忘的次数越多，后续间隔越短
            p.wrong += 1
            p.streak = 0
            p.ease = max(1.3, p.ease - 0.3)
            p.level = max(1, p.level - 2)
            p.intervalDays = 0
            p.due = Date().addingTimeInterval(10 * 60)
        case .fuzzy:
            // 模糊：强度小幅下调，4 小时后再来巩固
            p.fuzzy += 1
            p.streak = 0
            p.ease = max(1.3, p.ease - 0.15)
            p.level = max(1, p.level)
            p.due = Date().addingTimeInterval(4 * 3600)
        case .known:
            // 认识：按艾宾浩斯阶梯拉长间隔，再乘记忆强度系数；
            // 历史遗忘次数越多，间隔被压缩得越短，出现频率越高
            p.streak += 1
            p.ease = min(2.8, p.ease + 0.05)
            p.level = min(7, p.level + 1)
            if p.level >= 7 {
                p.intervalDays = 365
            } else {
                let base = Double(intervals[min(p.level, intervals.count - 1)])
                let forgetFactor = 1.0 / (1.0 + 0.3 * Double(p.wrong) + 0.15 * Double(p.fuzzy))
                p.intervalDays = max(0.5, base * (p.ease / 2.5) * forgetFactor)
            }
            p.due = Date().addingTimeInterval(p.intervalDays * 86400)
        }
        progress[k] = p
        todayDone += 1
        saveState()
    }

    func toggleFavorite(_ word: Word) {
        let k = key(currentLibraryID, word)
        if favorites.contains(k) { favorites.remove(k) } else { favorites.insert(k) }
        saveState()
    }

    func isFavorite(_ word: Word) -> Bool { favorites.contains(key(currentLibraryID, word)) }

    var favoriteWords: [(library: String, word: Word)] {
        var result: [(String, Word)] = []
        for lib in libraries {
            for word in lib.words where favorites.contains(key(lib.id, word)) {
                result.append((lib.name, word))
            }
        }
        return result
    }

    // MARK: - 自建词库
    /// 每行一个词：word 释义 / word,释义 / word\t释义 / 只有 word
    func addCustomLibrary(name: String, text: String) {
        var words: [Word] = []
        var seen = Set<String>()
        for line in text.split(separator: "\n") {
            let trimmed = line.trimmingCharacters(in: .whitespaces)
            guard !trimmed.isEmpty else { continue }
            var wordPart = trimmed
            var meaning = ""
            for sep in ["\t", ",", "，", " "] {
                if let range = trimmed.range(of: sep) {
                    wordPart = String(trimmed[..<range.lowerBound])
                    meaning = String(trimmed[range.upperBound...]).trimmingCharacters(in: .whitespaces)
                    break
                }
            }
            let w = wordPart.trimmingCharacters(in: .whitespaces)
            guard !w.isEmpty, !seen.contains(w.lowercased()) else { continue }
            seen.insert(w.lowercased())
            words.append(Word(w: w, p: "", t: meaning.isEmpty ? "（暂无释义）" : meaning))
        }
        guard !words.isEmpty else { return }
        let lib = WordLibrary(id: "custom-" + UUID().uuidString, name: name, words: words, isCustom: true)
        libraries.append(lib)
        currentLibraryID = lib.id
        saveCustom()
        saveState()
    }

    func deleteLibrary(_ lib: WordLibrary) {
        guard lib.isCustom else { return }
        libraries.removeAll { $0.id == lib.id }
        if currentLibraryID == lib.id { currentLibraryID = libraries.first?.id ?? "gaokao" }
        saveCustom()
        saveState()
    }

    func resetProgress() {
        progress = [:]
        todayDone = 0
        saveState()
    }
}

final class Speaker {
    static let shared = Speaker()
    private let synth = AVSpeechSynthesizer()

    /// 关键修复：不设置音频会话时，朗读会被手机静音开关吞掉（表现为“不自动发音”）。
    /// 设为 playback 类别后，静音模式下也能出声，和视频/音乐 App 一致。
    private func activateAudioSession() {
        let session = AVAudioSession.sharedInstance()
        try? session.setCategory(.playback, mode: .spokenAudio, options: [.duckOthers])
        try? session.setActive(true)
    }

    func speak(_ text: String) {
        activateAudioSession()
        // stop 后立刻 speak 偶尔会被系统吞掉，延迟一小拍再入队
        if synth.isSpeaking { synth.stopSpeaking(at: .immediate) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [weak self] in
            self?.enqueue(text, rate: 0.45)
        }
    }

    /// 自动发音 + 自动拼读：先读单词，再逐字母拼读，最后再读一遍单词
    func speakWord(_ word: String, spell: Bool) {
        activateAudioSession()
        if synth.isSpeaking { synth.stopSpeaking(at: .immediate) }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.08) { [weak self] in
            guard let self else { return }
            self.enqueue(word, rate: 0.45)
            if spell {
                let letters = word.filter { $0.isLetter }.map { String($0) }.joined(separator: ", ")
                self.enqueue(letters, rate: 0.35)
                self.enqueue(word, rate: 0.45)
            }
        }
    }

    private func enqueue(_ text: String, rate: Float) {
        let u = AVSpeechUtterance(string: text)
        u.voice = AVSpeechSynthesisVoice(language: "en-US")
        u.rate = rate
        synth.speak(u)
    }
}
