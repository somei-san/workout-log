import Testing
@testable import WorkoutLog

struct ExerciseSearchTests {
    @Test(arguments: [
        ("べんぷれ", "ベンチプレス"),
        ("ベンチ", "ベンチプレス"),
        ("ﾍﾞﾝﾁ", "ベンチプレス"),
        ("へんちふれす", "ベンチプレス"),
        ("らっとぷる", "ラットプルダウン"),
        ("らとぷる", "ラットプルダウン"),
        ("れっぐかーる", "レッグカール"),
        ("れっくかる", "レッグカール"),
        ("row", "D.Y. ROW (Hammer)"),
        ("ＲＯＷ", "D.Y. ROW (Hammer)"),
        ("dyrow", "D.Y. ROW (Hammer)"),
        ("iso べんち", "ISO-ベンチ (HAMMER)"),
        ("けんすい", "懸垂"),
        ("kensui", "懸垂"),
        ("benchi", "ベンチプレス"),
    ])
    func 雑に打っても当たる(query: String, name: String) {
        #expect(ExerciseSearch.matches(query, name: name))
    }

    @Test(arguments: [
        ("すくわっと", "ベンチプレス"),
        ("ぷれべん", "ベンチプレス"),
        ("かーる", "懸垂"),
    ])
    func 含まない文字や順の違う文字は当たらない(query: String, name: String) {
        #expect(!ExerciseSearch.matches(query, name: name))
    }

    @Test func 空や空白だけの検索はすべてに当たる() {
        #expect(ExerciseSearch.matches("", name: "ベンチプレス"))
        #expect(ExerciseSearch.matches("  ", name: "懸垂"))
    }
}

struct CardRowsTests {
    @Test func 同じ大きさは1行に入るだけ並べる() {
        #expect(CardRows.pack(Array(repeating: 4, count: 7)) == [0..<3, 3..<6, 6..<7])
        #expect(CardRows.pack(Array(repeating: 6, count: 3)) == [0..<2, 2..<3])
        #expect(CardRows.pack(Array(repeating: 3, count: 8)) == [0..<4, 4..<8])
    }

    @Test func 大きさが混ざると入らないカードを次の行に送る() {
        // 大(6)+中(4) の後に中(4)は入らない。小(3)+小(3)+大(6) はちょうど入る
        #expect(CardRows.pack([6, 4, 4, 3, 3, 6]) == [0..<2, 2..<5, 5..<6])
        #expect(CardRows.pack([3, 3, 6, 4]) == [0..<3, 3..<4])
    }

    @Test func カードが無ければ行も無い() {
        #expect(CardRows.pack([]).isEmpty)
    }
}
