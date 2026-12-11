import SnapshotTesting
import XCTest

/// 各画面の見た目を、基準の画像（WorkoutLogUITests/__Snapshots__）と比べる。このクラスはライト・標準の文字サイズで撮り、
/// ダークと大きい文字サイズは、このクラスを継承したクラスで撮る。撮るシミュレーターは scripts/vrt-simulator.sh で用意する
@MainActor
class SnapshotTests: XCTestCase {
    class var isDark: Bool { false }
    class var isLargeText: Bool { false }
    /// 全部の画面を撮るか。UI テストの時間を減らすため、全部の画面を撮るのはライト・標準とダーク・XXXL にとどめる。
    /// ダーク・XXXL は、ダークの色と XXXL の文字の大きさの両方を写す。ダーク・標準とライト・XXXL では、
    /// 部品が多くて崩れやすいホームと記録の画面だけを撮る
    // setUpWithError は main actor の外で呼ばれるので、そこから読めるよう nonisolated にする
    nonisolated class var coversAllScreens: Bool { true }

    let app = XCUIApplication()

    override func setUpWithError() throws {
        continueAfterFailure = true
        // name は「-[WorkoutLogUITests.DarkSnapshotTests testHome]」の形
        let screensForAllConditions = ["testHome", "testRecord"]
        if !Self.coversAllScreens, !screensForAllConditions.contains(where: { name.hasSuffix(" \($0)]") }) {
            throw XCTSkip("この条件では、ホームと記録の画面だけを撮る")
        }
    }

    /// 空のデータベースと空の設定で、撮る条件をそろえて起動する。arguments は、設定の値を起動引数で渡すときに使う。
    /// exercises の種目は、起動したときから入れておく
    private func launch(_ arguments: [String] = [], exercises: [(name: String, part: String)] = []) {
        app.launchArguments = arguments + XCUIApplication.exerciseArguments(exercises) + [
            "-uiTesting",
            // 日付のシートのカレンダーは本当の今日に印を付けるので、テストを回す月と重ならない月の日にする
            "-uiTestingNow", "2026-01-15T01:00:00Z",
            "-AppleLanguages", "(ja)",
            "-AppleLocale", "ja_JP",
            "-uiTestingDark", Self.isDark ? "YES" : "NO",
        ] + (Self.isLargeText ? ["-UIPreferredContentSizeCategoryName", "UICTContentSizeCategoryXXXL"] : [])
        // 手元と CI でタイムゾーンが違っても、同じ日付と時刻を出す
        app.launchEnvironment["TZ"] = "Asia/Tokyo"
        app.launchQuietly()
    }

    /// 今の画面を撮って、基準の画像と比べる。画像の名前の先頭に、撮った条件を付ける
    private func snapshot(_ name: String, file: StaticString = #filePath, testName: String = #function, line: UInt = #line) {
        // 画面の切り替えやキーパッドが出るアニメーションの途中で撮らないよう、画面が変わらなくなるまで待つ。
        // 変わり続ける画面でも先へ進めるよう、待つ回数に上限を置く
        var screen = XCUIScreen.main.screenshot().pngRepresentation
        for _ in 0..<10 {
            usleep(500_000)
            let next = XCUIScreen.main.screenshot().pngRepresentation
            if next == screen { break }
            screen = next
        }
        let condition = "\(Self.isDark ? "dark" : "light")-\(Self.isLargeText ? "large" : "standard")"
        // 打った数字の色のような小さな部品の色の変化も落とす。キーパッドのガラス越しにぼかして見える部分は、
        // 起動によって 100 画素あまりの色がわずかに変わるので、違う画素が 0.01% 未満なら通す
        let strategy = Snapshotting<UIImage, UIImage>.image(precision: 0.9999, perceptualPrecision: 0.98)
        // キーパッドの部分が一時的に違って写ることがある。一致しなければ 10 回まで撮り直し、どれも一致しないときだけ落とす
        for _ in 0..<10 {
            let failure = verifySnapshot(
                of: hidingStatusBar(screen), as: strategy, named: "\(condition)-\(name)", record: .never,
                file: file, testName: testName, line: line
            )
            if failure == nil { return }
            usleep(500_000)
            screen = XCUIScreen.main.screenshot().pngRepresentation
        }
        assertSnapshot(
            of: hidingStatusBar(screen), as: strategy, named: "\(condition)-\(name)",
            file: file, testName: testName, line: line
        )
    }

