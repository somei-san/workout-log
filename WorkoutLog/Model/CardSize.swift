import Foundation

/// ホームの種目一覧の表示。カードの大中小と、1 行に 1 種目のリスト（#129）。
/// アプリ全体の設定で決め、全種目に同じ表示を使う
enum CardSize: String, Codable, CaseIterable, Sendable {
    case large, medium, small, list

    /// カードで並べる表示。設定の選択肢では、この下に区切りを置いてリストを出す
    static let cards: [CardSize] = [.large, .medium, .small]

    static let initial = CardSize.medium

    var label: String {
        switch self {
        case .large: "カード 大"
        case .medium: "カード 中"
        case .small: "カード 小"
        case .list: "リスト"
        }
    }

    /// グリッドの 1 行を 12 に分けたうちの、カード 1 枚の幅。大は 1 行に 2 枚、中は 3 枚、小は 4 枚、リストは 1 つ
    var units: Int {
        switch self {
        case .list: 12
        case .large: 6
        case .medium: 4
        case .small: 3
        }
    }
}

/// 大きさの違うカードを、1 行に収まるだけ左から詰めて並べる
enum CardRows {
    static let units = 12

    /// 各カードの幅（units）から、行ごとのカードの位置の範囲を返す。入らないカードは次の行に送る
    static func pack(_ widths: [Int]) -> [Range<Int>] {
        var rows: [Range<Int>] = []
        var start = 0
        var used = 0
        for (i, width) in widths.enumerated() {
            if used + width > units, i > start {
                rows.append(start..<i)
                start = i
                used = 0
            }
            used += width
        }
        if start < widths.count { rows.append(start..<widths.count) }
        return rows
    }
}
