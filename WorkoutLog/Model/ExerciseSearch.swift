import Foundation

/// ホームの種目の曖昧検索。スマホのキーボードで雑に打っても当たるようにする。
/// - ひらがなとカタカナ、全角と半角、大文字と小文字、濁点と半濁点、小さい字（ッ・ャ など）、長音（ー）、空白と記号を区別しない
/// - 打った文字が、名前の中に間を空けて順に含まれていれば当たる（「べんぷれ」でベンチプレス）
/// - 漢字の名前は、読み（iOS の読みの変換）でも当たる（「けんすい」で懸垂）。ローマ字で打っても、かなに直して比べる
enum ExerciseSearch {
    /// 種目名から、比べる先の文字列（名前そのものと、読み）を作る。打つたびに読みを作り直さないよう、種目を読んだときに作っておく
    static func keys(for name: String) -> [String] {
        var keys = [normalize(name)]
        let reading = normalize(reading(of: name))
        if !reading.isEmpty, !keys.contains(reading) { keys.append(reading) }
        return keys
    }

    /// query が keys のどれかに当たるか。空の query はすべてに当たる
    static func matches(_ query: String, keys: [String]) -> Bool {
        let queries = queryVariants(query)
        guard !queries.isEmpty else { return true }
        return queries.contains { q in keys.contains { isSubsequence(q, of: $0) } }
    }

    static func matches(_ query: String, name: String) -> Bool {
        matches(query, keys: keys(for: name))
    }

    /// 打った文字を、そのままと、ローマ字をかなに直したものの 2 通りで比べる
    private static func queryVariants(_ query: String) -> [String] {
        let plain = normalize(query)
        guard !plain.isEmpty else { return [] }
        var variants = [plain]
        if let kana = query.lowercased().applyingTransform(.latinToHiragana, reverse: false) {
            let kana = normalize(kana)
            if !kana.isEmpty, kana != plain { variants.append(kana) }
        }
        return variants
    }

    /// 比べる前にそろえる。全角半角（NFKC）・大文字小文字・カタカナをひらがなに・濁点を外す・小さい字を大きく・長音と空白と記号を除く
    static func normalize(_ text: String) -> String {
        var text = text.precomposedStringWithCompatibilityMapping.lowercased()
        text = text.applyingTransform(.hiraganaToKatakana, reverse: true) ?? text
        var scalars = String.UnicodeScalarView()
        for scalar in text.decomposedStringWithCanonicalMapping.unicodeScalars {
            // 濁点・半濁点（分解した後の結合文字）
            if scalar.value == 0x3099 || scalar.value == 0x309A { continue }
            // 長音
            if scalar == "ー" || scalar == "〜" || scalar == "~" { continue }
            if CharacterSet.whitespacesAndNewlines.contains(scalar)
                || CharacterSet.punctuationCharacters.contains(scalar)
                || CharacterSet.symbols.contains(scalar) { continue }
            scalars.append(smallKana[scalar] ?? scalar)
        }
        return String(scalars)
    }

    private static let smallKana: [Unicode.Scalar: Unicode.Scalar] = [
        "ぁ": "あ", "ぃ": "い", "ぅ": "う", "ぇ": "え", "ぉ": "お",
        "っ": "つ", "ゃ": "や", "ゅ": "ゆ", "ょ": "よ", "ゎ": "わ", "ゕ": "か", "ゖ": "け",
    ]

    /// 名前の読みをひらがなで返す。漢字の読みは、iOS の文字列の区切り（CFStringTokenizer）のローマ字の読みから作る
    static func reading(of name: String) -> String {
        let string = name as CFString
        let length = CFStringGetLength(string)
        guard let tokenizer = CFStringTokenizerCreate(nil, string, CFRange(location: 0, length: length),
                                                      kCFStringTokenizerUnitWordBoundary, Locale(identifier: "ja") as CFLocale) else { return "" }
        var latin = ""
        while CFStringTokenizerAdvanceToNextToken(tokenizer) != [] {
            if let transcription = CFStringTokenizerCopyCurrentTokenAttribute(tokenizer, kCFStringTokenizerAttributeLatinTranscription) as? String {
                latin += transcription
            } else {
                let range = CFStringTokenizerGetCurrentTokenRange(tokenizer)
                latin += (name as NSString).substring(with: NSRange(location: range.location, length: range.length))
            }
        }
        return latin.lowercased().applyingTransform(.latinToHiragana, reverse: false) ?? latin
    }

    /// query の文字が、text の中に順に（間を空けてもよい）すべて含まれるか
    static func isSubsequence(_ query: String, of text: String) -> Bool {
        var rest = text[...]
        for character in query {
            guard let index = rest.firstIndex(of: character) else { return false }
            rest = rest[rest.index(after: index)...]
        }
        return true
    }
}
