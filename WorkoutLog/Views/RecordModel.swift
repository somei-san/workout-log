import Foundation
import GRDB
import Observation

/// 種目の記録の画面の状態と、行の保存と削除。画面に頼らずに単体テストで確かめられるよう、RecordView から分けている。
/// 打っている欄（FocusState）と画面を閉じることは画面の側で持ち、ここでは行の ID で受け取る
@MainActor @Observable
final class RecordModel {
    typealias SetRow = RecordView.SetRow

    enum LoadError: Error {
        case notFound
    }

    enum DeleteOutcome: Equatable {
        case deleted
        /// 最後のセットで、メモも無いので、消すと記録ごと消える。消さずに確認を出す
        case needsConfirmation
    }

    private(set) var exercise: Exercise?
    /// 保存した 1 回の記録。新しい記録では、最初のセットかメモができるまで nil
    private(set) var record: WorkoutRecord?
    /// 新しい記録で、最初のセットの前に選んだ日付と時刻
    private(set) var chosenAt: Date?
    private let openedAt: Date
    var rows: [SetRow] = []
    var memo = ""
    private(set) var previousSets: [WorkoutSet]?
    private(set) var sharesDay = false
    private(set) var isLoaded = false
    var isEditing = true
    /// 前日以前の記録。閲覧モードで開く
    private(set) var isPast = false
    /// 開いたときの今日。前日以前の記録かを、開いている間はこの日で決める
    private var openedDay: LocalDay?

    @ObservationIgnored private var database: AppDatabase?

    init(openedAt: Date = Clock.now()) {
        self.openedAt = openedAt
    }

    var performedAt: Date {
        record?.performedAt ?? chosenAt ?? openedAt
    }

    var previousText: String {
        guard let previousSets else { return "" }
        return previousSets.isEmpty ? "なし" : Format.sets(previousSets)
    }

    // MARK: - 読み込み

    private struct Loaded: Sendable {
        var exercise: Exercise
        var record: WorkoutRecord?
        var sets: [WorkoutSet]
    }

    /// 記録を読み込む。2 回目からは何もしない。記録か種目が無ければ LoadError.notFound を投げる
    func load(_ target: RecordView.Target, database: AppDatabase, today: LocalDay = .today()) async throws {
        guard !isLoaded else { return }
        isLoaded = true
        self.database = database
        let loaded = try await database.reader.read { db -> Loaded in
            switch target {
            case .existing(let recordId):
                guard let record = try WorkoutRecord.fetchOne(db, id: recordId),
                      let exercise = try Exercise.fetchOne(db, id: record.exerciseId)
                else { throw LoadError.notFound }
                return Loaded(exercise: exercise, record: record, sets: try record.fetchSets(db))
            case .new(let exerciseId):
                guard let exercise = try Exercise.fetchOne(db, id: exerciseId) else { throw LoadError.notFound }
                return Loaded(exercise: exercise, record: nil, sets: [])
            }
        }
        exercise = loaded.exercise
        record = loaded.record
        memo = loaded.record?.memo ?? ""
        openedDay = today
        isPast = loaded.record?.isPast(today: today) ?? false
        isEditing = !isPast
        rows = loaded.sets.map { set in
            SetRow(saved: set, weight: Format.weight(set.weight), reps: String(set.reps),
                   rpe: set.rpe.map(Format.weight) ?? "", rir: set.rir.map(String.init) ?? "")
        }
        await loadContext()
        // 予定の行は前回のセット数で決めるので、前回を読んでから並べる。前日以前の記録には並べない
        if !isPast {
            let planned = Self.plannedCount(initialRowCount: loaded.exercise.initialRowCount, previous: previousSets?.count ?? 0)
            rows += (rows.count..<max(rows.count, planned)).map { _ in SetRow() }
        }
    }

    /// その日にやる予定のセット数。種目に行の数を決めてあればその数、決めていなければ前回のセット数、前回も無ければ 1
    static func plannedCount(initialRowCount: Int, previous: Int) -> Int {
        initialRowCount > 0 ? initialRowCount : max(previous, 1)
    }

