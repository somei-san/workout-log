import GRDB
import SwiftUI

/// 種目(ホーム)
struct HomeView: View {
    enum Mode: String {
        case all, part
    }

    @Environment(\.appDatabase) private var database
    @Environment(\.scenePhase) private var scenePhase
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 見方や並べ方を変えたときに、同じ種目のカードを新しい位置へすべらせるための名前の範囲
    @Namespace private var cardSpace
    @AppStorage("home.mode") private var mode = Mode.all
    /// 並べ方は見方ごとに覚えておく
    @AppStorage("home.sort.all") private var sortAll = SortRule.elapsedDesc
    @AppStorage("home.sort.part") private var sortPart = SortRule.elapsedDesc
    @AppStorage(SettingsKey.partOrder) private var partOrder = ""
    /// 部位を並べ替えている間の状態。並べ替えていなければ nil
    @State private var reorder: PartReorder?
    /// 並べ替えの間、ドラッグが続いているか。ドラッグが終わるか取り消されると false に戻る
    @GestureState private var isReordering = false
    /// 並べ替えの間に出す部位の帯の高さ。文字の大きさの設定に合わせて変える
    @ScaledMetric private var bandHeight: CGFloat = 46
    /// 経過日数の基準。日をまたいでアプリに戻ったときに数え直すため、状態で持つ
    @State private var today = LocalDay.today()
    @State private var cards: [ExerciseCard] = []
    @State private var path: [Route] = []
    @State private var isAdding = false
    @State private var isShowingSettings = false
    @State private var showsHidden = false
    @State private var editing: Exercise?
    @State private var deleting: Exercise?
    @AppStorage(SettingsKey.cardSize) private var cardSize = CardSize.initial
    @AppStorage(SettingsKey.showsSearch) private var showsSearch = ShowsSearch.initial
    /// 検索欄に打った文字。空ならすべての種目を出す
    @State private var query = ""
    /// 種目ごとの、検索で比べる先（名前と読み）。打つたびに読みを作り直さないよう、種目を読んだときに作る
    @State private var searchKeys: [Int64: [String]] = [:]

