import Foundation
import GRDB

/// アプリのデータベース。開くときにマイグレーションを済ませる
struct AppDatabase: Sendable {
    let writer: any DatabaseWriter

    var reader: any DatabaseReader { writer }

    init(_ writer: any DatabaseWriter) throws {
        self.writer = writer
        try Self.migrator.migrate(writer)
    }

    // 実機に入るのは DEBUG ビルドで、実際の記録が入っている。記録を消さないため、
    // eraseDatabaseOnSchemaChange は使わない。実機で動かしたマイグレーションは書き換えず、新しく足す
    static var migrator: DatabaseMigrator {
        var migrator = DatabaseMigrator()
        migrator.registerMigration("v1") { db in
            try db.create(table: "exercise") { t in
                t.autoIncrementedPrimaryKey("id")
                t.column("name", .text).notNull()
                t.column("part", .text).notNull()
                t.column("isHidden", .boolean).notNull().defaults(to: false)
                t.column("initialRowCount", .integer).notNull().defaults(to: 0)
                    .check { $0 >= 0 && $0 <= 10 }
            }
            try db.create(table: "record") { t in
                t.autoIncrementedPrimaryKey("id")
                // index は下の (exerciseId, performedAt) で兼ねる
                t.belongsTo("exercise", onDelete: .cascade, indexed: false).notNull()
                t.column("performedAt", .datetime).notNull()
                t.column("utcOffset", .integer).notNull()
                t.column("memo", .text).notNull().defaults(to: "")
            }
            try db.create(index: "record_on_exerciseId_performedAt", on: "record", columns: ["exerciseId", "performedAt"])
            try db.create(table: "workoutSet") { t in
                t.autoIncrementedPrimaryKey("id")
                t.belongsTo("record", onDelete: .cascade).notNull()
                t.column("position", .integer).notNull()
                t.column("weight", .double).notNull()
                t.column("reps", .integer).notNull()
                t.column("rpe", .double)
                t.column("rir", .integer)
            }
        }
        migrator.registerMigration("v2") { db in
            // 前からあるセットは、いつ入れたか分からないので空のまま残す
            try db.alter(table: "workoutSet") { t in
                t.add(column: "createdAt", .datetime)
            }
            try db.alter(table: "exercise") { t in
                t.add(column: "showsElapsed", .boolean).notNull().defaults(to: true)
            }
        }
        migrator.registerMigration("v3") { db in
            // 種目ごとのカードの大きさ。種目ごとに選ぶのはやめた（#128）ので、今は読まない。
            // 列を消すとテーブルを作り直すことになるので、残しておく
            try db.alter(table: "exercise") { t in
                t.add(column: "cardSize", .text)
            }
        }
        migrator.registerMigration("v4") { db in
            // 規定の桁数を打ったら次の入力欄へ移る（#104）。初めはオフ
            try db.alter(table: "exercise") { t in
                t.add(column: "fixesWeightDigits", .boolean).notNull().defaults(to: false)
                t.add(column: "weightIntegerDigits", .integer).notNull().defaults(to: 3)
                t.add(column: "weightFractionDigits", .integer).notNull().defaults(to: 1)
                t.add(column: "fixesRepsDigits", .boolean).notNull().defaults(to: false)
                t.add(column: "repsDigits", .integer).notNull().defaults(to: 2)
            }
        }
        return migrator
    }
}

extension AppDatabase {
    static let shared = makeShared()

    private static func makeShared() -> AppDatabase {
        do {
            // UI テストは、起動のたびに空のデータベースから始める。UI テストの各回を同じ条件で始めるためと、
            // 実際の記録が入ったシミュレーターで回しても記録を書き換えないため
            if ProcessInfo.processInfo.arguments.contains("-uiTesting") {
                let database = try empty()
                try database.insertUITestingExercises()
                return database
            }
            let dir = try FileManager.default.url(for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil, create: true)
            return try AppDatabase(DatabasePool(path: dir.appendingPathComponent("db.sqlite").path))
        } catch {
            fatalError("データベースを開けない: \(error)")
        }
    }

    /// メモリ上の空のデータベース
    static func empty() throws -> AppDatabase {
        try AppDatabase(DatabaseQueue())
    }

    /// UI テストで、起動引数「-uiTestingExercises <名前:部位,…>」の種目を、渡した順に入れる（部位は Part の rawValue）。
    /// テストの準備のたびに画面の操作で種目を足すと、時間がかかるため
    private func insertUITestingExercises() throws {
        guard let list = UserDefaults.standard.string(forKey: "uiTestingExercises") else { return }
        try writer.write { db in
            for item in list.split(separator: ",") {
                let fields = item.split(separator: ":")
                guard fields.count == 2, let part = Part(rawValue: String(fields[1])) else {
                    fatalError("起動引数 uiTestingExercises の書き方が違う: \(item)")
                }
                var exercise = Exercise(name: String(fields[0]), part: part)
                try exercise.insert(db)
            }
        }
    }
}
