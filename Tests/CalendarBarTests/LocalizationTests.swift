import XCTest
@testable import CalendarBar

final class LocalizationTests: XCTestCase {
    func testRetiredAppLanguageSettingDoesNotOverrideSystemLanguage() {
        let defaults = UserDefaults.standard
        let previousValue = defaults.object(forKey: "appLanguage")
        defer {
            if let previousValue { defaults.set(previousValue, forKey: "appLanguage") }
            else { defaults.removeObject(forKey: "appLanguage") }
        }
        let systemText = L10n.text("settings.display_range")
        defaults.set("en", forKey: "appLanguage")
        XCTAssertEqual(L10n.text("settings.display_range"), systemText)
        defaults.set("zh-Hans", forKey: "appLanguage")
        XCTAssertEqual(L10n.text("settings.display_range"), systemText)
        XCTAssertEqual(L10n.locale.identifier, Locale.autoupdatingCurrent.identifier)
    }

    func testEnglishResourcesAreAvailable() {
        XCTAssertEqual(
            L10n.text("permission.allow", language: "en"),
            "Allow Calendar Access"
        )
        XCTAssertEqual(
            L10n.text("settings.launch_at_login", language: "en"),
            "Launch at login"
        )
        XCTAssertEqual(
            L10n.text("navigation.swipe_hint", language: "en"),
            "Swipe horizontally to switch pages"
        )
    }

    func testSimplifiedChineseResourcesAreAvailable() {
        XCTAssertEqual(
            L10n.text("permission.allow", language: "zh-Hans"),
            "允许访问日历"
        )
        XCTAssertEqual(
            L10n.text("settings.launch_at_login", language: "zh-Hans"),
            "登录时启动"
        )
        XCTAssertEqual(
            L10n.text("navigation.swipe_hint", language: "zh-Hans"),
            "左右滑动以切换页面"
        )
    }
}
