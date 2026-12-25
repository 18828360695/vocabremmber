import SwiftUI

struct ContentView: View {
    var body: some View {
        TabView {
            StudyView()
                .tabItem { Label("学习", systemImage: "book.fill") }
            LibraryView()
                .tabItem { Label("词库", systemImage: "books.vertical.fill") }
            FavoritesView()
                .tabItem { Label("生词本", systemImage: "star.fill") }
            MeView()
                .tabItem { Label("我的", systemImage: "person.fill") }
        }
    }
}

// MARK: - 学习
struct StudyView: View {
    @EnvironmentObject var store: Store
    @State private var queue: [Word] = []
    @State private var index = 0
    @State private var revealed = false
    @State private var spellingMode = false
    @State private var spellingInput = ""
    @State private var spellingResult: Bool? = nil
    @State private var finished = false
    @State private var dragOffset: CGSize = .zero

    var current: Word? { index < queue.count ? queue[index] : nil }

    var body: some View {
        NavigationStack {
            VStack(spacing: 20) {
                header
                if finished || current == nil {
                    doneView
                } else if let word = current {
                    card(word)
                        .offset(dragOffset)
                        .rotationEffect(.degrees(Double(dragOffset.width) / 18))
                        .gesture(swipeGesture(word))
                    if spellingMode { spellingArea(word) }
                    swipeHints
                }
                Spacer()
            }
            .padding()
            .background(GlassBackground())
            .navigationTitle(store.currentLibrary.name)
            .toolbar {
                Toggle("拼写", isOn: $spellingMode).toggleStyle(.button)
            }
            .onAppear { if queue.isEmpty && !finished { restart() } }
            .onChange(of: store.currentLibraryID) { _ in restart() }
        }
    }

    private var header: some View {
        VStack(spacing: 6) {
            ProgressView(value: Double(min(index, queue.count)), total: Double(max(queue.count, 1)))
            HStack {
                Text("今日已学 \(store.todayDone) / 目标 \(store.dailyGoal)")
                Spacer()
                Text("本组 \(min(index + 1, queue.count)) / \(queue.count)")
            }
            .font(.footnote).foregroundStyle(.secondary)
        }
    }

    private func card(_ word: Word) -> some View {
        VStack(spacing: 14) {
            HStack {
                Spacer()
                Button {
                    store.toggleFavorite(word)
                } label: {
                    Image(systemName: store.isFavorite(word) ? "star.fill" : "star")
                        .foregroundStyle(.orange).font(.title3)
                }
            }
            if spellingMode && !revealed {
                Text(word.t).font(.title3).multilineTextAlignment(.center)
                if !word.p.isEmpty {
                    Text("/\(word.p)/").foregroundStyle(.secondary)
                }
            } else {
                Text(word.w).font(.system(size: 44, weight: .bold)).multilineTextAlignment(.center)
                if !word.p.isEmpty {
                    Text("/\(word.p)/").foregroundStyle(.secondary)
                }
                Button {
                    Speaker.shared.speak(word.w)
                } label: {
                    Label("发音", systemImage: "speaker.wave.2.fill")
                }
                if revealed {
                    Divider().opacity(0.25)
                    Text(word.t).font(.title3).multilineTextAlignment(.center)
                    if !word.r.isEmpty {
                        Label(word.r, systemImage: "puzzlepiece.extension")
                            .font(.subheadline).foregroundStyle(.teal)
                            .multilineTextAlignment(.center)
                    }
                    if !word.e.isEmpty {
                        VStack(spacing: 6) {
                            Text(word.e).font(.body).italic()
                                .foregroundStyle(.secondary)
                                .multilineTextAlignment(.center)
                            Button {
                                Speaker.shared.speak(word.e)
                            } label: {
                                Label("读例句", systemImage: "speaker.wave.2")
                                    .font(.footnote)
                            }
                        }
                    }
                } else {
                    Button("显示释义") { revealed = true }
                        .buttonStyle(.bordered)
                }
            }
        }
        .frame(maxWidth: .infinity)
        .padding(24)
        .glassCard(cornerRadius: 32)
        .overlay(alignment: .topLeading) {
            if dragOffset.width > 40 {
                Text("认识").font(.title2.bold()).foregroundStyle(.green)
                    .padding(8).overlay(RoundedRectangle(cornerRadius: 8).stroke(.green, lineWidth: 2))
                    .padding(16)
            }
        }
        .overlay(alignment: .topTrailing) {
            if dragOffset.width < -40 {
                Text("不认识").font(.title2.bold()).foregroundStyle(.red)
                    .padding(8).overlay(RoundedRectangle(cornerRadius: 8).stroke(.red, lineWidth: 2))
                    .padding(16)
            }
        }
        .overlay(alignment: .bottom) {
            if dragOffset.height > 50 {
                Text("模糊").font(.title2.bold()).foregroundStyle(.orange)
                    .padding(8).overlay(RoundedRectangle(cornerRadius: 8).stroke(.orange, lineWidth: 2))
                    .padding(16)
            }
        }
        .onTapGesture { if !spellingMode { revealed = true } }
    }

