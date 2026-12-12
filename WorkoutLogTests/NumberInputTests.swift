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

    @Test func 全角の数字とドットは半角にして残す() {
        #expect(NumberInput.decimal("１０２．５") == "102.5")
        #expect(NumberInput.integer("１０") == "10")
    }

    @Test func 数字が決めた桁数に届いたときだけ次の欄へ移る() {
        #expect(NumberInput.reachedDigits(3, old: "10", new: "100"))
        // 「.」は数えない
        #expect(!NumberInput.reachedDigits(3, old: "62", new: "62."))
        #expect(NumberInput.reachedDigits(3, old: "62.", new: "62.5"))
        #expect(!NumberInput.reachedDigits(3, old: "6", new: "60"))
        // 届いた後に打ち足したり、描き直したりしても移り直さない
        #expect(!NumberInput.reachedDigits(3, old: "100", new: "1005"))
        #expect(!NumberInput.reachedDigits(3, old: "100", new: "100"))
        // 消しても移らない
        #expect(!NumberInput.reachedDigits(2, old: "100", new: "10"))
        // 0 はオフ
        #expect(!NumberInput.reachedDigits(0, old: "", new: "1"))
        #expect(NumberInput.reachedDigits(1, old: "", new: "8"))
    }
}
