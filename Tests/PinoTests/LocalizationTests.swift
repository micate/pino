import XCTest
@testable import Pino

final class LocalizationTests: XCTestCase {
    func testSystemLanguages() {
        for tag in ["zh-HK", "zh-MO", "zh-TW", "zh-Hant-HK", "yue-HK", "zh_Hant_MO"] {
            XCTAssertEqual(AppLanguage.resolve(nil, preferred:[tag]), .traditional, tag)
        }
        for tag in ["zh-CN", "zh-SG", "zh-Hans-HK"] {
            XCTAssertEqual(AppLanguage.resolve("system", preferred:[tag]), .simplified, tag)
        }
        XCTAssertEqual(AppLanguage.resolve(nil, preferred:["fr", "ja-JP", "en"]), .japanese)
        XCTAssertEqual(AppLanguage.resolve(nil, preferred:["ko-KR"]), .korean)
        XCTAssertEqual(AppLanguage.resolve(nil, preferred:["en-GB", "zh-CN"]), .english)
        XCTAssertEqual(AppLanguage.resolve(nil, preferred:["fr"]), .english)
    }

    func testOverride() {
        for language in AppLanguage.allCases where language != .system {
            XCTAssertEqual(AppLanguage.resolve(language.rawValue, preferred:["ja"]), language)
        }
        XCTAssertEqual(AppLanguage.resolve("invalid", preferred:["ko"]), .korean)
    }

    func testTranslations() {
        for language in AppLanguage.allCases where language != .system {
            for key in AppLanguage.translations.keys {
                let value = language.text(key)
                XCTAssertFalse(value.isEmpty)
                XCTAssertEqual(value.components(separatedBy:"%d").count, key.components(separatedBy:"%d").count, key)
            }
        }
        XCTAssertEqual(AppLanguage.traditional.text("设置"), "設定")
        XCTAssertEqual(AppLanguage.japanese.text("设置"), "設定")
        XCTAssertEqual(AppLanguage.english.text("设置"), "Settings")
    }
}
