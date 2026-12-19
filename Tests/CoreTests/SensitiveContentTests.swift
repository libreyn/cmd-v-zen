import History
import XCTest

final class SensitiveContentTests: XCTestCase {
    func testCredentialsInsideTextAndLinks() {
        let body = String(repeating: "aB01", count: 24)
        for item in ["ghp_" + body.prefix(36), "github_pat_" + body, "sk-proj-" + body,
                     "sk-" + body.prefix(48), "sk_live_" + body, "AIza" + body.prefix(35),
                     "AKIA" + String(repeating: "Z", count: 16),
                     "ASIA" + String(repeating: "A", count: 16),
                     "AWS_SECRET_ACCESS_KEY = " + body.prefix(40),
                     "-----BEGIN OPENSSH PRIVATE KEY-----", "-----BEGIN PRIVATE KEY-----",
                     "-----BEGIN ENCRYPTED PRIVATE KEY-----", "-----BEGIN PGP PRIVATE KEY BLOCK-----"] as [String] {
            XCTAssertTrue(SensitiveContent.matches("test://localhost/?value=\(item)\nmore"))
        }
    }

    func testCardNetworksChecksumsAndBoundaries() {
        for value in ["4242424242424242", "4242-4242-4242-4242", "4242 4242 4242 4242",
                      "378282246310005", "5555\u{202f}5555\u{202f}5555\u{202f}4444"] {
            XCTAssertTrue(SensitiveContent.matches("Payment \(value)."))
        }
        for ordinary in ["4242 4242 4242 4241", "0000000000000000", "123456", "Order 42424242424242420",
                         "123-4242-4242-4242-4242", "sk-project-name", "API key: sk-", "ghp_example",
                         "-----BEGIN PUBLIC KEY-----", "password Sample!127", "AKIA1234"] {
            XCTAssertFalse(SensitiveContent.matches(ordinary))
        }
    }
}
