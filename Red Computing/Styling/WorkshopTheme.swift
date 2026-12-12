// Centralizes adaptive colors and typography used throughout the workshop interface.
// Centralize semantic colors, chart series colors, and the reusable button appearance.
// Button styling reflects enabled and pressed states while leaving actions to the calling view.

import SwiftUI
import UIKit

enum WorkshopTheme {
    // Link/text red is lighter in Dark Mode; filled actions keep a dark red
    // surface so their white labels remain readable in either appearance.
    static let accent = Color(uiColor: UIColor { traits in
        if traits.userInterfaceStyle == .dark {
            return traits.accessibilityContrast == .high
                ? UIColor(red: 1, green: 0.76, blue: 0.72, alpha: 1)
                : UIColor(red: 1, green: 0.55, blue: 0.50, alpha: 1)
        }
        return traits.accessibilityContrast == .high
            ? UIColor(red: 0.52, green: 0.06, blue: 0.04, alpha: 1)
            : UIColor(red: 0.68, green: 0.10, blue: 0.07, alpha: 1)
    })

    // A dynamic provider re-evaluates for the drawing environment's appearance and
    // contrast. A one-time check of global appearance would freeze the wrong color.
    static let secondaryText = Color(uiColor: UIColor { traits in
        let level: CGFloat
        if traits.userInterfaceStyle == .dark {
            level = traits.accessibilityContrast == .high ? 0.88 : 0.73
        } else {
            level = traits.accessibilityContrast == .high ? 0.20 : 0.33
        }
        return UIColor(white: level, alpha: 1)
    })

    // Charts assign these positions to explicit category domains. Keep palette
    // order aligned with those domains when adding or rearranging series.
    static let chartColors: [Color] = [
        chartColor(light: (0.30, 0.38, 0), dark: (0.79, 0.87, 0.42)),
        accent,
        chartColor(light: (0, 0.42, 0.24), dark: (0.42, 0.90, 0.68)),
        chartColor(light: (0.45, 0.24, 0.57), dark: (0.85, 0.65, 1)),
        chartColor(light: (0, 0.35, 0.65), dark: (0.55, 0.79, 1))
    ]

    // Choose a repeatable series color from the palette rather than generating colors during each render.
    private static func chartColor(light: (CGFloat, CGFloat, CGFloat),
                                   dark: (CGFloat, CGFloat, CGFloat)) -> Color {
        Color(uiColor: UIColor { traits in
            let components = traits.userInterfaceStyle == .dark ? dark : light
            return UIColor(red: components.0, green: components.1, blue: components.2, alpha: 1)
        })
    }

    static let actionFill = Color(red: 0.60, green: 0.07, blue: 0.05)
    static let cardBackground = Color(uiColor: UIColor { traits in
        let level: CGFloat = traits.userInterfaceStyle == .dark ? 0.08 : 0.96
        return UIColor(white: level, alpha: 1)
    })
}

struct WorkshopButtonStyle: ButtonStyle {
    // Whether the button should use the stronger filled treatment.
    var prominent = false
    // Enabled state inherited from the surrounding control environment.
    @Environment(\.isEnabled) private var isEnabled

    // Render the supplied button label with the current enabled/pressed state, leaving action ownership
    // with Button.
    func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .multilineTextAlignment(.leading)
            .fixedSize(horizontal: false, vertical: true)
            .padding(.horizontal, 14)
            .padding(.vertical, 10)
            .frame(minWidth: 44, minHeight: 44, alignment: .leading)
            .foregroundStyle(!isEnabled ? WorkshopTheme.secondaryText : (prominent ? Color.white : WorkshopTheme.accent))
            .background(prominent && isEnabled ? WorkshopTheme.actionFill : WorkshopTheme.cardBackground,
                        in: RoundedRectangle(cornerRadius: 12))
            .overlay {
                RoundedRectangle(cornerRadius: 12)
                    .strokeBorder(!isEnabled ? WorkshopTheme.secondaryText : (prominent ? WorkshopTheme.actionFill : WorkshopTheme.accent), lineWidth: 1)
            }
            // Pressed feedback changes styling only. Read the environment's enabled state
            // so a disabled prominent action does not retain the enabled filled appearance.
            .opacity(isEnabled && configuration.isPressed ? 0.8 : 1)
    }
}
