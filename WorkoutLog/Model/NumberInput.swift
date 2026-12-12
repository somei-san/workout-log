import Foundation

/// 記録の入力欄に入れられる文字だけを残す
enum NumberInput {
    /// 数字と、最初の「.」1 つだけを残す
    static func decimal(_ text: String) -> String {
        var hasDot = false
        return halfwidth(text).filter { c in
            if c.isASCII, c.isNumber { return true }
            guard c == ".", !hasDot else { return false }
            hasDot = true
            return true
        }
    }

    /// 数字だけを残す
    static func integer(_ text: String) -> String {
        halfwidth(text).filter { $0.isASCII && $0.isNumber }
    }

    /// 規定の桁数で打つ欄で、打った後に欄に入れる文字と、次の欄へ移るか（#104）。
    /// 重さは、整数部を integer 桁打ち切ると「.」を足し、小数部を fraction 桁打ち切ると移る。fraction が 0 なら整数部を打ち切った時点で移る。
    /// 回数は fraction を 0 にして呼ぶ。打ち足して桁に届いたときだけ動き、消したときや、届いた後に描き直されたときは動かない。
    /// 整数部を打ち切る前に自分で「.」を打てば、そこから小数部に入る（7.5kg など）
    static func fixedDigits(old: String, new: String, integer: Int, fraction: Int) -> (text: String, advances: Bool) {
        let (oldInteger, oldFraction) = parts(old)
        let (newInteger, newFraction) = parts(new)
        if let newFraction {
            let before = oldFraction?.count ?? 0
            return (new, fraction > 0 && before < fraction && newFraction.count >= fraction)
        }
        guard oldFraction == nil, oldInteger.count < integer, newInteger.count >= integer else { return (new, false) }
        return fraction > 0 ? (new + ".", false) : (new, true)
    }

    /// 整数部と小数部の数字。「.」が無ければ小数部は nil
    private static func parts(_ text: String) -> (String, String?) {
        let pieces = text.split(separator: ".", maxSplits: 1, omittingEmptySubsequences: false)
        let digits = { (s: Substring) in String(s.filter { $0.isASCII && $0.isNumber }) }
        return (digits(pieces.first ?? ""), pieces.count > 1 ? digits(pieces[1]) : nil)
    }

    /// 規定の桁数の重さの見本で打つ文字（「0975」）と、それで入る値（「97.5」）
    static func weightExample(integer: Int, fraction: Int) -> (typed: String, value: String) {
        let int = ["7", "47", "097"][min(max(integer, 1), 3) - 1]
        let frac = ["", "5", "25"][min(max(fraction, 0), 2)]
        let whole = String(Int(int) ?? 0)
        return (int + frac, frac.isEmpty ? whole : whole + "." + frac)
    }

    /// 規定の桁数の回数の見本で打つ文字（「08」）と、それで入る値（「8」）
    static func repsExample(digits: Int) -> (typed: String, value: String) {
        let typed = ["8", "08", "010"][min(max(digits, 1), 3) - 1]
        return (typed, String(Int(typed) ?? 0))
    }

    /// 全角の文字を半角にする。日本語入力のまま打った数字と「．」を、取り除かずに残すため
    private static func halfwidth(_ text: String) -> String {
        text.applyingTransform(.fullwidthToHalfwidth, reverse: false) ?? text
    }
}
