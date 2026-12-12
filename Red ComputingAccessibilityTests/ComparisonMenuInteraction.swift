// Selects comparison options through the native menu's real scrolling surface.
// Drive comparison choices through the actual native menu surface.
// A similarly named background element must not be mistaken for a visible menu option.

import Foundation
import XCTest
import XCUIAutomation

@MainActor
extension XCUIApplication {
    // Choose an option from the actual comparison menu rather than a similarly named background element.
    func tapComparisonMenuOption(_ title: String, file: StaticString = #filePath, line: UInt = #line) {
        let option = buttons[title].firstMatch
        if option.waitForExistence(timeout: 1), option.isHittable {
            option.tap()
            return
        }

        let menu = collectionViews.firstMatch
        let scrollBar = menu.otherElements.matching(
            NSPredicate(format: "label BEGINSWITH %@", "Vertical scroll bar")).firstMatch
        guard menu.waitForExistence(timeout: 3), scrollBar.exists else {
            recordMenuFailure(title, file: file, line: line)
            return
        }

        // Menus virtualize rows and can open at the current selection, including
        // the bottom. Search both directions without changing the app's selection.
        let startsAtBottom = scrollBar.value as? String == "100%"
        for towardTop in startsAtBottom ? [true, false] : [false, true] {
            for _ in 0..<60 {
                guard menu.exists, scrollBar.exists else { break }
                if option.exists, option.isHittable {
                    option.tap()
                    return
                }
                let value = scrollBar.value as? String
                if value == (towardTop ? "0%" : "100%") { break }

                // The collection's AX frame can extend beyond the popup. Its
                // visible scrollbar track keeps the drag inside the actual menu.
                var viewport = menu.frame.intersection(frame)
                let track = scrollBar.frame.intersection(frame)
                let top = max(viewport.minY, track.minY)
                let bottom = min(viewport.maxY, track.maxY)
                viewport.origin.y = top
                viewport.size.height = max(0, bottom - top)
                guard viewport.width >= 44, viewport.height >= 60 else { break }
                let origin = coordinate(withNormalizedOffset: .zero)
                let x = viewport.midX - frame.minX
                let startY = viewport.minY + viewport.height * (towardTop ? 0.25 : 0.75) - frame.minY
                let endY = viewport.minY + viewport.height * (towardTop ? 0.75 : 0.25) - frame.minY
                origin.withOffset(CGVector(dx: x, dy: startY))
                    .press(forDuration: 0.01,
                           thenDragTo: origin.withOffset(CGVector(dx: x, dy: endY)),
                           withVelocity: .slow, thenHoldForDuration: 0.1)
            }
        }
        recordMenuFailure(title, file: file, line: line)
    }

    // Retain the current hierarchy and screenshot when the native menu choice cannot be completed.
    private func recordMenuFailure(_ title: String, file: StaticString, line: UInt) {
        let hierarchy = XCTAttachment(string: debugDescription)
        hierarchy.name = "Native comparison menu could not reveal " + title
        hierarchy.lifetime = .keepAlways
        let image = XCTAttachment(screenshot: screenshot())
        image.name = "Unreachable native menu option " + title
        image.lifetime = .keepAlways
        // Activity attachments preserve evidence even when the caller stops on failure.
        XCTContext.runActivity(named: "Reveal native comparison option") { activity in
            activity.add(hierarchy)
            activity.add(image)
        }
        XCTFail("Could not reveal native menu option: " + title, file: file, line: line)
    }
}
