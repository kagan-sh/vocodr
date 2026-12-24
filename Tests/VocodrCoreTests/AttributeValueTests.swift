import CoreFoundation
import Foundation
import Testing
import VocodrCore

struct AttributeValueTests {
    @Test func booleansAndNumbersStayDistinct() {
        #expect(AttributeValue.scalar(kCFBooleanTrue) == .bool(true))
        #expect(AttributeValue.scalar(kCFBooleanFalse) == .bool(false))
        #expect(AttributeValue.scalar(NSNumber(value: 1)) == .int(1))
        #expect(AttributeValue.scalar(NSNumber(value: 0)) == .int(0))
        #expect(AttributeValue.scalar("one" as CFString) == .string("one"))
    }
}
