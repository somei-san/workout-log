import Foundation

/// ホームの種目のカードの大きさ。アプリ全体の設定で決め、種目ごとの設定で変えられる
enum CardSize: String, Codable, CaseIterable, Sendable {
    case large, medium, small

    static let initial = CardSize.medium

    var label: String {
        switch self {
        case .large: "大"
        case .medium: "中"
        case .small: "小"
        }
    }

    /// グリッドの 1 行を 12 に分けたうちの、カード 1 枚の幅。大は 1 行に 2 枚、中は 3 枚、小は 4 枚
    var units: Int {
        switch self {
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