    /// 画面の画像のステータスバーの部分を塗りつぶして返す。
    /// ステータスバーの時刻は、表示を固定しても、手元と CI で画素が違うため
    private func hidingStatusBar(_ png: Data) -> UIImage {
        let image = UIImage(data: png)!
        let pointsToPixels = image.size.width / UIScreen.main.bounds.width
        let format = UIGraphicsImageRendererFormat()
        format.scale = image.scale
        return UIGraphicsImageRenderer(size: image.size, format: format).image { context in
            image.draw(at: .zero)
            UIColor.gray.setFill()
            // 時刻と電池の下の端までにとどめる。これより下には、記録の画面のタイトルがかかる
            context.fill(CGRect(x: 0, y: 0, width: image.size.width, height: 44 * pointsToPixels))
        }
    }

    private func button(_ label: String) -> XCUIElement {
        app.buttons.matching(NSPredicate(format: "label BEGINSWITH %@", label)).firstMatch
    }

    private func back() {
        app.buttons["BackButton"].firstMatch.tap()
    }

    /// 1 つずつ打ち、キーパッドが出た状態で終える。キーパッドが出なければ false を返す。
    /// 数字以外の文字を打つと、欄からフォーカスが外れてキーパッドが閉じることがあるため、閉じていれば欄を押し直す
    private func typeEach(_ texts: [String], into field: XCUIElement) -> Bool {
        for (i, text) in texts.enumerated() {
            // 2 つ目からは、キーパッドが出ていれば押し直さずに打つ
            if i > 0, app.keyboards.firstMatch.exists {
                field.typeText(text)
                continue
            }
            tapEnd(of: field)
            guard app.keyboards.firstMatch.waitToAppear(timeout: 5) else { return false }
            field.typeText(text)
        }
        // waitToAppear にせず、waitForExistence が最初に確かめるまでの 1 秒をおく。閉じる途中のキーパッドを、出ているものとして扱わないため
        if app.keyboards.firstMatch.waitForExistence(timeout: 2) { return true }
        tapEnd(of: field)
        return app.keyboards.firstMatch.waitToAppear(timeout: 5)
    }

    /// 欄の右端を押す。数字の欄は右に寄せて出すので、真ん中を押すと、打った数字の前にカーソルが置かれる
    private func tapEnd(of field: XCUIElement) {
        field.coordinate(withNormalizedOffset: CGVector(dx: 0.95, dy: 0.5)).tap()
    }

    func testHome() throws {
        launch()
        snapshot("1-empty")

        app.addExercise("ベンチプレス", part: "胸")
        app.addExercise("スクワット", part: "足")
        snapshot("2-exercises")

        app.card("ベンチプレス").tap()
        app.buttons["新しい記録"].tap()
        try app.addSet(weight: "100", reps: "5")
        // 戻る途中でもう一度戻ると、ホームの上のボタンがぼやけたままになることがある。種目の履歴が出てから戻る。
        // 「新しい記録」は戻る途中にも画面にあるので、waitToAppear にせず、waitForExistence が最初に確かめるまでの 1 秒をおく
        back()
        guard app.buttons["新しい記録"].waitForExistence(timeout: 5) else { return XCTFail("種目の履歴に戻らない") }
        back()
        guard app.buttons["部位"].waitToAppear(timeout: 5) else { return XCTFail("ホームに戻らない") }
        snapshot("3-recorded")
    }

    func testHomeByPart() {
        // 「部位」を押して切り替えると、切り替えの文字と枠の描き方が起動のたびに少し変わり、
        // 基準の画像と一致しないことがある。押さずに、部位の見方を保存した設定として渡して起動する
        launch(["-home.mode", "part"], exercises: [("ベンチプレス", "chest"), ("スクワット", "leg")])
        XCTAssertTrue(app.staticTexts["胸"].waitToAppear(timeout: 5), "部位ごとの見方で開かない")
        snapshot("1-by-part")
    }

    /// 種目一覧の表示のうち、カードの大と小とリスト。表示は保存した設定として起動引数で渡す（カードの中は testHome で撮る）
    func testHomeCardSizes() {
        let exercises = [("ブルガリアンスクワット", "leg"), ("ベンチプレス", "chest"), ("懸垂", "back"),
                         ("サイドレイズ", "shoulder"), ("アームカール", "arm")]
        launch(["-home.cardSize", "large"], exercises: exercises)
        XCTAssertTrue(app.card("ベンチプレス").waitToAppear(timeout: 5), "種目のカードが出ない")
        snapshot("1-large")

        app.terminate()
        launch(["-home.cardSize", "small"], exercises: exercises)
        XCTAssertTrue(app.card("ベンチプレス").waitToAppear(timeout: 5), "種目のカードが出ない")
        snapshot("2-small")

        app.terminate()
        launch(["-home.cardSize", "list"], exercises: exercises)
        XCTAssertTrue(app.card("ベンチプレス").waitToAppear(timeout: 5), "種目の行が出ない")
        snapshot("3-list")
    }

