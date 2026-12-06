import SwiftUI

/// iPhone の「ボタンの形」（アクセシビリティ）がオンのとき、OS は文字だけのボタンに下線を引く。
/// このアプリの文字のボタンは、どれもツールバーの丸いガラスの枠の中にあり、枠で押せる範囲が分かる。
/// 下線は見た目がうるさいだけなので、自前のスタイルで描いて引かせない
struct QuietTextButtonStyle: ButtonStyle {
    /// アクセントの色で出すか。出さないときは本文と同じ色にする（ツールバーの文字のボタンの普段の色）
    var tinted: Bool
    /// 太くするか。ツールバーの確定のボタン（「完了」「閉じる」など）は、OS が普段から太くしているのでそろえる
    var emphasized: Bool
    @Environment(\.isEnabled) private var isEnabled

    /// 押せないときは、普段のボタンと同じく、アクセントの色ではなく薄い灰色にする
    private var foreground: AnyShapeStyle {
        if !isEnabled { return AnyShapeStyle(.tertiary) }
        return tinted ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary)
    }

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            // 自前のスタイルにすると、ツールバーが文字の幅をつかめずに丸い枠に押し込み、
            // 実機で「キャンセル」が「キ…」と切れた。文字の幅のまま出させる
            .fixedSize()
            .fontWeight(emphasized ? .semibold : nil)
            .foregroundStyle(foreground)
            // 押している間は、普段のボタンと同じく薄くする
            .opacity(configuration.isPressed ? 0.4 : 1)
            .contentShape(.rect)
    }
}

private struct NoButtonShapeUnderline: ViewModifier {
    var tinted: Bool
    var emphasized: Bool
    @Environment(\.accessibilityShowButtonShapes) private var showsButtonShapes

    func body(content: Content) -> some View {
        // 「ボタンの形」がオフのときは、今までどおり OS のスタイルのまま出す
        if showsButtonShapes {
            content.buttonStyle(QuietTextButtonStyle(tinted: tinted, emphasized: emphasized))
        } else {
            content
        }
    }
}

extension View {
    /// 「ボタンの形」がオンでも、文字のボタンに下線を引かせない
    func noButtonShapeUnderline(tinted: Bool = false, emphasized: Bool = false) -> some View {
        modifier(NoButtonShapeUnderline(tinted: tinted, emphasized: emphasized))
    }
}

/// シートの右上の「保存して閉じる」ボタン。左上の×（保存せずに閉じる）と見た目で分けるため、アクセントの色の✓にする。
/// 名前（読み上げと UI テストで使う）は「追加」「完了」など、今までの文字のまま渡す
struct ConfirmToolbarButton: View {
    let title: LocalizedStringKey
    let action: () -> Void

    init(_ title: LocalizedStringKey, action: @escaping () -> Void) {
        self.title = title
        self.action = action
    }

    var body: some View {
        if #available(iOS 26.0, *) {
            // .confirm の役割を付けると、OS がアクセントの色で塗った丸い✓にする
            Button(title, systemImage: "checkmark", role: .confirm, action: action)
        } else {
            Button(title, action: action)
                .noButtonShapeUnderline(emphasized: true)
        }
    }
}