    private func spellingArea(_ word: Word) -> some View {
        VStack(spacing: 10) {
            HStack {
                TextField("输入英文拼写", text: $spellingInput)
                    .textFieldStyle(.roundedBorder)
                    .autocorrectionDisabled()
                    .textInputAutocapitalization(.never)
                Button("检查") {
                    let ok = spellingInput.trimmingCharacters(in: .whitespaces).lowercased() == word.w.lowercased()
                    spellingResult = ok
                    revealed = true
                    if ok { Speaker.shared.speak(word.w) }
                }
                .buttonStyle(.borderedProminent)
            }
            if let ok = spellingResult {
                Text(ok ? "拼对了：\(word.w)" : "正确拼写：\(word.w)")
                    .foregroundStyle(ok ? .green : .red)
            }
        }
    }

    private func swipeGesture(_ word: Word) -> some Gesture {
        DragGesture()
            .onChanged { value in dragOffset = value.translation }
            .onEnded { value in
                let dx = value.translation.width
                let dy = value.translation.height
                dragOffset = .zero
                if dx > 90 {
                    advance(word, .known)
                } else if dx < -90 {
                    advance(word, .unknown)
                } else if dy > 90 {
                    advance(word, .fuzzy)
                }
            }
    }

    private var swipeHints: some View {
        HStack(spacing: 24) {
            Label("左滑 不认识", systemImage: "arrow.left").foregroundStyle(.red)
            Label("下滑 模糊", systemImage: "arrow.down").foregroundStyle(.orange)
            Label("右滑 认识", systemImage: "arrow.right").foregroundStyle(.green)
        }
        .font(.footnote)
        .padding(.top, 4)
    }

    private var doneView: some View {
        VStack(spacing: 16) {
            Image(systemName: "checkmark.seal.fill").font(.system(size: 56)).foregroundStyle(.green)
            Text("这一组学完了").font(.title2.bold())
            Text("已学 \(store.learnedCount(in: store.currentLibrary)) / \(store.currentLibrary.words.count) 词 · 已掌握 \(store.masteredCount(in: store.currentLibrary)) 词")
                .foregroundStyle(.secondary)
            Button("再来一组") { restart() }
                .buttonStyle(.borderedProminent)
        }
        .padding(.top, 60)
    }

    private func advance(_ word: Word, _ grade: Store.Grade) {
        store.grade(word, grade)
        revealed = false
        spellingInput = ""
        spellingResult = nil
        if grade == .unknown {
            // 不认识的词隔 3 张卡再出现，组内反复强化；模糊的隔 8 张
            let insertAt = min(queue.count, index + 4)
            queue.insert(word, at: insertAt)
        } else if grade == .fuzzy {
            let insertAt = min(queue.count, index + 9)
            queue.insert(word, at: insertAt)
        }
        index += 1
        if index >= queue.count {
            finished = true
        } else if store.autoPronounce, let next = current {
            // 切到下一个词自动发音（可带逐字母拼读）；拼写模式下不读单词以免泄题，只在检查后读
            if !spellingMode {
                Speaker.shared.speakWord(next.w, spell: store.autoSpell)
            }
        }
    }

