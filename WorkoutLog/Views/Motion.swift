import SwiftUI

/// 表示が変わるときの動き。アプリ全体で、速さと曲線をそろえる。
/// いきなりパッと変わると目で追えずに気持ち悪いので、同じものをすべらせて動かす。
/// 視差効果を減らす設定がオンのときは、すべらせずに短く薄く消して出し直す
enum Motion {
    static func animation(reduceMotion: Bool) -> Animation {
        reduceMotion ? .easeInOut(duration: 0.2) : .smooth(duration: 0.45)
    }

    /// データベースの監視から届いた値を入れる。画面を開いて最初に届いた値は動かさずに入れ、その後の値は動かして入れる。
    /// 画面を開いたときに、中身が流れ込んで見えないようにするため
    @MainActor
    static func update(animated: Bool, reduceMotion: Bool, _ body: () -> Void) {
        if animated {
            withAnimation(animation(reduceMotion: reduceMotion), body)
        } else {
            body()
        }
    }
}