    var body: some View {
        NavigationStack(path: $path) {
            ScrollView {
                VStack {
                    if showsSearch && !cards.isEmpty {
                        searchField
                    }
                    let found = cards.filter(matchesQuery)
                    let visible = rule.sorted(found.filter { !$0.exercise.isHidden }, today: today)
                    switch mode {
                    case .all:
                        grid(visible)
                    case .part:
                        let groups = Dictionary(grouping: visible, by: \.exercise.part)
                        let parts = PartOrder.decode(partOrder).filter { groups[$0] != nil }
                        ForEach(parts.indices, id: \.self) { i in
                            partSection(parts[i], groups[parts[i]]!, index: i, parts: parts, groups: groups)
                        }
                    }
                    if found.isEmpty && !cards.isEmpty {
                        Text("見つかりません")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                            .padding(.top, 24)
                    }
                    let hidden = rule.sorted(found.filter(\.exercise.isHidden), today: today)
                    if !hidden.isEmpty {
                        DisclosureGroup("非表示の種目(\(hidden.count))", isExpanded: $showsHidden) {
                            grid(hidden)
                        }
                        .font(.footnote)
                        .padding(.horizontal)
                        .padding(.vertical, 12)
                    }
                }
                // 見方や並べ方を変えたら、いきなり並べ直さずに、同じカードを新しい位置へすべらせる（切り替えの Binding で動かす）。
                // 視差効果を減らす設定では、カードをすべらせずに、一覧ごと薄く消して出し直す
                .id(reduceMotion ? "\(mode)-\(rule)" : "cards")
            }
            // 一覧を動かしたら、検索のキーボードを閉じて一覧を広く見せる
            .scrollDismissesKeyboard(.immediately)
            // 並べ替えの間は、種目のグリッドを隠し、部位の帯だけを上に並べる。
            // グリッドは消さずに透明にする。消すと、ドラッグを受けている部位の名前も消え、ドラッグが途切れるため
            .opacity(reorder == nil ? 1 : 0)
            .scrollDisabled(reorder != nil)
            .overlay {
                if let reorder {
                    PartReorderView(reorder: reorder)
                        .allowsHitTesting(false)
                }
            }
            .onChange(of: isReordering) {
                if !isReordering { finishReorder() }
            }
            .sensoryFeedback(.impact, trigger: reorder != nil) { _, isOn in isOn }
            // 始めたときと離したときは、入る位置が変わったのではないので振動しない
            .sensoryFeedback(.selection, trigger: reorder?.target) { old, new in old != nil && new != nil }
            .overlay {
                if cards.isEmpty {
                    ContentUnavailableView("種目がありません", systemImage: "dumbbell", description: Text("右上の「＋」で種目を追加します"))
                }
            }
            .toolbar {
                // 切り替えは自分の枠を持つので、ツールバーの枠を重ねると二重に見える
                if #available(iOS 26.0, *) {
                    ToolbarItem(placement: .topBarLeading) { modePicker }
                        .sharedBackgroundVisibility(.hidden)
                } else {
                    ToolbarItem(placement: .topBarLeading) { modePicker }
                }
                ToolbarItem(placement: .topBarLeading) {
                    Menu {
                        Picker("並べ替え [\(mode == .all ? "すべて" : "部位")]", selection: (mode == .all ? $sortAll : $sortPart).animation(motion)) {
                            ForEach(SortRule.allCases, id: \.self) { Text($0.label).tag($0) }
                        }
                        .pickerStyle(.inline)
                    } label: {
                        Label("並べ替え", systemImage: "arrow.up.arrow.down")
                    }
                }
                ToolbarItemGroup(placement: .topBarTrailing) {
                    Button("設定", systemImage: "gearshape") { isShowingSettings = true }
                    Button("種目を追加", systemImage: "plus") { isAdding = true }
                }
            }
            .navigationBarTitleDisplayMode(.inline)
            .navigationDestination(for: Route.self) { route in
                switch route {
                case .history(let exerciseId):
                    HistoryView(exerciseId: exerciseId, path: $path)
                case .record(let recordId):
                    RecordView(target: .existing(recordId: recordId))
                case .newRecord(let exerciseId, _):
                    RecordView(target: .new(exerciseId: exerciseId))
                case .analysis(let exerciseId):
                    AnalysisView(exerciseId: exerciseId)
                }
            }
            .sheet(isPresented: $isAdding) {
                ExerciseFormView(exercise: Exercise(name: "", part: .chest))
            }
            .sheet(isPresented: $isShowingSettings) {
                SettingsSheet()
            }
            // 長押しの「種目の設定」は、設定のシートを「この種目」を選んで開く
            .sheet(item: $editing) { exercise in
                SettingsSheet(exercise: exercise)
            }
            .sheet(item: $deleting) { exercise in
                ExerciseDeleteView(exercise: exercise)
            }
        }
        // 検索欄を消したら、打っていた文字も消して、すべての種目を出す
        .onChange(of: showsSearch) {
            if !showsSearch { query = "" }
        }
        .onChange(of: scenePhase) {
            if scenePhase == .active { today = .today() }
        }
        .onReceive(NotificationCenter.default.publisher(for: UIApplication.significantTimeChangeNotification)) { _ in
            today = .today()
        }
        .task(id: today) {
            let today = today
            let observation = ValueObservation.tracking { db in try ExerciseCard.fetchAll(db, today: today) }
            do {
                // 種目を足したり、消したり、非表示にしたりしたときは、カードを薄く出し入れして、周りのカードをすべらせて詰める
                var isFirst = true
                for try await value in observation.values(in: database.reader) {
                    searchKeys = Dictionary(value.compactMap { card in card.id.map { ($0, ExerciseSearch.keys(for: card.exercise.name)) } },
                                            uniquingKeysWith: { first, _ in first })
                    Motion.update(animated: !isFirst, reduceMotion: reduceMotion) { cards = value }
                    isFirst = false
                }
            } catch {
                print("ホームの種目を読めない: \(error)")
            }
        }
    }

    /// 一覧の上の検索欄。地は薄い灰色にして、カードと同じくらい控えめにする
    private var searchField: some View {
        HStack(spacing: 6) {
            Image(systemName: "magnifyingglass")
                .foregroundStyle(.secondary)
                .accessibilityHidden(true)
            TextField("種目を検索", text: $query)
                .submitLabel(.search)
                .autocorrectionDisabled()
                .textInputAutocapitalization(.never)
                .accessibilityIdentifier("home.search")
            if !query.isEmpty {
                Button("検索を消す", systemImage: "xmark.circle.fill") { query = "" }
                    .labelStyle(.iconOnly)
                    .foregroundStyle(.tertiary)
            }
        }
        .font(.subheadline)
        .padding(.horizontal, 10)
        .padding(.vertical, 7)
        .background(Color(.secondarySystemBackground), in: .rect(cornerRadius: 10))
        .padding(.horizontal, 8)
        .padding(.bottom, 2)
    }

    private func matchesQuery(_ card: ExerciseCard) -> Bool {
        guard showsSearch, !query.isEmpty else { return true }
        guard let id = card.id, let keys = searchKeys[id] else {
            return ExerciseSearch.matches(query, name: card.exercise.name)
        }
        return ExerciseSearch.matches(query, keys: keys)
    }

    private var modePicker: some View {
        Picker("見方", selection: $mode.animation(motion)) {
            Text("すべて").tag(Mode.all)
            Text("部位").tag(Mode.part)
        }
        .pickerStyle(.segmented)
        .fixedSize()
    }

    /// 部位の名前と種目のグリッドをまとめた区切り。名前を長押しすると並べ替えを始める。
    /// parts と groups は、種目の無い部位を除いた、画面に出ている部位とその種目
    private func partSection(_ part: Part, _ cards: [ExerciseCard], index: Int, parts: [Part], groups: [Part: [ExerciseCard]]) -> some View {
        VStack {
            Text(part.label)
                .font(.footnote.bold())
                .foregroundStyle(.secondary)
                .padding(.horizontal)
                .padding(.top, 8)
                .contentShape(.rect)
                .gesture(reorderGesture(part, index: index, parts: parts, groups: groups))
                // ドラッグできない VoiceOver でも並べ替えられるようにする
                .accessibilityActions {
                    if index > 0 {
                        Button("前へ移動") { save(parts.moving(from: index, to: index - 1)) }
                    }
                    if index + 1 < parts.count {
                        Button("後ろへ移動") { save(parts.moving(from: index, to: index + 1)) }
                    }
                }
                // 長押しを受けるのは名前のまわりだけにする。行の幅いっぱいで受けると、名前の右の空いたところに
                // 指を置いたときにもスクロールせず、長押しを待ってしまう（#114）
                .frame(maxWidth: .infinity, alignment: .leading)
            grid(cards)
        }
    }

    /// 部位の名前を長押しして、そのまま上下にドラッグする操作
    private func reorderGesture(_ part: Part, index: Int, parts: [Part], groups: [Part: [ExerciseCard]]) -> some Gesture {
        LongPressGesture(minimumDuration: 0.3)
            .sequenced(before: DragGesture(minimumDistance: 0))
            .updating($isReordering) { value, state, _ in
                if case .second(true, _) = value { state = true }
            }
            .onChanged { value in
                guard case .second(true, let drag) = value else { return }
                if reorder == nil {
                    let bands = parts.map { PartReorder.Band(part: $0, names: groups[$0, default: []].map(\.exercise.name)) }
                    // 文字を大きくしても、7 部位の帯が 1 画面に収まる高さにとどめる
                    let height = min(bandHeight, 64)
                    withAnimation(.snappy) { reorder = PartReorder(bands: bands, held: part, start: index, bandHeight: height) }
                }
                guard let moved = drag?.translation.height, let target = reorder?.target(moved: moved) else { return }
                reorder?.moved = moved
                if target != reorder?.target {
                    withAnimation(.snappy) { reorder?.target = target }
                }
            }
    }

    private func finishReorder() {
        guard let reorder else { return }
        save(reorder.order)
        withAnimation(.snappy) { self.reorder = nil }
    }

    /// 画面に出ている部位の並びを、種目の無い部位を含む部位の並びに当てはめて保存する
    private func save(_ visible: [Part]) {
        partOrder = PartOrder.encode(PartOrder.applying(visible, to: PartOrder.decode(partOrder)))
    }

    private func grid(_ cards: [ExerciseCard]) -> some View {
        // リストは行を細い線で区切るので、行の間を空けない
        CardGrid(spacing: cardSize == .list ? 0 : 6) {
            ForEach(cards) { card in
                NavigationLink(value: Route.history(exerciseId: card.exercise.id!)) {
                    ExerciseCardView(card: card, today: today, size: cardSize, isLast: card.id == cards.last?.id)
                }
                // 「すべて」と「部位」では別のグリッドに並ぶので、同じ種目のカードを結び付けて、前の位置から動かす
                .matchedGeometryEffect(id: card.exercise.id, in: cardSpace, isOn: !reduceMotion)
                .buttonStyle(.plain)
                .contextMenu {
                    let exercise = card.exercise
                    Section(exercise.name) {
                        Button("種目の設定", systemImage: "gearshape") { editing = exercise }
                        if exercise.isHidden {
                            Button("再表示", systemImage: "eye") { setHidden(exercise, false) }
                        } else {
                            Button("非表示", systemImage: "eye.slash") { setHidden(exercise, true) }
                        }
                        Button("削除", systemImage: "trash", role: .destructive) { deleting = exercise }
                    }
                }
                .layoutValue(key: CardUnits.self, value: cardSize.units)
            }
        }
        // リストは背景の無い行なので、検索欄や部位の名前と左端をそろえる
        .padding(.horizontal, cardSize == .list ? 16 : 8)
    }

    private func setHidden(_ exercise: Exercise, _ isHidden: Bool) {
        var exercise = exercise
        exercise.isHidden = isHidden
        do {
            try database.writer.write { db in try exercise.update(db) }
        } catch {
            print("種目を非表示にできない: \(error)")
        }
    }

    private var rule: SortRule { mode == .all ? sortAll : sortPart }

    private var motion: Animation { Motion.animation(reduceMotion: reduceMotion) }
}

