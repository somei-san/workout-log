import SwiftUI

/// 設定のシート。ホームと種目の履歴の右上の歯車で開く。
/// 種目の履歴から開いたときは、上の切り替えで「この種目」と「アプリ全体」を分け、「この種目」を選んで開く。
/// 種目の設定とアプリ全体の設定を一度に片方だけ見せて、どちらを変えているかで迷わないようにするため。
/// どちらも変えたらすぐに効き、保存のボタンは持たない
struct SettingsSheet: View {
    enum Tab: Hashable {
        case exercise, app
    }

    @Environment(\.appDatabase) private var database
    @Environment(\.dismiss) private var dismiss
    @Environment(\.accessibilityReduceMotion) private var reduceMotion
    /// 変えている種目。ホームの歯車から開いたときは nil で、切り替えを出さずにアプリ全体だけを出す
    @State private var exercise: Exercise?
    @State private var tab: Tab

    init(exercise: Exercise? = nil) {
        _exercise = State(initialValue: exercise)
        _tab = State(initialValue: exercise == nil ? .app : .exercise)
    }

    var body: some View {
        NavigationStack {
            VStack(spacing: 0) {
                if exercise != nil {
                    Picker("設定の範囲", selection: $tab.animation(Motion.animation(reduceMotion: reduceMotion))) {
                        Text("この種目").tag(Tab.exercise)
                        Text("アプリ全体").tag(Tab.app)
                    }
                    .pickerStyle(.segmented)
                    .padding(.horizontal)
                    .padding(.vertical, 8)
                }
                // 種目の欄は切り替えても打ちかけの値を残すよう、種目をこのシートで持ち、欄には Binding で渡す
                if let binding = Binding($exercise), tab == .exercise {
                    Form {
                        ExerciseFields(exercise: binding)
                    }
                    .transition(.opacity)
                } else {
                    AppSettingsForm()
                        .transition(.opacity)
                }
            }
            .background(Color(.systemGroupedBackground))
            .navigationTitle("設定")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                // 設定は変えたときにすぐ保存するので、閉じるのは「保存して閉じる」の✓
                ConfirmToolbarItem("閉じる") { dismiss() }
            }
        }
        // 閉じるのは右上の✓だけにする。下へ払って閉じると、閉じたのか保存したのかが分かりにくいため
        .interactiveDismissDisabled()
        .onChange(of: exercise) { _, exercise in
            if let exercise { save(exercise) }
        }
    }

    /// 種目を保存する。名前が空の間は保存せず、前の名前のままにする
    private func save(_ exercise: Exercise) {
        var exercise = exercise
        exercise.name = exercise.name.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !exercise.name.isEmpty else { return }
        do {
            try database.writer.write { db in try exercise.save(db) }
        } catch {
            print("種目を保存できない: \(error)")
        }
    }
}

/// 設定の「アプリ全体」。全種目に効く設定
struct AppSettingsForm: View {
    @Environment(\.appDatabase) private var database
    @AppStorage(SettingsKey.intensity) private var intensity = IntensityKind.initial
    @AppStorage(SettingsKey.historyColumns) private var columnsRaw = HistoryColumn.initialRaw
    @AppStorage(SettingsKey.appearance) private var appearance = Appearance.initial
    @AppStorage(SettingsKey.showsElapsed) private var showsElapsed = ShowsElapsed.initial
    @AppStorage(SettingsKey.cardSize) private var cardSize = CardSize.initial
    @AppStorage(SettingsKey.showsSearch) private var showsSearch = ShowsSearch.initial
    @AppStorage(SettingsKey.setTrailing) private var setTrailing = SetTrailing.initial
    @State private var document: CSVDocument?
    @State private var isExporting = false

    private var columns: Set<HistoryColumn> { HistoryColumn.decode(columnsRaw) }

    var body: some View {
        Form {
            // アプリの全体に効くので、記録の入力欄や種目の履歴の表示項目より先に置く
            Section("外観") {
                ForEach(Appearance.allCases, id: \.self) { item in
                    Button {
                        appearance = item
                    } label: {
                        HStack(spacing: 12) {
                            AppearanceDot(appearance: item)
                            Text(item.label)
                                .foregroundStyle(Color.primary)
                            Spacer(minLength: 0)
                            if appearance == item {
                                Image(systemName: "checkmark")
                                    .fontWeight(.semibold)
                                    .accessibilityHidden(true)
                            }
                        }
                    }
                    .accessibilityAddTraits(appearance == item ? .isSelected : [])
                }
            }
            Section("種目一覧") {
                Picker("表示", selection: $cardSize) {
                    ForEach(CardSize.cards, id: \.self) { size in
                        Text(size.label).tag(size)
                    }
                    // カードの大中小とは並べ方が違うので、区切って下に置く
                    Divider()
                    Text(CardSize.list.label).tag(CardSize.list)
                }
                Toggle("検索欄", isOn: $showsSearch)
            }
            Section("記録の入力欄") {
                Picker("強度", selection: $intensity) {
                    ForEach(IntensityKind.allCases, id: \.self) { kind in
                        Text(kind.label).tag(kind)
                    }
                }
                Picker("セットの右", selection: $setTrailing) {
                    ForEach(SetTrailing.allCases, id: \.self) { item in
                        Text(item.label).tag(item)
                    }
                }
                Toggle("最後のセットからの経過時間", isOn: $showsElapsed)
            }
            Section {
                ForEach(HistoryColumn.allCases, id: \.self) { column in
                    Toggle(column.label, isOn: binding(column))
                        // 最後の 1 つは非表示にできない
                        .disabled(columns == [column])
                }
            } header: {
                Text("種目の履歴の表示項目")
            }
            Section("データ") {
                Button("データを書き出す (CSV)", action: export)
                NavigationLink("データを読み込む (CSV)") { CSVImportView() }
            }
        }
        .fileExporter(isPresented: $isExporting, document: document, contentType: .commaSeparatedText, defaultFilename: "workout-log") { result in
            if case .failure(let error) = result {
                print("CSV を書き出せない: \(error)")
            }
        }
    }

    private func binding(_ column: HistoryColumn) -> Binding<Bool> {
        Binding {
            columns.contains(column)
        } set: { isOn in
            if let columns = HistoryColumn.toggled(columns, column, isOn: isOn) {
                columnsRaw = HistoryColumn.encode(columns)
            }
        }
    }

    private struct AppearanceDot: View {
        let appearance: Appearance

        var body: some View {
            ZStack {
                Circle().fill(appearance == .dark ? Color.black : Color.white)
                if appearance == .system {
                    LowerRightHalf().fill(Color.black)
                }
            }
            .clipShape(Circle())
            .overlay { Circle().stroke(Color(.systemGray3), lineWidth: 1) }
            .frame(width: 22, height: 22)
            .accessibilityHidden(true)
        }
    }

    private struct LowerRightHalf: Shape {
        func path(in rect: CGRect) -> Path {
            Path { path in
                path.move(to: CGPoint(x: rect.maxX, y: rect.minY))
                path.addLine(to: CGPoint(x: rect.maxX, y: rect.maxY))
                path.addLine(to: CGPoint(x: rect.minX, y: rect.maxY))
                path.closeSubpath()
            }
        }
    }

    private func export() {
        do {
            document = CSVDocument(text: try database.reader.read(CSVExport.make))
            isExporting = true
        } catch {
            print("CSV を作れない: \(error)")
        }
    }
}
