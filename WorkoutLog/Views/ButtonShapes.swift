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

/// シートの右上の「保存して閉じる」ボタン。左上の×（保存せずに閉じる）と見た目で分けるため、✓と丸い縁をアクセントの色で描く。
/// 塗りつぶすと目立ちすぎるので、記録の画面の「次へ」と同じく、地は塗らずに色を線にだけ使う。
/// 名前（読み上げと UI テストで使う）は「追加」「完了」など、今までの文字のまま渡す
struct ConfirmToolbarItem: ToolbarContent {
    let title: LocalizedStringKey
    var isDisabled = false
    let action: () -> Void

    init(_ title: LocalizedStringKey, isDisabled: Bool = false, action: @escaping () -> Void) {
        self.title = title
        self.isDisabled = isDisabled
        self.action = action
    }

    var body: some ToolbarContent {
        if #available(iOS 26.0, *) {
            // ツールバーの枠には縁を描けないので、枠は消して、自前のガラスの丸に縁を描く
            ToolbarItem(placement: .confirmationAction) {
                Button(title, systemImage: "checkmark", action: action)
                    .buttonStyle(ConfirmCircleButtonStyle())
                    .disabled(isDisabled)
            }
            .sharedBackgroundVisibility(.hidden)
        } else {
            ToolbarItem(placement: .confirmationAction) {
                Button(title, action: action)
                    .noButtonShapeUnderline(emphasized: true)
                    .disabled(isDisabled)
            }
        }
    }
}

/// ガラスの丸に、アクセントの色の✓と細い縁。押せないときは✓も縁も薄い灰色にする
@available(iOS 26.0, *)
private struct ConfirmCircleButtonStyle: ButtonStyle {
    @Environment(\.isEnabled) private var isEnabled

    func makeBody(configuration: Configuration) -> some View {
        let color = isEnabled ? AnyShapeStyle(.tint) : AnyShapeStyle(.tertiary)
        configuration.label
            .labelStyle(.iconOnly)
            .font(.system(size: 19, weight: .semibold))
            .foregroundStyle(color)
            .frame(width: 44, height: 44)
            .glassEffect(.regular.interactive(), in: .circle)
            .overlay(Circle().strokeBorder(color, lineWidth: 1.5))
            .opacity(configuration.isPressed ? 0.6 : 1)
            .contentShape(.circle)
    }
}