/// 種目のカード。大はアイコンと字を大きくし、小は字を小さくして経過日数を省き、名前だけを出す。
/// 中は名前にカードの幅を全部使い、アイコンと経過日数を下の行に小さく置く（#129）。
/// リストは背景を付けず、1 行に名前を全部出し、右に経過日数を出す
private struct ExerciseCardView: View {
    let card: ExerciseCard
    let today: LocalDay
    let size: CardSize
    /// 一覧の最後の種目か。リストでは、最後の行の下には区切りの線を引かない
    var isLast = false

    var body: some View {
        switch size {
        case .list: row
        case .medium: medium
        case .large, .small: wide
        }
    }

    /// 大と小。アイコンを左に置き、右に名前と経過日数
    private var wide: some View {
        HStack(spacing: size == .large ? 10 : 4) {
            PartIcon(part: card.exercise.part, size: size == .large ? 36 : 16)
            VStack(alignment: .leading, spacing: size == .large ? 3 : 2) {
                Text(card.exercise.name)
                    .font(size == .large ? .body.bold() : .caption)
                    .lineLimit(2)
                if size == .large {
                    Text(subtitle)
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .lineLimit(1)
                }
            }
            Spacer(minLength: 0)
        }
        .padding(size == .large ? 10 : 5)
        // グリッドは行の高さを一番高いカードに合わせるだけなので、背景を行の高さまで伸ばす
        .frame(minHeight: size == .large ? 68 : 40, maxHeight: .infinity)
        .background(Color(.secondarySystemBackground), in: .rect(cornerRadius: size == .large ? 8 : 6))
        .contentShape(.rect)
    }

