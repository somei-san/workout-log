import SwiftUI

/// 種目の追加
struct ExerciseFormView: View {
    @Environment(\.appDatabase) private var database
    @Environment(\.dismiss) private var dismiss
    @State var exercise: Exercise

    private var trimmedName: String { exercise.name.trimmingCharacters(in: .whitespacesAndNewlines) }

    var body: some View {
        NavigationStack {
            Form {
                ExerciseFields(exercise: $exercise)
            }
            .navigationTitle("種目を追加")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("キャンセル", systemImage: "xmark") { dismiss() }
                }
                ConfirmToolbarItem("追加", isDisabled: trimmedName.isEmpty, action: save)
            }
        }
    }

    private func save() {
        var exercise = exercise
        exercise.name = trimmedName
        do {
            try database.writer.write { db in try exercise.save(db) }
            dismiss()
        } catch {
            print("種目を保存できない: \(error)")
        }
    }
}

/// 種目の名前、部位、最初に並べるセット数、経過時間を出すか、規定の桁数の欄。種目の追加と、設定の「この種目」のタブで使う
struct ExerciseFields: View {
    @Binding var exercise: Exercise
    @Environment(\.colorScheme) private var colorScheme
    @Environment(\.accessibilityReduceMotion) private var reduceMotion

    private var motion: Animation { Motion.animation(reduceMotion: reduceMotion) }
    @AppStorage(SettingsKey.partOrder) private var partOrder = ""

    var body: some View {
        Section("名前") {
            TextField("例: ベンチプレス", text: $exercise.name)
                .cursorHiddenInUITests()
        }
        Section("部位") {
            LazyVGrid(columns: [GridItem(.flexible()), GridItem(.flexible())], spacing: 8) {
                ForEach(PartOrder.decode(partOrder), id: \.self) { part in
                    let isSelected = exercise.part == part
                    Button {
                        exercise.part = part
                    } label: {
                        HStack(spacing: 8) {
                            // 横に部位の名前を出すので、アイコンの名前は読み上げない
                            PartIcon(part: part)
                                .accessibilityHidden(true)
                            Text(part.label)
                                .fontWeight(isSelected ? .bold : .regular)
                            Spacer(minLength: 0)
                            if isSelected {
                                // 選んでいることは、ボタンに付けた選択中の状態（accessibilityAddTraits）で読み上げる
                                Image(systemName: "checkmark")
                                    .fontWeight(.bold)
                                    .foregroundStyle(part.color)
                                    .accessibilityHidden(true)
                            }
                        }
                        .padding(.horizontal, 12)
                        .frame(minHeight: 52)
                        // ダークでは背景が暗く、薄い色が沈むので、部位のアイコンの丸と同じく地を濃くする
                        .background(isSelected ? AnyShapeStyle(part.color.opacity(colorScheme == .dark ? 0.28 : 0.16))
                                               : AnyShapeStyle(Color(.secondarySystemBackground)),
                                    in: .rect(cornerRadius: 10))
                        .overlay {
                            if isSelected {
                                RoundedRectangle(cornerRadius: 10).stroke(part.color, lineWidth: 2)
                            }
                        }
                    }
                    .buttonStyle(.plain)
                    .accessibilityAddTraits(exercise.part == part ? .isSelected : [])
                }
            }
        }
        Section("最初に並べるセット数") {
            // 0（決めていない）は 1 行並べるので、1 と見せる
            Stepper("空の行の数  \(max(exercise.initialRowCount, 1))",
                    value: Binding(get: { max(exercise.initialRowCount, 1) }, set: { exercise.initialRowCount = $0 }),
                    in: 1...10)
        }
        Section {
            Toggle("最後のセットからの経過時間", isOn: $exercise.showsElapsed)
        } footer: {
            Text("アプリ全体の設定でもオンのときだけ出す")
        }
        // オンにした欄の下に、枠の見本と桁数を出す。スイッチ 1 つの行だけで済むよう、オフのときは隠す
        Section {
            Toggle("重さ", isOn: $exercise.fixesWeightDigits.animation(motion))
            if exercise.fixesWeightDigits {
                DigitSlots(integer: exercise.weightIntegerDigits, fraction: exercise.weightFractionDigits, unit: "kg",
                           example: NumberInput.weightExample(integer: exercise.weightIntegerDigits, fraction: exercise.weightFractionDigits))
                Stepper("整数  \(exercise.weightIntegerDigits) 桁", value: $exercise.weightIntegerDigits.animation(motion), in: 1...NumberInput.Limit.weight.integer)
                Stepper("小数  \(exercise.weightFractionDigits == 0 ? "なし" : "\(exercise.weightFractionDigits) 桁")",
                        value: $exercise.weightFractionDigits.animation(motion), in: 0...2)
            }
            Toggle("回数", isOn: $exercise.fixesRepsDigits.animation(motion))
            if exercise.fixesRepsDigits {
                // 回数は最大 2 桁（#140）。前に 3 桁にしていた種目も 2 桁として見せる
                let repsDigits = min(exercise.repsDigits, NumberInput.Limit.reps)
                DigitSlots(integer: repsDigits, fraction: 0, unit: "回", example: NumberInput.repsExample(digits: repsDigits))
                Stepper("桁数  \(repsDigits) 桁",
                        value: Binding(get: { min(exercise.repsDigits, NumberInput.Limit.reps) }, set: { exercise.repsDigits = $0 }).animation(motion),
                        in: 1...NumberInput.Limit.reps)
            }
        } header: {
            Text("規定の桁数で次の入力欄へ")
        } footer: {
            Text("枠が埋まったら次の入力欄へ移る。重さは、整数の枠を打ち切ると「.」が自動で入る")
        }
    }
}

/// 規定の桁数で打つときの枠の見本（「□□□.□ kg」）と、打つ例。枠が埋まったら次の欄へ移ることを、形で伝える。
/// 枠は細い灰色の線にして控えめにする。小数部の枠は破線にして、整数部と分ける
private struct DigitSlots: View {
    let integer: Int
    let fraction: Int
    let unit: String
    let example: (typed: String, value: String)
    @ScaledMetric(relativeTo: .body) private var width: CGFloat = 20
    @ScaledMetric(relativeTo: .body) private var height: CGFloat = 26

    var body: some View {
        VStack(spacing: 4) {
            HStack(alignment: .lastTextBaseline, spacing: 3) {
                ForEach(0..<integer, id: \.self) { _ in slot(dashed: false) }
                if fraction > 0 {
                    Text(".").foregroundStyle(.secondary)
                    ForEach(0..<fraction, id: \.self) { _ in slot(dashed: true) }
                }
                Text(unit).font(.caption).foregroundStyle(.secondary).padding(.leading, 2)
            }
            Text("\(example.typed) と打つと \(example.value)\(unit)")
                .font(.caption)
                .foregroundStyle(.secondary)
                .monospacedDigit()
        }
        .frame(maxWidth: .infinity)
        .padding(.vertical, 4)
        // 中央に寄せた中身の左端に合わせず、下の区切り線をほかの行と同じ左端から引く
        .alignmentGuide(.listRowSeparatorLeading) { _ in 0 }
        .accessibilityElement(children: .ignore)
        .accessibilityLabel("例: \(example.typed) と打つと \(example.value)\(unit)")
    }

    private func slot(dashed: Bool) -> some View {
        RoundedRectangle(cornerRadius: 5)
            .stroke(Color(uiColor: .tertiaryLabel), style: StrokeStyle(lineWidth: 1, dash: dashed ? [3, 2] : []))
            .frame(width: width, height: height)
    }
}