    /// 前回と、同じ日に別の記録があるか。日付と時刻を変えると変わるので、変えるたびに読み直す
    func loadContext() async {
        guard let database, let exerciseId = exercise?.id else { return }
        let current = record ?? WorkoutRecord(exerciseId: exerciseId, performedAt: performedAt)
        do {
            let (previous, shares) = try await database.reader.read { db in
                (try current.previous(db)?.fetchSets(db) ?? [], try current.sharesDay(db))
            }
            previousSets = previous
            sharesDay = shares
        } catch {
            print("前回を読めない: \(error)")
        }
    }

    // MARK: - 編集

    /// 空の行を足し、その行の ID を返す
    @discardableResult
    func addRow() -> UUID {
        let row = SetRow()
        rows.append(row)
        return row.id
    }

    /// いちばん下のセット（重さと回数を保存した行）の位置。セットが無ければ nil
    var lastSetIndex: Int? {
        rows.lastIndex { $0.saved != nil }
    }

    /// いちばん下のセット（重さと回数を保存した行）。同じセットを足すときに写す元
    var lastSet: WorkoutSet? {
        lastSetIndex.map { rows[$0] }?.saved
    }

    /// 次に打つ行の位置。いちばん下のセットのすぐ下の行で、無ければ nil。
    /// 行は上から順に埋めるので、打てる空の行はこの 1 行だけにする。空の行がセットの間に挟まらないようにするため
    var nextRowIndex: Int? {
        let i = (lastSetIndex ?? -1) + 1
        return i < rows.count ? i : nil
    }

    /// 予定の行か。次に打つ行より下の行で、薄く出して打てなくする
    func isPlanned(_ i: Int) -> Bool {
        nextRowIndex.map { i > $0 } ?? false
    }

    /// 次に打つ行に、重さか回数を打ち始めたか。打ち始めたら、境目の複製のボタンを消し、経過時間を脇に寄せる
    var isTypingNextRow: Bool {
        guard let i = nextRowIndex else { return false }
        return !rows[i].weight.isEmpty || !rows[i].reps.isEmpty
    }

    /// 行の次の行の ID。行が一番下なら、空の行を足してその ID を返す。「次へ」で 1 セットを打ち終えたときに移る先
    func rowAfter(_ rowId: UUID) -> UUID? {
        guard let i = index(of: rowId) else { return nil }
        return i + 1 < rows.count ? rows[i + 1].id : addRow()
    }

    /// 経過時間を測り始める時刻。いちばん下のセットの入力時刻で、出さないときは nil。
    /// 出さないのは、種目の設定でオフのとき、いちばん下のセットが無いか入力時刻を持たないとき、
    /// 画面を開いた日より前の日付の記録、1 時間以上経ったとき。
    /// 前日以前と 1 時間以上は、トレーニングはもう終わっていて、入れ忘れに気づく助けにならないため
    func elapsedStart(now: Date) -> Date? {
        // 記録の日付は今の値で見る。開いた後に日付を移した記録を、移した先の日付で扱うため。
        // 比べる相手は今日ではなく開いた日にする。開いている間に夜中の 0 時を過ぎても経過時間を消さず、1 時間の上限で区切るため
        guard let openedDay, record?.isPast(today: openedDay) != true,
              exercise?.showsElapsed == true, let start = lastSet?.createdAt,
              now.timeIntervalSince(start) < Self.elapsedLimit else { return nil }
        return start
    }

    static let elapsedLimit: TimeInterval = 60 * 60

    /// いちばん下のセットの重さと回数を写したセットを足す。写すセットが無ければ false を返す。
    /// RPE と RIR はセットごとに変わる値なので写さない。
    /// いちばん下のセットより後に、重さも回数も空の行があれば、新しく足さずにその行に入れる。
    /// 最初に並べた空の行が、足したセットの上に残らないようにするため
    @discardableResult
    func duplicateLastSet() -> Bool {
        guard let source = rows.lastIndex(where: { $0.saved != nil }), let set = rows[source].saved else { return false }
        let i: Int
        if let empty = rows[(source + 1)...].firstIndex(where: { $0.weight.isEmpty && $0.reps.isEmpty }) {
            i = empty
        } else {
            rows.append(SetRow())
            i = rows.count - 1
        }
        rows[i].weight = Format.weight(set.weight)
        rows[i].reps = String(set.reps)
        persist(i)
        return true
    }

