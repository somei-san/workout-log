import Foundation

/// 記録の入力欄に入れられる文字だけを残す
enum NumberInput {
    /// 欄ごとに打てる最大の桁数（#140）。超えて打った数字は受け付けない。
    /// 重さは 999.99、回数は 99、RPE は 10.0、RIR は 99 まで打てる。
    /// #104 の「規定の桁数で次の欄へ」も、この桁数までしか決められない。重さを先頭に 0 を足して打つ使い方（「095」）も収まる
    enum Limit {
        static let weight = (integer: 3, fraction: 2)
        static let reps = 2
        static let rpe = (integer: 2, fraction: 1)
        static let rir = 2
    }

    /// 重さの欄に入れる文字
    static func weight(_ text: String) -> String { decimal(text, integer: Limit.weight.integer, fraction: Limit.weight.fraction) }
    /// 回数の欄に入れる文字
    static func reps(_ text: String) -> String { integer(text, digits: Limit.reps) }
    /// RPE の欄に入れる文字
    static func rpe(_ text: String) -> String { decimal(text, integer: Limit.rpe.integer, fraction: Limit.rpe.fraction) }
    /// RIR の欄に入れる文字
    static func rir(_ text: String) -> String { integer(text, digits: Limit.rir) }

    /// 数字と、最初の「.」1 つだけを残す。整数部は integer 桁、小数部は fraction 桁を超えた分を落とす
    static func decimal(_ text: String, integer: Int = .max, fraction: Int = .max) -> String {
        var hasDot = false
        var integerCount = 0
        var fractionCount = 0
        return halfwidth(text).filter { c in
            if c.isASCII, c.isNumber {
                if hasDot {
                    fractionCount += 1
                    return fractionCount <= fraction
                }
                integerCount += 1
                return integerCount <= integer
            }
            guard c == ".", !hasDot else { return false }
            hasDot = true
            return true
        }
    }

    /// 数字だけを残す。digits 桁を超えた分を落とす
    static func integer(_ text: String, digits: Int = .max) -> String {
        String(halfwidth(text).filter { $0.isASCII && $0.isNumber }.prefix(digits))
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
