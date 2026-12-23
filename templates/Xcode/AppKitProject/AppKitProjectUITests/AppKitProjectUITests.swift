/*****************************************************************************************
 * AppKitProjectUITests.swift
 *
 *
 *
 * Author   :  Gary Ash <gary.ash@icloud.com>
 * Created  :   1-Sep-2026  4:42pm
 * Modified :  22-Dec-2026  8:16pm
 *
 * Copyright © 2026 By Gary Ash All rights reserved.
 ****************************************************************************************/

import Testing
import XCUIAutomation

@MainActor
struct AppKitProjectUITests {
    init() {
        // UI tests must launch the application that they test.
        app.launch()
    }

    let app = XCUIApplication()

    @Test func example() {
        // Use APIs like `#expect(...)` to check expected conditions.

        // XCUIAutomation Documentation
        // https://developer.apple.com/documentation/xcuiautomation

        // Swift Testing Documentation
        // https://developer.apple.com/documentation/testing
    }
}