    func index(of rowId: UUID) -> Int? {
        rows.firstIndex { $0.id == rowId }
    }

    /// 行の 1 つ上の行。同じ重さや回数でセットを続けるときに写す元
    func rowAbove(_ rowId: UUID) -> SetRow? {
        guard let i = index(of: rowId), i > 0 else { return nil }
        return rows[i - 1]
    }

    func value(_ rowId: UUID, _ keyPath: WritableKeyPath<SetRow, String>) -> String {
        index(of: rowId).map { rows[$0][keyPath: keyPath] } ?? ""
    }

    /// 欄の値を変えて保存する
    func setValue(_ rowId: UUID, _ keyPath: WritableKeyPath<SetRow, String>, _ value: String) {
        guard let i = index(of: rowId), rows[i][keyPath: keyPath] != value else { return }
        rows[i][keyPath: keyPath] = value
        persist(i)
    }

    /// 欄の値から入れられない文字を取り除いて保存する。
    /// 打った値が入った後に、画面の onChange から呼ぶ。Binding の set の中で取り除くと、
    /// 「1a00」と打った欄の表示が「1a00」のまま描き直されなかったため。
    func removeDisallowed(_ rowId: UUID, _ keyPath: WritableKeyPath<SetRow, String>, filter: (String) -> String) {
        guard let i = index(of: rowId) else { return }
        let filtered = filter(rows[i][keyPath: keyPath])
        guard filtered != rows[i][keyPath: keyPath] else { return }
        rows[i][keyPath: keyPath] = filtered
        persist(i)
    }

    /// 1 つ上の行の重さを写す。写す値が無ければ false を返す
    func copyWeightAbove(_ rowId: UUID) -> Bool {
        guard let i = index(of: rowId), let above = rowAbove(rowId)?.weightValue else { return false }
        rows[i].weight = Format.weight(above)
        persist(i)
        return true
    }

    /// 1 つ上の行の回数を写す。写す値が無ければ false を返す
    func copyRepsAbove(_ rowId: UUID) -> Bool {
        guard let i = index(of: rowId), let above = rowAbove(rowId)?.repsValue else { return false }
        rows[i].reps = String(above)
        persist(i)
        return true
    }

    /// 行を保存する。重さと回数がそろっていない行は保存しない。
    /// 新しい記録では、最初のセットを保存するときに、画面の上に出している日付と時刻で 1 回の記録も作る。
    /// 保存した時刻で作ると、開いてから日付が変わったときに、出していた日付と違う日の記録になるため
    private func persist(_ i: Int) {
        let row = rows[i]
        guard let database, let weight = row.weightValue, let reps = row.repsValue, let exerciseId = exercise?.id else { return }
        let record = record, memo = memo, performedAt = performedAt
        let rpe = row.rpeValue, rir = row.rirValue
        // 入力時刻を持たない前からのセットは、値を直しても空のままにする。直した時刻は入れた時刻ではないため
        let createdAt = row.saved == nil ? Clock.now() : row.saved?.createdAt
        do {
            let (savedRecord, savedSet) = try database.writer.write { db in
                var record = record ?? WorkoutRecord(exerciseId: exerciseId, performedAt: performedAt, memo: memo)
                if record.id == nil {
                    try record.insert(db)
                }
                var set = WorkoutSet(id: row.saved?.id, recordId: record.id!, position: i, weight: weight, reps: reps, rpe: rpe, rir: rir, createdAt: createdAt)
                try set.save(db)
                return (record, set)
            }
            self.record = savedRecord
            rows[i].saved = savedSet
        } catch {
            print("セットを保存できない: \(error)")
        }
    }

