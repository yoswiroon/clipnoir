import Foundation
import Testing
@testable import ClipnoirCore

@Test func providerTokenPatternsAndBoundaries() {
    let fake = String(repeating: "0", count: 48)
    for text in ["sk-" + fake, "sk-proj-" + fake + "_0", "sk-ant-" + fake, "sk-ant-api03-" + fake] {
        expectSafe(SecretPatterns.matches("(\(text))", kind: .text))
        expectSafe(!SecretPatterns.matches("task-\(text)", kind: .text))
    }
    for text in ["sk-short", "sk-proj-short", "sk-ant-demo", "ghp in prose", "ghp_123"] {
        expectSafe(!SecretPatterns.matches(text, kind: .text))
    }

    let githubSuffix = String(repeating: "0", count: 36)
    for prefix in ["ghp_", "gho_", "ghu_", "ghs_", "ghr_"] {
        expectSafe(SecretPatterns.matches(prefix + githubSuffix, kind: .text))
        expectSafe(!SecretPatterns.matches(prefix + githubSuffix.dropLast(), kind: .text))
        expectSafe(!SecretPatterns.matches("x" + prefix + githubSuffix, kind: .text))
    }
    expectSafe(SecretPatterns.matches("ghr_" + String(repeating: "0", count: 76), kind: .text))
    let fineGrained = "github_pat_" + String(repeating: "0", count: 22) + "_" + String(repeating: "0", count: 59)
    expectSafe(SecretPatterns.matches(fineGrained, kind: .text))
    expectSafe(!SecretPatterns.matches(String(fineGrained.dropLast()), kind: .text))

    for prefix in ["A3T0", "AKIA", "ASIA", "ABIA", "ACCA"] {
        let token = prefix + String(repeating: "0", count: 16)
        expectSafe(SecretPatterns.matches(token, kind: .text))
        expectSafe(!SecretPatterns.matches(String(token.dropLast()), kind: .text))
        expectSafe(!SecretPatterns.matches(token + "0", kind: .text))
    }
    expectSafe(!SecretPatterns.matches("AKIA" + String(repeating: "a", count: 16), kind: .text))
    for prefix in ["AIDA", "AROA", "APKA"] {
        expectSafe(!SecretPatterns.matches(prefix + String(repeating: "0", count: 16), kind: .text))
    }
}

@Test func jwtPEMAndDatabasePatterns() {
    for text in [
        ["eyJDEMO", "eyJONLY", "0_-0"].joined(separator: "."),
        "-----BEGIN " + "PRIVATE KEY-----",
        "-----BEGIN " + "OPENSSH PRIVATE KEY-----",
        "-----BEGIN " + "ENCRYPTED PRIVATE KEY-----"
    ] {
        expectSafe(SecretPatterns.matches(text, kind: .text))
    }
    for text in ["eyJDEMO.different.0_-0", "eyJDEMO.eyJONLY.", "eyJDEMO.eyJONLY.0.0",
                 "-----BEGIN PUBLIC KEY-----", "-----END PRIVATE KEY-----", "----BEGIN PRIVATE KEY-----"] {
        expectSafe(!SecretPatterns.matches(text, kind: .text))
    }
    let password = "DEMO" + "-ONLY"
    for scheme in ["postgres", "PostgreSQL", "mysql", "mongodb", "mongodb+srv", "redis", "rediss", "amqp", "amqps"] {
        expectSafe(SecretPatterns.matches("\(scheme)://fixture:\(password)@example.invalid/db", kind: .text))
        expectSafe(!SecretPatterns.matches("\(scheme)://fixture@example.invalid/db", kind: .text))
        expectSafe(!SecretPatterns.matches("\(scheme)://fixture:@example.invalid/db", kind: .text))
    }
    expectSafe(SecretPatterns.matches("redis://fixture:\(password)@[::1]:6379", kind: .text))
    for text in ["https://fixture:\(password)@example.invalid", "prefix-postgres://fixture:\(password)@example.invalid",
                 "postgres://:\(password)@example.invalid", "postgres://fixture:\(password)@", "redis://fixture:\(password)@-"] {
        expectSafe(!SecretPatterns.matches(text, kind: .text))
    }
}

@Test func environmentPatternsRejectPlaceholderAndPersonalData() {
    let fake = "DEMO" + "-ONLY"
    for key in ["CLIENT_SECRET", "TOKEN", "password", "passwd", "SERVICE_API_KEY", "PRIVATE_KEY_PATH"] {
        expectSafe(SecretPatterns.matches("export \(key)=\"\(fake)\" # example", kind: .text))
        expectSafe(SecretPatterns.matches("KEY=ordinary\r\n\(key): \(fake)\r\n", kind: .text))
        expectSafe(!SecretPatterns.matches("\(key)=\"\" # example", kind: .text))
    }
    let variable = "$" + "{TOKEN}"
    for value in ["", "\"\"", "''", "\"   \"", "changeme", "'CHANGE_ME'", "<password>", variable, "$TOKEN",
                  "'\(variable)' # comment", " # comment", "changeme # comment", "\"unclosed"] {
        expectSafe(!SecretPatterns.matches("TOKEN" + "=" + value, kind: .text))
    }
    for text in ["PUBLIC_SETTING=\(fake)", "this TOKEN=\(fake)", "4111 1111 1111 1111", "1 2345 67890 12 3", "123-4-56789-0"] {
        expectSafe(!SecretPatterns.matches(text, kind: .text))
    }
}

@Test func patternsOnlyScanFirstFourThousandTextCharacters() {
    let line = "PASSWORD" + "=" + "DEMO-ONLY"
    let atLimit = String(repeating: "กิ้", count: 4_000 - line.count - 1) + "\n" + line
    expectSafe(SecretPatterns.matches(atLimit, kind: .text))
    let outside = String(repeating: "กิ้", count: 4_000) + "\n" + line
    expectSafe(!SecretPatterns.matches(outside, kind: .text))
    for kind in [ClipKind.image, .file] { expectSafe(!SecretPatterns.matches(line, kind: kind)) }
}

@Test func secretPolicyPrecedenceAndSettings() {
    let ordinary = SourceApp(bundleID: "test.ordinary")
    let passwords = SourceApp(bundleID: "com.apple.Passwords")
    let keychain = SourceApp(bundleID: "com.apple.keychainaccess")
    let pattern = "TOKEN" + "=" + "DEMO-ONLY"
    for kind in [ClipKind.text, .image, .file] {
        expectSafe(SecretPolicy.decide(kind: kind, plainText: pattern, isConcealed: true, sourceApp: passwords) == .secret(.concealed))
        for app in [passwords, keychain] {
            expectSafe(SecretPolicy.decide(kind: kind, plainText: pattern, isConcealed: false, sourceApp: app) == .secret(.appRule))
        }
        expectSafe(SecretPolicy.decide(kind: kind, plainText: pattern, isConcealed: false, sourceApp: ordinary) ==
                   (kind == .text ? .secret(.pattern) : .notSecret))
        expectSafe(SecretPolicy.decide(kind: kind, plainText: pattern, isConcealed: false, sourceApp: ordinary,
                                       settings: SecretSettings(detectSecretPatterns: false)) == .notSecret)
    }
    expectSafe(SecretPolicy.decide(kind: .text, plainText: pattern, isConcealed: false, sourceApp: passwords,
                                   settings: SecretSettings(alwaysSecretApps: [])) == .secret(.pattern))
}
