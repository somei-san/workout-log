import XCTest

/// ホームの種目の一覧は、カードの無い空いたところに指を置いても、カードの上と同じようにスクロールする
@MainActor
final class HomeScrollTests: XCTestCase {
    let app = XCUIApplication()

    /// 画面に収まらないだけの種目。部位ごとに分けても、どの見方でも 200pt 以上スクロールできる数にする
    private static let exercises: [(name: String, part: String)] = {
        let parts = ["chest", "back", "shoulder", "arm", "leg", "abs", "other"]
        return (1...121).map { ("種目\($0)", parts[$0 % parts.count]) }
    }()

    private func launch(mode: String) {
        app.launchArguments = ["-home.mode", mode, "-uiTesting", "-AppleLanguages", "(ja)", "-AppleLocale", "ja_JP"]
            + XCUIApplication.exerciseArguments(Self.exercises)
        app.launchQuietly()
    }

    /// start から上へ指をすべらせ、cardが上へ動いたかを確かめる
    private func assertScrolls(from start: XCUICoordinate, watching card: XCUIElement, _ message: String) {
        let before = card.frame.minY
        start.press(forDuration: 0.05, thenDragTo: start.withOffset(CGVector(dx: 0, dy: -200)), withVelocity: .slow, thenHoldForDuration: 0.3)
        XCTAssertLessThan(card.frame.minY, before - 50, message)
    }

    func testScrollFromBesidePartName() {
        launch(mode: "part")
        let chest = app.staticTexts["胸"]
        XCTAssertTrue(chest.waitToAppear(timeout: 5), "部位ごとの見方で開かない")
        // 部位の名前の右の、何も無いところ
        let start = app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: app.frame.width * 0.85, dy: chest.frame.midY))
        assertScrolls(from: start, watching: app.staticTexts["肩"], "部位の名前の右の空いたところからスクロールできない")
    }

    /// 部位の名前の上からもスクロールできる
    func testScrollFromPartName() {
        launch(mode: "part")
        let chest = app.staticTexts["胸"]
        XCTAssertTrue(chest.waitToAppear(timeout: 5), "部位ごとの見方で開かない")
        assertScrolls(from: chest.coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5)), watching: app.staticTexts["肩"], "部位の名前の上からスクロールできない")
    }

    /// 比べるため。カードの上からはスクロールできる
    func testScrollFromCard() {
        launch(mode: "all")
        let card = app.card("種目1")
        XCTAssertTrue(card.waitToAppear(timeout: 5))
        let start = app.card("種目10").coordinate(withNormalizedOffset: CGVector(dx: 0.5, dy: 0.5))
        assertScrolls(from: start, watching: card, "カードの上からスクロールできない")
    }

    func testScrollFromGapBetweenCards() {
        launch(mode: "all")
        let card = app.card("種目1")
        XCTAssertTrue(card.waitToAppear(timeout: 5))
        // カードとカードの間のすき間
        let start = app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: card.frame.maxX + 3, dy: card.frame.midY + 120))
        assertScrolls(from: start, watching: card, "カードの間のすき間からスクロールできない")
    }

    func testScrollFromBelowCards() {
        launch(mode: "all")
        let card = app.card("種目1")
        XCTAssertTrue(card.waitToAppear(timeout: 5))
        // いちばん下までスクロールして、最後のカードの右と下の空いたところ
        for _ in 0..<12 { app.swipeUp() }
        let last = app.card("種目121")
        XCTAssertTrue(last.waitToAppear(timeout: 3))
        let besideLast = app.coordinate(withNormalizedOffset: .zero)
            .withOffset(CGVector(dx: app.frame.width * 0.85, dy: last.frame.midY))
        let before = last.frame.minY
        besideLast.press(forDuration: 0.05, thenDragTo: besideLast.withOffset(CGVector(dx: 0, dy: 250)), withVelocity: .slow, thenHoldForDuration: 0.3)
        XCTAssertGreaterThan(last.frame.minY, before + 50, "最後のカードの右の空いたところからスクロールできない")
    }
}