    /// 欄を離れたときに、先頭の 0 や末尾の「.」を外して、ふつうの数の形にする。値は変わらないので保存はしない
    func tidy(_ rowId: UUID) {
        guard let i = index(of: rowId) else { return }
        if let value = rows[i].weightValue, rows[i].weight != Format.weight(value) { rows[i].weight = Format.weight(value) }
        if let value = Int(rows[i].reps), rows[i].reps != String(value) { rows[i].reps = String(value) }
    }

    /// 保存したセットの重さか回数を消したまま行を離れたら、保存した値に戻す
    func restoreIfCleared(_ rowId: UUID) {
        // 空の行は保存しないので、消した値はデータベースに届かず、戻さないと表示とずれる
        guard let i = index(of: rowId), let saved = rows[i].saved, !rows[i].isFilled else { return }
        rows[i].weight = Format.weight(saved.weight)
        rows[i].reps = String(saved.reps)
    }

    /// メモが空か、空白だけか
    private var memoIsBlank: Bool {
        memo.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    /// メモを保存する。
    /// 新しい記録でセットがまだ無いときは、メモを書いた時点で、画面の上に出している日付と時刻で 1 回の記録を作る。
    /// 数値を入れずにメモだけ書いた記録が、画面を閉じると消えてしまわないようにするため。
    /// セットの無い記録でメモを空に戻したら、記録も消す。中身の無い記録を履歴に残さないため
    func saveMemo() {
        guard let database, let exerciseId = exercise?.id else { return }
        let hasSets = rows.contains { $0.saved != nil }
        do {
            if var record {
                if !hasSets, memoIsBlank {
                    _ = try database.writer.write { db in try record.delete(db) }
                    // 消した後に数値を入れたら、出していた日付と時刻のまま記録を作り直す
                    chosenAt = record.performedAt
                    self.record = nil
                    return
                }
                guard record.memo != memo else { return }
                record.memo = memo
                try database.writer.write { db in try record.update(db) }
                self.record = record
            } else {
                guard !memoIsBlank else { return }
                var record = WorkoutRecord(exerciseId: exerciseId, performedAt: performedAt, memo: memo)
                try database.writer.write { db in try record.insert(db) }
                self.record = record
            }
        } catch {
            print("メモを保存できない: \(error)")
        }
    }

    /// 行を消す。最後のセットでメモも無いときは記録ごと消えるので、消さずに needsConfirmation を返す。
    /// メモがあれば、最後のセットを消しても記録はメモだけの記録として残す。書いたメモまで消えないようにするため
    func deleteRow(_ rowId: UUID) -> DeleteOutcome? {
        guard let database, let i = index(of: rowId) else { return nil }
        if SetRow.deletesRecord(rows, at: i), memoIsBlank {
            return .needsConfirmation
        }
        var remaining = rows
        remaining.remove(at: i)
        let deleted = rows[i].saved
        let renumbered = SetRow.renumbered(remaining)
        do {
            try database.writer.write { db in
                if let deleted {
                    _ = try deleted.delete(db)
                }
                for set in renumbered {
                    try set.update(db)
                }
            }
            rows = remaining
            for set in renumbered {
                if let index = rows.firstIndex(where: { $0.saved?.id == set.id }) {
                    rows[index].saved = set
                }
            }
            return .deleted
        } catch {
            print("セットを消せない: \(error)")
            return nil
        }
    }

    /// 1 回の記録を消す。消せたら true を返す
    func deleteRecord() -> Bool {
        guard let database, let record else { return false }
        do {
            _ = try database.writer.write { db in try record.delete(db) }
            return true
        } catch {
            print("記録を消せない: \(error)")
            return false
        }
    }

    /// 日付と時刻を変える。新しい記録で最初のセットの前なら、選んだ値を覚えておき、最初のセットを保存するときに使う。
    /// 前回と同じ日の記録が変わるので、変えた後に loadContext で読み直す
    func changeDate(_ date: Date) {
        if let record = record?.moved(to: date) {
            guard let database else { return }
            do {
                try database.writer.write { db in try record.update(db) }
                self.record = record
            } catch {
                print("日付と時刻を変えられない: \(error)")
            }
        } else {
            chosenAt = date
        }
    }
}