    /// 中。アイコンが横幅を取ると名前が細切れに折り返すので、名前を上に幅いっぱいで出し、アイコンは下の行に小さく置く
    private var medium: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(card.exercise.name)
                .font(.subheadline.weight(.medium))
                .lineLimit(2)
                .frame(maxWidth: .infinity, alignment: .leading)
            Spacer(minLength: 0)
            HStack(spacing: 4) {
                PartIcon(part: card.exercise.part, size: 14)
                Text(elapsed)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(1)
            }
        }
        .padding(8)
        .frame(minHeight: 58, maxHeight: .infinity)
        .background(Color(.secondarySystemBackground), in: .rect(cornerRadius: 6))
        .contentShape(.rect)
    }

    /// リストの 1 行。上から目で追いやすいよう、名前は 1 行で全部出し、経過日数は右に薄く出す
    private var row: some View {
        HStack(spacing: 10) {
            PartIcon(part: card.exercise.part, size: 22)
            Text(card.exercise.name)
                .lineLimit(1)
            Spacer(minLength: 8)
            Text(elapsed)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .frame(minHeight: 44)
        .overlay(alignment: .bottom) {
            if !isLast {
                // 線はアイコンの右から引き、名前の左端とそろえる
                Divider().padding(.leading, 32)
            }
        }
        .contentShape(.rect)
    }

    /// 経過日数と最後に実施した日
    private var subtitle: String {
        guard let day = card.lastDay else { return elapsed }
        return elapsed + " " + String(format: "%02d/%02d", day.month, day.day)
    }

    /// 経過日数だけ。まだ実施していなければ「未実施」
    private var elapsed: String {
        guard let days = card.elapsedDays(today: today) else { return "未実施" }
        return "\(days)日前"
    }
}

