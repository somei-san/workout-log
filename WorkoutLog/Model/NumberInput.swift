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

    /// 打った値で、数字（「.」は数えない）が limit の桁数に届いたか。届く前から届いていた値は false にする。
    /// 打っている途中に 1 度だけ次の欄へ移り、移った後に値が描き直されたときに移り直さないため。limit が 0 なら false
    static func reachedDigits(_ limit: Int, old: String, new: String) -> Bool {
        guard limit > 0 else { return false }
        return digitCount(old) < limit && digitCount(new) >= limit
    }

    private static func digitCount(_ text: String) -> Int {
        text.filter { $0.isASCII && $0.isNumber }.count
    }

    /// 全角の文字を半角にする。日本語入力のまま打った数字と「．」を、取り除かずに残すため
    private static func halfwidth(_ text: String) -> String {
        text.applyingTransform(.fullwidthToHalfwidth, reverse: false) ?? text
    }
}
