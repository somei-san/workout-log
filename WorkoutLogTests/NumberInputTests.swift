import Testing
@testable import WorkoutLog

struct NumberInputTests {
    @Test func 重さとRPEの欄は数字と最初のドット1つだけを残す() {
        #expect(NumberInput.decimal("102.5") == "102.5")
        #expect(NumberInput.decimal("8a.5") == "8.5")
        #expect(NumberInput.decimal("1.2.3") == "1.23")
        #expect(NumberInput.decimal("-8+") == "8")
        #expect(NumberInput.decimal("8,5") == "85")
    }

    @Test func 回数とRIRの欄は数字だけを残す() {
        #expect(NumberInput.integer("10") == "10")
        #expect(NumberInput.integer("1.5") == "15")
        #expect(NumberInput.integer("2+") == "2")
        #expect(NumberInput.integer("abc") == "")
    }

    @Test func 欄ごとの最大の桁数を超えた数字は落とす() {
        // 重さは整数 3 桁・小数 2 桁
        #expect(NumberInput.weight("999.99") == "999.99")
        #expect(NumberInput.weight("1234") == "123")
        #expect(NumberInput.weight("102.255") == "102.25")
        #expect(NumberInput.weight("095.5") == "095.5")
        // 回数は 2 桁
        #expect(NumberInput.reps("99") == "99")
        #expect(NumberInput.reps("100") == "10")
        // RPE は整数 2 桁・小数 1 桁
        #expect(NumberInput.rpe("10") == "10")
        #expect(NumberInput.rpe("100") == "10")
        #expect(NumberInput.rpe("7.55") == "7.5")
        // RIR は 2 桁
        #expect(NumberInput.rir("12") == "12")
        #expect(NumberInput.rir("123") == "12")
    }

    @Test func 全角の数字とドットは半角にして残す() {
        #expect(NumberInput.decimal("１０２．５") == "102.5")
        #expect(NumberInput.integer("１０") == "10")
    }

    @Test func 重さは整数部を打ち切ると点が入り_小数部を打ち切ると次の欄へ移る() {
        // 整数 3・小数 1。95kg は「095」と打つ
        #expect(NumberInput.fixedDigits(old: "09", new: "095", integer: 3, fraction: 1) == ("095.", false))
        #expect(NumberInput.fixedDigits(old: "095.", new: "095.5", integer: 3, fraction: 1) == ("095.5", true))
        #expect(NumberInput.fixedDigits(old: "0", new: "09", integer: 3, fraction: 1) == ("09", false))
        // 小数 2 桁は 2 桁打つまで移らない
        #expect(NumberInput.fixedDigits(old: "102.", new: "102.2", integer: 3, fraction: 2) == ("102.2", false))
        #expect(NumberInput.fixedDigits(old: "102.2", new: "102.25", integer: 3, fraction: 2) == ("102.25", true))
        // 小数なしなら、整数部を打ち切った時点で移る
        #expect(NumberInput.fixedDigits(old: "18", new: "180", integer: 3, fraction: 0) == ("180", true))
    }

    @Test func 整数部を打ち切る前に自分で点を打てば小数部に入る() {
        #expect(NumberInput.fixedDigits(old: "7", new: "7.", integer: 2, fraction: 1) == ("7.", false))
        #expect(NumberInput.fixedDigits(old: "7.", new: "7.5", integer: 2, fraction: 1) == ("7.5", true))
    }

    @Test func 消したときや描き直したときは点も足さず移らない() {
        // 「.」を消しても、もう一度足さない
        #expect(NumberInput.fixedDigits(old: "095.", new: "095", integer: 3, fraction: 1) == ("095", false))
        #expect(NumberInput.fixedDigits(old: "095.5", new: "095.", integer: 3, fraction: 1) == ("095.", false))
        #expect(NumberInput.fixedDigits(old: "180", new: "180", integer: 3, fraction: 0) == ("180", false))
    }

    @Test func 回数は桁を打ち切ると次の欄へ移る() {
        #expect(NumberInput.fixedDigits(old: "0", new: "08", integer: 2, fraction: 0) == ("08", true))
        #expect(NumberInput.fixedDigits(old: "", new: "0", integer: 2, fraction: 0) == ("0", false))
    }

    @Test func 設定の見本は桁数に合わせて打つ文字と値を出す() {
        #expect(NumberInput.weightExample(integer: 3, fraction: 1) == ("0975", "97.5"))
        #expect(NumberInput.weightExample(integer: 2, fraction: 0) == ("47", "47"))
        #expect(NumberInput.weightExample(integer: 3, fraction: 2) == ("09725", "97.25"))
        #expect(NumberInput.repsExample(digits: 2) == ("08", "8"))
        #expect(NumberInput.repsExample(digits: 3) == ("010", "10"))
    }
}
