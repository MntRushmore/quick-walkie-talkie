import Foundation

enum PhoneNumber {
    static func toE164(_ raw: String, defaultCountryCode: String = "1") -> String? {
        let trimmed = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return nil }
        let hasPlus = trimmed.hasPrefix("+")
        let digits = trimmed.filter(\.isNumber)
        guard !digits.isEmpty else { return nil }

        let e164: String
        if hasPlus {
            e164 = "+\(digits)"
        } else if digits.count == 10 {
            e164 = "+\(defaultCountryCode)\(digits)"
        } else if digits.count == 11 && digits.hasPrefix(defaultCountryCode) {
            e164 = "+\(digits)"
        } else if (8...15).contains(digits.count) {
            e164 = "+\(digits)"
        } else {
            return nil
        }

        let national = String(e164.dropFirst())
        guard (8...15).contains(national.count), national.first != "0" else { return nil }
        return e164
    }

    /// App Review demo number; it signs in with the fixed server code and never needs an SMS.
    static let reviewNumber = "+15550100100"

    static func isReviewNumber(_ e164: String) -> Bool {
        e164 == reviewNumber
    }

    static func pretty(_ raw: String) -> String {
        let digits = raw.filter(\.isNumber)
        if raw.hasPrefix("+1"), digits.count == 11 {
            let area = digits.dropFirst().prefix(3)
            let mid = digits.dropFirst(4).prefix(3)
            let last = digits.suffix(4)
            return "+1 \(area) \(mid) \(last)"
        }
        return raw
    }
}