    private func restart() {
        queue = store.todayQueue()
        index = 0
        revealed = false
        spellingInput = ""
        spellingResult = nil
        finished = queue.isEmpty
        if let first = queue.first, !spellingMode, store.autoPronounce {
            Speaker.shared.speakWord(first.w, spell: store.autoSpell)
        }
    }
}

// MARK: - 词库
struct LibraryView: View {
    @EnvironmentObject var store: Store
    @State private var showCreate = false

    var body: some View {
        NavigationStack {
            List {
                Section("内置词库") {
                    ForEach(store.libraries.filter { !$0.isCustom }) { lib in
                        libraryRow(lib)
                    }
                }
                Section("我的词库") {
                    ForEach(store.libraries.filter { $0.isCustom }) { lib in
                        libraryRow(lib)
                    }
                    .onDelete { offsets in
                        let custom = store.libraries.filter { $0.isCustom }
                        for i in offsets { store.deleteLibrary(custom[i]) }
                    }
                    Button {
                        showCreate = true
                    } label: {
                        Label("新建词库", systemImage: "plus.circle.fill")
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(GlassBackground())
            .navigationTitle("词库")
            .sheet(isPresented: $showCreate) { CreateLibraryView() }
        }
    }

    private func libraryRow(_ lib: WordLibrary) -> some View {
        Button {
            store.currentLibraryID = lib.id
        } label: {
            HStack {
                VStack(alignment: .leading, spacing: 4) {
                    Text(lib.name).foregroundStyle(.primary)
                    Text("\(lib.words.count) 词 · 已学 \(store.learnedCount(in: lib)) · 待复习 \(store.dueCount(in: lib))")
                        .font(.footnote).foregroundStyle(.secondary)
                }
                Spacer()
                if store.currentLibraryID == lib.id {
                    Image(systemName: "checkmark.circle.fill").foregroundStyle(.teal)
                }
            }
        }
        .listRowBackground(Color.white.opacity(0.06))
    }
}

struct CreateLibraryView: View {
    @EnvironmentObject var store: Store
    @Environment(\.dismiss) var dismiss
    @State private var name = ""
    @State private var text = ""

    var body: some View {
        NavigationStack {
            Form {
                Section("词库名称") {
                    TextField("例如：我的生词表", text: $name)
                }
                Section("单词表（每行一个）") {
                    TextEditor(text: $text)
                        .frame(minHeight: 220)
                        .autocorrectionDisabled()
                        .textInputAutocapitalization(.never)
                    Text("格式：单词 释义，或 单词,释义，或只有单词。每行一个，可从别处整段粘贴。")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .navigationTitle("新建词库")
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("创建") {
                        store.addCustomLibrary(name: name.isEmpty ? "我的词库" : name, text: text)
                        dismiss()
                    }
                    .disabled(text.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                }
            }
        }
    }
}

// MARK: - 生词本
struct FavoritesView: View {
    @EnvironmentObject var store: Store
    @State private var search = ""

    var body: some View {
        NavigationStack {
            List {
                ForEach(filtered, id: \.word.id) { item in
                    VStack(alignment: .leading, spacing: 4) {
                        HStack {
                            Text(item.word.w).font(.headline)
                            if !item.word.p.isEmpty {
                                Text("/\(item.word.p)/").font(.footnote).foregroundStyle(.secondary)
                            }
                            Spacer()
                            Button {
                                Speaker.shared.speak(item.word.w)
                            } label: {
                                Image(systemName: "speaker.wave.2")
                            }
                        }
                        Text(item.word.t).font(.subheadline).foregroundStyle(.secondary)
                        Text(item.library).font(.caption).foregroundStyle(.tertiary)
                    }
                }
            }
            .scrollContentBackground(.hidden)
            .background(GlassBackground())
            .navigationTitle("生词本")
            .searchable(text: $search, prompt: "搜索生词")
            .overlay {
                if store.favoriteWords.isEmpty {
                    VStack(spacing: 10) {
                        Image(systemName: "star").font(.largeTitle).foregroundStyle(.secondary)
                        Text("还没有生词").font(.headline)
                        Text("学习时点星标，单词会出现在这里").foregroundStyle(.secondary)
                    }
                }
            }
        }
    }

    private var filtered: [(library: String, word: Word)] {
        let all = store.favoriteWords
        guard !search.isEmpty else { return all }
        return all.filter { $0.word.w.lowercased().contains(search.lowercased()) || $0.word.t.contains(search) }
    }
}

// MARK: - 我的
struct MeView: View {
    @EnvironmentObject var store: Store
    @State private var showReset = false

    var body: some View {
        NavigationStack {
            List {
                Section("今日") {
                    LabeledContent("当前词库", value: store.currentLibrary.name)
                    LabeledContent("今日已学", value: "\(store.todayDone) 词")
                    LabeledContent("待复习", value: "\(store.dueCount(in: store.currentLibrary)) 词")
                    Stepper("每日新词目标：\(store.dailyGoal)", value: $store.dailyGoal, in: 5...200, step: 5)
                    Toggle("切词自动发音", isOn: $store.autoPronounce)
                    Toggle("自动拼读字母", isOn: $store.autoSpell)
                }
                Section("总进度") {
                    LabeledContent("已学", value: "\(store.learnedCount(in: store.currentLibrary)) / \(store.currentLibrary.words.count)")
                    LabeledContent("已掌握", value: "\(store.masteredCount(in: store.currentLibrary)) 词")
                    LabeledContent("生词本", value: "\(store.favoriteWords.count) 词")
                }
                Section {
                    Button("重置学习进度", role: .destructive) { showReset = true }
                }
                Section {
                    Text("复习排期按艾宾浩斯遗忘曲线并自适应：认识后间隔 1、2、4、7、15、30 天；每个词有记忆强度系数，忘得越多系数越低、间隔越短、出现越频繁，队列里也排越前；模糊 4 小时后且本组隔 8 张再现；不认识 10 分钟后且本组隔 3 张再现。词库数据来自开源词典 ECDICT。")
                        .font(.footnote).foregroundStyle(.secondary)
                }
            }
            .scrollContentBackground(.hidden)
            .background(GlassBackground())
            .navigationTitle("我的")
            .confirmationDialog("确定重置全部学习进度？", isPresented: $showReset, titleVisibility: .visible) {
                Button("重置", role: .destructive) { store.resetProgress() }
                Button("取消", role: .cancel) {}
            }
        }
    }
}


/// 纯黑背景（液态玻璃卡片浮在纯黑上，只靠边缘高光和折射区分）
struct GlassBackground: View {
    var body: some View {
        Color.black.ignoresSafeArea()
    }
}

extension View {
    /// 液态玻璃卡片：iOS 26 用系统 Liquid Glass（带折射和高光），旧系统回退毛玻璃材质
    @ViewBuilder
    func glassCard(cornerRadius: CGFloat = 32) -> some View {
        if #available(iOS 26.0, *) {
            // 不再叠加描边：系统液态玻璃自带柔和的边缘高光，硬描边会显生硬
            self
                .glassEffect(.regular.tint(.white.opacity(0.04)).interactive(),
                             in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                .shadow(color: .black.opacity(0.25), radius: 24, y: 10)
        } else {
            self
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .stroke(.white.opacity(0.10), lineWidth: 0.5)
                )
                .shadow(color: .black.opacity(0.25), radius: 24, y: 10)
        }
    }
}
