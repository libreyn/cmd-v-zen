import Foundation

/// Local, deterministic checks. Never log a match or send it to a provider for validation.
public enum SensitiveContent {
    // Require a recognizable format. Short prefixes, arbitrary passwords and OTPs
    // are too ambiguous to discard automatically.
    private static let credentials = [
        #"-----BEGIN (?:(?:RSA|EC|DSA|OPENSSH|ENCRYPTED) )?PRIVATE KEY-----"#,
        #"-----BEGIN PGP PRIVATE KEY BLOCK-----"#,
        #"(?<![A-Za-z0-9])(?:gh[pousr]_[A-Za-z0-9]{36,}|github_pat_[A-Za-z0-9_]{60,})"#,
        #"(?<![A-Za-z0-9])sk-(?:(?:proj|svcacct|admin|ant)-[A-Za-z0-9_-]{32,}|[A-Za-z0-9]{48,})"#,
        #"(?<![A-Za-z0-9])(?:AKIA|ASIA)[A-Z0-9]{16}(?![A-Z0-9])"#,
        #"\b(?i:aws_secret_access_key)[\t "']{0,4}[:=][\t "']{0,4}[A-Za-z0-9/+]{40}(?![A-Za-z0-9/+])"#,
        #"(?<![A-Za-z0-9])(?:sk|rk)_(?:live|test)_[A-Za-z0-9]{24,}"#,
        #"(?<![A-Za-z0-9])AIza[A-Za-z0-9_-]{35}(?![A-Za-z0-9_-])"#
    ].map { try! NSRegularExpression(pattern: $0) }

    private static let card = try! NSRegularExpression(
        pattern: #"(?<![0-9])(?<![0-9][\p{Zs}\-])[2-6](?:[\p{Zs}\-]?[0-9]){12,18}(?![\p{Zs}\-]?[0-9])"#
    )

    public static func matches(_ text: String) -> Bool {
        let range = NSRange(text.startIndex..., in: text)
        guard range.length >= 13 else { return false }
        if credentials.contains(where: { $0.firstMatch(in: text, range: range) != nil }) { return true }
        var found = false
        card.enumerateMatches(in: text, range: range) { match, _, stop in
            guard let match, let range = Range(match.range, in: text) else { return }
            let digits = text[range].utf8.filter { (48...57).contains($0) }.map { Int($0 - 48) }
            if isCard(digits) {
                found = true
                stop.pointee = true
            }
        }
        return found
    }

    // A checksum alone matches roughly one in ten arbitrary numbers.
    private static func isCard(_ digits: [Int]) -> Bool {
        let prefix = digits.prefix(4).reduce(0) { $0 * 10 + $1 }
        switch (prefix, digits.count) {
        case (4000...4999, 13), (4000...4999, 16), (4000...4999, 19), // Visa
             (5100...5599, 16), (2221...2720, 16),                    // Mastercard
             (3400...3499, 15), (3700...3799, 15),                    // Amex
             (3000...3059, 14), (3600...3699, 14), (3800...3899, 14),
             (3528...3589, 16...19), (6011, 16...19), (6440...6599, 16...19),
             (6200...6299, 16...19):
            break
        default: return false
        }
        var sum = 0
        for (index, digit) in digits.reversed().enumerated() {
            let value = index.isMultiple(of: 2) ? digit : digit * 2
            sum += value > 9 ? value - 9 : value
        }
        return sum.isMultiple(of: 10)
    }
}