private extension View {
    /// isOn のときだけ matchedGeometryEffect を掛ける。視差効果を減らす設定では、カードをすべらせないため
    @ViewBuilder
    func matchedGeometryEffect(id: Int64?, in namespace: Namespace.ID, isOn: Bool) -> some View {
        if isOn {
            matchedGeometryEffect(id: id, in: namespace)
        } else {
            self
        }
    }
}

/// カード 1 枚の幅（1 行を 12 に分けたうちのいくつか）
private struct CardUnits: LayoutValueKey {
    static let defaultValue = CardSize.initial.units
}

/// 大きさの違うカードを並べるグリッド。1 行に収まるだけ左から詰め、行の高さは一番高いカードに揃える
private struct CardGrid: Layout {
    var spacing: CGFloat

    func sizeThatFits(proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) -> CGSize {
        let width = proposal.width ?? 0
        let heights = rowHeights(width: width, subviews: subviews)
        return CGSize(width: width, height: heights.reduce(0, +) + spacing * CGFloat(max(heights.count - 1, 0)))
    }

    func placeSubviews(in bounds: CGRect, proposal: ProposedViewSize, subviews: Subviews, cache: inout ()) {
        let rows = CardRows.pack(subviews.map { $0[CardUnits.self] })
        let heights = rowHeights(width: bounds.width, subviews: subviews)
        var y = bounds.minY
        for (row, height) in zip(rows, heights) {
            var x = bounds.minX
            for i in row {
                let width = cardWidth(subviews[i][CardUnits.self], in: bounds.width)
                subviews[i].place(at: CGPoint(x: x, y: y), anchor: .topLeading, proposal: ProposedViewSize(width: width, height: height))
                x += width + spacing
            }
            y += height + spacing
        }
    }

    private func rowHeights(width: CGFloat, subviews: Subviews) -> [CGFloat] {
        CardRows.pack(subviews.map { $0[CardUnits.self] }).map { row in
            row.map { i in
                subviews[i].sizeThatFits(ProposedViewSize(width: cardWidth(subviews[i][CardUnits.self], in: width), height: nil)).height
            }.max() ?? 0
        }
    }

    /// units 分のカードの幅。12 に分けた 1 つ分の幅の units 倍に、間の隙間を足す。どの大きさでも 1 行の右端がそろう
    private func cardWidth(_ units: Int, in width: CGFloat) -> CGFloat {
        let total = CGFloat(CardRows.units)
        let unit = (width - spacing * (total - 1)) / total
        return unit * CGFloat(units) + spacing * CGFloat(units - 1)
    }
}
