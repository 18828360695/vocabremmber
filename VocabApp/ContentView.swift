import SwiftUI
import UIKit

/// 触觉反馈：滑过判定线轻震一下，判定成功中震，弹回轻震
enum Haptics {
    private static let selection = UISelectionFeedbackGenerator()
    private static let light = UIImpactFeedbackGenerator(style: .light)
    private static let medium = UIImpactFeedbackGenerator(style: .medium)
    static func tick() { selection.selectionChanged() }
    static func impact(_ style: UIImpactFeedbackGenerator.FeedbackStyle) {
        (style == .medium ? medium : light).impactOccurred()
    }
}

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
    @State private var cardOpacity: Double = 1
    @State private var cardScale: CGFloat = 1
    @State private var flying = false
    @State private var stampGrade: Store.Grade? = nil

    var current: Word? { index < queue.count ? queue[index] : nil }

    var body: some View {
        NavigationStack {
            VStack(spacing: 12) {
                header
                if finished || current == nil {
                    doneView
                    Spacer()
                } else if let word = current {
                    card(word)
                        .frame(maxWidth: .infinity, maxHeight: .infinity)
                        .offset(dragOffset)
                        .rotationEffect(.degrees(Double(dragOffset.width) / 20))
                        .opacity(cardOpacity)
                        .scaleEffect(cardScale)
                    if spellingMode { spellingArea(word) }
                    gradeButtons(word)
                }
            }
            .padding(.horizontal, 16)
            .padding(.top, 8)
            .padding(.bottom, 8)
            .background(GlassBackground())
            .navigationTitle(store.currentLibrary.name)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                Toggle("拼写", isOn: $spellingMode).toggleStyle(.button)
            }
            .onAppear {
                if queue.isEmpty && !finished { restart() }
                pronounceCurrent(delay: 0.4)
            }
            .onChange(of: store.currentLibraryID) { _ in restart() }
        }
    }

    private var header: some View {
        VStack(spacing: 6) {
            ProgressView(value: Double(min(index, queue.count)), total: Double(max(queue.count, 1))).tint(.teal)
            HStack {
                Text("今日已学 \(store.todayDone) / 目标 \(store.dailyGoal)")
                Spacer()
                Text("本组 \(min(index + 1, queue.count)) / \(queue.count)")
            }
            .font(.footnote).foregroundStyle(.secondary)
        }
    }

    private func card(_ word: Word) -> some View {
        VStack(spacing: 18) {
            HStack {
                Spacer()
                Button {
                    store.toggleFavorite(word)
                } label: {
                    Image(systemName: store.isFavorite(word) ? "star.fill" : "star")
                        .foregroundStyle(.orange).font(.title2)
                }
            }
            Spacer(minLength: 0)
            if spellingMode && !revealed {
                Text(word.t).font(.title2).multilineTextAlignment(.center)
                    .minimumScaleFactor(0.7)
                if !word.p.isEmpty {
                    Text("/\(word.p)/").font(.title3).foregroundStyle(.secondary)
                }
            } else {
                Text(word.w)
                    .font(.system(size: 58, weight: .bold))
                    .multilineTextAlignment(.center)
                    .minimumScaleFactor(0.55)
                    .lineLimit(2)
                if !word.p.isEmpty {
                    Text("/\(word.p)/").font(.title3).foregroundStyle(.secondary)
                }
                Button {
                    Speaker.shared.speak(word.w)
                } label: {
                    Label("发音", systemImage: "speaker.wave.2.fill")
                        .font(.headline)
                        .padding(.horizontal, 18).padding(.vertical, 8)
                }
                .buttonStyle(.bordered)
                if revealed {
                    Divider().opacity(0.25)
                    Text(word.t).font(.title2).multilineTextAlignment(.center)
                        .minimumScaleFactor(0.65)
                    if !word.r.isEmpty {
                        Label(word.r, systemImage: "puzzlepiece.extension")
                            .font(.subheadline).foregroundStyle(.teal)
                            .multilineTextAlignment(.center)
                            .minimumScaleFactor(0.7)
                    }
                    if !word.e.isEmpty {
                        VStack(spacing: 8) {
                            Text("例句").font(.caption.bold()).foregroundStyle(.teal)
                            Text(word.e)
                                .font(.system(size: 20)).italic()
                                .foregroundStyle(.primary.opacity(0.85))
                                .multilineTextAlignment(.center)
                                .minimumScaleFactor(0.7)
                            Button {
                                Speaker.shared.speak(word.e)
                            } label: {
                                Label("读例句", systemImage: "speaker.wave.2")
                                    .font(.subheadline)
                            }
                            .buttonStyle(.bordered)
                        }
                        .padding(.top, 4)
                    }
                } else {
                    Button("显示释义") {
                        withAnimation(.easeInOut(duration: 0.25)) { revealed = true }
                    }
                    .buttonStyle(.borderedProminent)
                    .controlSize(.large)
                }
            }
            Spacer(minLength: 0)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
        .padding(20)
        .glassCard(cornerRadius: 24)
        .overlay(alignment: .topLeading) {
            if stampGrade == .known { stamp("认识", .green) }
        }
        .overlay(alignment: .topTrailing) {
            if stampGrade == .unknown { stamp("不认识", .red) }
        }
        .overlay(alignment: .bottom) {
            if stampGrade == .fuzzy {
                stamp("模糊", .orange).padding(.bottom, 20)
            }
        }
        .onTapGesture {
            if !spellingMode && !revealed {
                withAnimation(.easeInOut(duration: 0.25)) { revealed = true }
            }
        }
    }

    private func stamp(_ text: String, _ color: Color) -> some View {
        Text(text).font(.title.bold()).foregroundStyle(color)
            .padding(.horizontal, 14).padding(.vertical, 6)
            .overlay(RoundedRectangle(cornerRadius: 10).stroke(color, lineWidth: 3))
            .rotationEffect(.degrees(-8))
            .padding(22)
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
                    withAnimation { revealed = true }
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

    /// 点按判定：不认识 / 模糊 / 认识，三个大按钮拇指可达
    private func gradeButtons(_ word: Word) -> some View {
        HStack(spacing: 12) {
            gradeButton("不认识", icon: "xmark", color: .red) {
                tapGrade(word, .unknown, to: CGSize(width: -780, height: 40))
            }
            gradeButton("模糊", icon: "questionmark", color: .orange) {
                tapGrade(word, .fuzzy, to: CGSize(width: 0, height: 880))
            }
            gradeButton("认识", icon: "checkmark", color: .green) {
                tapGrade(word, .known, to: CGSize(width: 780, height: 40))
            }
        }
        .disabled(flying)
        .opacity(flying ? 0.5 : 1)
    }

    private func gradeButton(_ title: String, icon: String, color: Color,
                             action: @escaping () -> Void) -> some View {
        Button(action: action) {
            VStack(spacing: 4) {
                Image(systemName: icon).font(.title3.bold())
                Text(title).font(.headline)
            }
            .foregroundStyle(color)
            .frame(maxWidth: .infinity)
            .frame(height: 64)
            .background(color.opacity(0.14),
                        in: RoundedRectangle(cornerRadius: 18, style: .continuous))
            .overlay(
                RoundedRectangle(cornerRadius: 18, style: .continuous)
                    .stroke(color.opacity(0.45), lineWidth: 1)
            )
            .contentShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
        }
        .buttonStyle(PressScaleStyle())
    }

    private func tapGrade(_ word: Word, _ grade: Store.Grade, to target: CGSize) {
        guard !flying else { return }
        stampGrade = grade
        flyOut(word, grade, to: target)
    }

    /// 卡片飞出动画：先滑出屏幕并淡出，再切下一张并带入场缩放
    private func flyOut(_ word: Word, _ grade: Store.Grade, to target: CGSize) {
        flying = true
        // 判定成立：认识轻震、不认识中震、模糊轻震，手指能分辨结果
        Haptics.impact(grade == .unknown ? .medium : .light)
        // 弹簧飞出：带一点回弹感而不是匀速滑走
        withAnimation(.spring(response: 0.42, dampingFraction: 0.74)) {
            dragOffset = target
            cardScale = 1.02
        }
        withAnimation(.easeIn(duration: 0.3).delay(0.06)) {
            cardOpacity = 0
        }
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.3) {
            stampGrade = nil
            advance(word, grade)
            // 下一张从下方略小处弹入，低阻尼过冲一下再稳住
            dragOffset = CGSize(width: 0, height: 42)
            cardScale = 0.92
            cardOpacity = 0
            withAnimation(.spring(response: 0.5, dampingFraction: 0.58)) {
                dragOffset = .zero
                cardScale = 1
                cardOpacity = 1
            }
            flying = false
            pronounceCurrent(delay: 0.18)
        }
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
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    private func pronounceCurrent(delay: Double) {
        guard store.autoPronounce, !spellingMode else { return }
        DispatchQueue.main.asyncAfter(deadline: .now() + delay) {
            guard store.autoPronounce, !spellingMode, let word = current else { return }
            Speaker.shared.speakWord(word.w, spell: store.autoSpell)
        }
    }

    private func advance(_ word: Word, _ grade: Store.Grade) {
        store.grade(word, grade)
        revealed = false
        spellingInput = ""
        spellingResult = nil
        if grade == .unknown {
            let insertAt = min(queue.count, index + 4)
            queue.insert(word, at: insertAt)
        } else if grade == .fuzzy {
            let insertAt = min(queue.count, index + 9)
            queue.insert(word, at: insertAt)
        }
        index += 1
        if index >= queue.count {
            finished = true
        }
    }

    private func restart() {
        queue = store.todayQueue()
        index = 0
        revealed = false
        spellingInput = ""
        spellingResult = nil
        finished = queue.isEmpty
        dragOffset = .zero
        cardOpacity = 1
        cardScale = 1
        flying = false
        pronounceCurrent(delay: 0.4)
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
                    Text("复习排期按艾宾浩斯遗忘曲线并自适应：认识后间隔 1、2、4、7、15、30 天；每个词有记忆强度系数，忘得越多系数越低、间隔越短、出现越频繁，队列里也排越前；模糊 4 小时后且本组隔 8 张再现；不认识 10 分钟后且本组隔 3 张再现。词库数据来自开源词典 ECDICT（MIT），例句来自 Princeton WordNet 3.0 与 Tatoeba（CC BY 2.0 FR / CC0 1.0），词根词缀为规则启发式拆解，仅作记忆辅助、非权威词源。完整许可见仓库 LICENSES 与 DATA_SOURCES.md。")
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

/// 按下时轻微缩小+变暗，松手弹簧回弹，给点按一个物理反馈
struct PressScaleStyle: ButtonStyle {
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .scaleEffect(configuration.isPressed ? 0.94 : 1)
            .opacity(configuration.isPressed ? 0.75 : 1)
            .animation(.spring(response: 0.28, dampingFraction: 0.55),
                       value: configuration.isPressed)
    }
}

extension View {
    /// 液态玻璃卡片：iOS 26 用系统 Liquid Glass（带折射和高光），旧系统回退毛玻璃材质
    @ViewBuilder
    func glassCard(cornerRadius: CGFloat = 24) -> some View {
        if #available(iOS 26.0, *) {
            // 不再叠加描边：系统液态玻璃自带柔和的边缘高光，硬描边会显生硬
            self
                .glassEffect(.regular.tint(.white.opacity(0.04)),
                             in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                .shadow(color: .black.opacity(0.25), radius: 14, y: 6)
        } else {
            self
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous))
                .overlay(
                    RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
                        .stroke(.white.opacity(0.10), lineWidth: 0.5)
                )
                .shadow(color: .black.opacity(0.25), radius: 14, y: 6)
        }
    }
}
