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

/// 種目の名前、部位、最初に並べるセット数、次の欄へ移る桁数、経過時間を出すかの欄。種目の追加と、設定の「この種目」のタブで使う
struct ExerciseFields: View {
    @Binding var exercise: Exercise
    @Environment(\.colorScheme) private var colorScheme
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
            Stepper("空の行の数  \(exercise.initialRowCount)", value: $exercise.initialRowCount, in: 0...10)
        }
        Section {
            Picker("重さ", selection: $exercise.weightDigits) {
                Text("オフ").tag(0)
                ForEach(1...4, id: \.self) { Text("\($0) 桁").tag($0) }
            }
            Picker("回数", selection: $exercise.repsDigits) {
                Text("オフ").tag(0)
                ForEach(1...3, id: \.self) { Text("\($0) 桁").tag($0) }
            }
        } header: {
            Text("この桁数を打ったら次の欄へ")
        } footer: {
            Text("「.」は数えない。桁数に届かない数は「次へ」で移る")
        }
        Section {
            Toggle("最後のセットからの経過時間", isOn: $exercise.showsElapsed)
        } footer: {
            Text("アプリ全体の設定でもオンのときだけ出す")
        }
    }
}
