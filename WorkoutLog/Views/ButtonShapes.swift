import SwiftUI

/// iPhone の「ボタンの形」（アクセシビリティ）がオンのとき、OS は文字だけのボタンに下線を引く。
/// 下線は見た目がうるさく、文字の下にしか引かれないので押せる範囲も分からない。自前のスタイルで描いて引かせない。
/// 枠の無いところに置くボタンは、下線の代わりに、押せる範囲いっぱいにごく薄い灰色の丸を敷く
struct QuietTextButtonStyle: ButtonStyle {
    /// アクセントの色で出すか。出さないときは本文と同じ色にする（ツールバーの文字のボタンの普段の色）
    var tinted: Bool
    /// 押せる範囲に薄い丸を敷くか。ツールバーの丸い枠の中のボタンは、枠で範囲が分かるので敷かない
    var showsArea: Bool
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(tinted ? AnyShapeStyle(.tint) : AnyShapeStyle(.primary))
            // 押せないときと押している間は、普段のボタンと同じく薄くする
            .opacity(isEnabled ? (configuration.isPressed ? 0.4 : 1) : 0.3)
            // 丸を敷くときは、文字の周りに少し余白を取り、丸が文字に詰まって見えないようにする
            .padding(.horizontal, showsArea ? 8 : 0)
            .frame(minHeight: showsArea ? 36 : nil)
            .background {
                if showsArea {
                    // 背景より少しだけ明るく（ライトでは暗く）する。.quaternary はダークでもライトでも控えめに出る
                    Capsule().fill(.quaternary.opacity(0.6))
                }
            }
            .contentShape(.capsule)
    }
}

private struct NoButtonShapeUnderline: ViewModifier {
    var tinted: Bool
    var showsArea: Bool
    @Environment(\.accessibilityShowButtonShapes) private var showsButtonShapes

    func body(content: Content) -> some View {
        // 「ボタンの形」がオフのときは、今までどおり OS のスタイルのまま出す
        if showsButtonShapes {
            content.buttonStyle(QuietTextButtonStyle(tinted: tinted, showsArea: showsArea))
        } else {
            content
        }
    }
}

extension View {
    /// 「ボタンの形」がオンでも、文字のボタンに下線を引かせない
    func noButtonShapeUnderline(tinted: Bool = false, showsArea: Bool = false) -> some View {
        modifier(NoButtonShapeUnderline(tinted: tinted, showsArea: showsArea))
    }
}