    /// 種目を足す画面と設定の画面を、1 回の起動で続けて撮る。種目を足す画面はキャンセルで閉じ、データベースを空のまま設定に移る。
    /// 画面を順に進めるので、途中で XCTFail で返るか throw すると、後の画面は撮らない
    func testExerciseFormAndSettings() {
        launch()
        app.buttons["種目を追加"].tap()
        XCTAssertTrue(app.buttons["追加"].waitToAppear(timeout: 5))
        snapshot("1-exercise-form-empty")

        let name = app.textFields["例: ベンチプレス"]
        app.type("ベンチプレス", into: name)
        // 打った直後は、欄の値に一部の文字しか入っていないことがある。
        // CI では値を 1 回確かめるのに数秒かかることがあるので、何回か確かめ直せる上限にする
        let filled = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "ベンチプレス"), object: name)
        // XCTWaiter は最初に確かめるまでに 1 秒かかるので、先に一度確かめる
        guard name.value as? String == "ベンチプレス" || XCTWaiter.wait(for: [filled], timeout: 15) == .completed else {
            return XCTFail("名前の欄に入力できない: \(String(describing: name.value))")
        }
        button("胸").tap()
        snapshot("2-exercise-form-filled")

        button("キャンセル").tap()
        guard app.buttons["追加"].waitToDisappear(timeout: 5) else { return XCTFail("キャンセルで種目を足す画面が閉じない") }
        button("設定").tap()
        XCTAssertTrue(app.buttons["閉じる"].waitToAppear(timeout: 5), "設定のシートが出ない")
        snapshot("3-settings")

        // 「データを読み込む」が画面の下の外にあると、押せないことがある。押せる位置に来るまで送る。
        // 送る回数に上限を置くのは、送っても押せる位置に来ないときに、送り続けずに押して落とすため
        let csvImport = button("データを読み込む")
        for _ in 0..<3 where !csvImport.isHittable {
            app.swipeUp()
        }
        // CI では、移った先の画面の行が押された色のまま写ることがあった。送った勢いで一覧が動いている間に
        // 押したためとみて、「データを読み込む」の位置が止まるまで待ってから押す
        var frame = csvImport.frame
        for _ in 0..<10 {
            usleep(300_000)
            if csvImport.frame == frame { break }
            frame = csvImport.frame
        }
        csvImport.tap()
        XCTAssertTrue(app.navigationBars["CSV の読み込み"].waitToAppear(timeout: 5), "CSV の読み込みの画面に移らない")
        snapshot("4-csv-import")

        // 一番下まで送る。文字が大きいと画面が長いので、下に着いた後も余分に送る
        for _ in 0..<6 { app.swipeUp() }
        XCTAssertTrue(app.buttons["ファイルを選んで読み込む"].isHittable, "CSV の読み込みの画面の下まで送れない")
        snapshot("5-csv-import-bottom")
    }

    func testRecord() throws {
        // 種目は画面の操作で足す。起動引数で入れると、文字のキーボードを一度も出さずにキーパッドを開くことになり、
        // キーパッドの数字の書体が基準の画像と違って写った
        launch()
        app.addExercise("ベンチプレス", part: "胸")
        app.card("ベンチプレス").tap()
        app.buttons["新しい記録"].tap()
        XCTAssertTrue(app.buttons["セットを追加"].waitToAppear(timeout: 5))
        snapshot("1-new")

        // 新しい記録は、予定の行を 1 行並べて開く。その行の重さの欄を押す
        let fields = app.textFields.matching(identifier: "重さと回数")
        XCTAssertTrue(fields.element(boundBy: 1).waitToAppear(timeout: 5))
        let weight = fields.element(boundBy: 0), reps = fields.element(boundBy: 1)
        weight.tap()
        // 押した行の重さの欄に、カーソルが移ってキーパッドが出る
        guard app.keyboards.firstMatch.waitToAppear(timeout: 10) else { return XCTFail("キーパッドが出ない") }
        snapshot("2-keypad")

        // 数字以外の文字も打つ
        guard typeEach(["1", "a", "02.5"], into: weight) else { return XCTFail("キーパッドが出ない") }
        guard weight.value as? String == "102.5" else { return XCTFail("重さの欄が 102.5 にならない: \(String(describing: weight.value))") }
        snapshot("3-typing-weight")

        guard typeEach(["5", "x"], into: reps) else { return XCTFail("キーパッドが出ない") }
        guard reps.value as? String == "5" else { return XCTFail("回数の欄が 5 にならない: \(String(describing: reps.value))") }
        snapshot("4-typing-reps")

        try app.closeKeyboard()
        snapshot("6-one-set")

        // 2 行目の重さの欄では、写すボタンに 1 行目の重さが出る
        app.buttons["セットを追加"].tap()
        let copy = button("前回と同じ")
        guard copy.waitToAppear(timeout: 10), copy.label.contains("102.5") else { return XCTFail("2 行目で写すボタンに「102.5」が出ない") }
        snapshot("7-copy-above")

        try app.closeKeyboard()
        app.buttons["同じセットを追加"].tap()
        // 「セットを追加」で 2 行目の空の行はもうあるので、行の数ではなく、2 行目に 1 行目の値が入ったかで確かめる
        let copied = XCTNSPredicateExpectation(predicate: NSPredicate(format: "value == %@", "102.5"), object: fields.element(boundBy: 2))
        guard XCTWaiter().wait(for: [copied], timeout: 5) == .completed else { return XCTFail("「同じセットを追加」で 2 行目に 1 行目の値が入らない") }
        snapshot("8-two-sets")
    }

    /// 種目の履歴・記録の日付のシート・分析の画面・種目の履歴から開いた設定を、1 回の起動で続けて撮る。
    /// 画面を順に進めるので、途中で XCTFail で返るか throw すると、後の画面は撮らない
    func testHistoryAndAnalysis() throws {
        launch(exercises: [("ベンチプレス", "chest")])
        app.card("ベンチプレス").tap()
        XCTAssertTrue(app.buttons["新しい記録"].waitToAppear(timeout: 5))
        snapshot("1-history-empty")

        app.buttons["新しい記録"].tap()
        // 日付を押しても日付のシートが出ないことがあるので、出るまで押し直す
        let datePicker = app.datePickers.firstMatch
        for _ in 0..<3 {
            app.buttons.matching(NSPredicate(format: "label ENDSWITH %@", "▾")).firstMatch.tap()
            if datePicker.waitToAppear(timeout: 5) { break }
        }
        guard datePicker.exists else { return XCTFail("日付のシートが出ない") }
        snapshot("2-date-sheet")

        button("キャンセル").tap()
        guard datePicker.waitToDisappear(timeout: 5) else { return XCTFail("キャンセルで日付のシートが閉じない") }
        try app.addSet(weight: "102.5", reps: "5")
        try app.addSet(weight: "102.5", reps: "5")
        back()
        // ボリューム / 推定 1RM / 最大重量。ボリュームは整数で出す
        XCTAssertTrue(app.staticTexts["1025 / 115.3 / 102.5"].waitToAppear(timeout: 5), "履歴のボリュームが整数で出ていない")
        snapshot("3-history")

        button("この種目の分析").tap()
        snapshot("4-analysis")

        // 種目の履歴の歯車は、設定を「この種目」を選んで開く
        back()
        button("設定").tap()
        guard app.buttons["閉じる"].waitToAppear(timeout: 5) else { return XCTFail("設定のシートが出ない") }
        snapshot("5-settings-exercise")

        app.buttons["アプリ全体"].tap()
        guard app.staticTexts["外観"].waitToAppear(timeout: 5) else { return XCTFail("「アプリ全体」に切り替わらない") }
        snapshot("6-settings-app")
    }

    /// ホームの並べ替えのメニュー・種目の長押しのメニュー・種目の削除の画面を、1 回の起動で続けて撮る。
    /// 画面を順に進めるので、途中で XCTFail で返ると、後の画面は撮らない
    func testHomeMenusAndExerciseDelete() {
        launch(exercises: [("ベンチプレス", "chest"), ("スクワット", "leg")])
        button("並べ替え").tap()
        guard button("経過日数：降順").waitToAppear(timeout: 5) else { return XCTFail("並べ替えのメニューが出ない") }
        snapshot("1-sort-menu")

        // 今の並べ方を選び直して閉じる。文字が大きいと、メニューが画面の下の方まで覆う
        button("経過日数：降順").tap()
        guard button("経過日数：降順").waitToDisappear(timeout: 5) else { return XCTFail("並べ替えのメニューが閉じない") }
        app.card("ベンチプレス").press(forDuration: 1.5)
        // 「種目の設定」は種目の履歴の画面にもあるので、長押しのメニューにだけある「非表示」で確かめる
        guard button("非表示").waitToAppear(timeout: 5) else { return XCTFail("長押しのメニューが出ない") }
        snapshot("2-context-menu")

        button("削除").tap()
        guard app.navigationBars["種目を削除"].waitToAppear(timeout: 5) else { return XCTFail("種目の削除の画面が出ない") }
        snapshot("3-exercise-delete")
    }

    /// 前日以前の記録の閲覧モードと編集モード・種目の履歴で 1 回の記録を消す確認を、1 回の起動で続けて撮る。
    /// 画面を順に進めるので、途中で XCTFail で返るか throw すると、後の画面は撮らない
    func testPastRecordAndRecordDelete() throws {
        launch(exercises: [("ベンチプレス", "chest")])
        app.card("ベンチプレス").tap()
        app.buttons["新しい記録"].tap()
        XCTAssertTrue(app.buttons["セットを追加"].waitToAppear(timeout: 5))
        try app.addSet(weight: "100", reps: "5")
        // 回数は 2 桁にする。閲覧モードで折り返さずに 1 行で出ることを撮るため
        try app.addSet(weight: "100", reps: "10")
        // RPE を入れる。閲覧モードで、回数の桁によらず RPE が縦にそろうことを撮るため
        let intensities = app.textFields.matching(identifier: "強度")
        for (i, rpe) in ["8", "9.5"].enumerated() {
            app.type(rpe, into: intensities.element(boundBy: i))
        }
        try app.closeKeyboard()

        // 日付を前の月の 15 日にする。起動引数で今日を決めているので、撮る記録の日付は毎回同じになる
        app.buttons.matching(NSPredicate(format: "label ENDSWITH %@", "▾")).firstMatch.tap()
        let picker = app.datePickers.firstMatch
        guard picker.waitToAppear(timeout: 5) else { return XCTFail("日付のシートが出ない") }
        picker.buttons["DatePicker.PreviousMonth"].tap()
        // 日のボタンの読み上げの名前は、アプリの言語を日本語にしても「Monday, December 15」の形で付く
        let day = picker.buttons.matching(NSPredicate(format: "label ENDSWITH %@", " 15")).firstMatch
        guard day.waitToAppear(timeout: 5) else { return XCTFail("前の月の 15 日が無い") }
        day.tap()
        button("完了").tap()
        guard picker.waitToDisappear(timeout: 5) else { return XCTFail("完了で日付のシートが閉じない") }

        back()
        // ボリューム・推定 1RM・最大重量の行
        let summary = app.staticTexts.matching(NSPredicate(format: "label BEGINSWITH %@", "1500 ")).firstMatch
        guard summary.waitToAppear(timeout: 5) else { return XCTFail("種目の履歴に記録が出ない") }
        summary.tap()
        guard app.buttons["編集"].waitToAppear(timeout: 5) else { return XCTFail("前日以前の記録が閲覧モードで開かない") }
        snapshot("1-view-mode")

        app.buttons["編集"].tap()
        guard app.buttons["セットを追加"].waitToAppear(timeout: 5) else { return XCTFail("編集モードに切り替わらない") }
        snapshot("2-edit-mode")

        app.buttons["完了"].tap()
        guard app.buttons["編集"].waitToAppear(timeout: 5) else { return XCTFail("閲覧モードに戻らない") }
        back()
        guard summary.waitToAppear(timeout: 5) else { return XCTFail("種目の履歴に戻らない") }
        app.swipeToDelete(summary)
        guard app.buttons["記録を削除"].waitToAppear(timeout: 5) else { return XCTFail("記録を消す確認が出ない") }
        snapshot("3-record-delete")
    }
}

final class DarkSnapshotTests: SnapshotTests {
    override class var isDark: Bool { true }
    nonisolated override class var coversAllScreens: Bool { false }
}

/// 大きい文字サイズは、アクセシビリティの設定を使わずに選べる中で一番大きいもの（XXXL）にする
final class LargeTextSnapshotTests: SnapshotTests {
    override class var isLargeText: Bool { true }
    nonisolated override class var coversAllScreens: Bool { false }
}

final class DarkLargeTextSnapshotTests: SnapshotTests {
    override class var isDark: Bool { true }
    override class var isLargeText: Bool { true }
}
