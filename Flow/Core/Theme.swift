import SwiftUI
#if canImport(UIKit)
import UIKit
#endif

public enum FlowTheme {
    /// Primary monochrome ink accent (Obsidian black in Light Mode, Pure snow white in Dark Mode via Asset Catalog)
    public static let accent = Color("AccentColor")

    /// Foreground color placed on top of primary monochrome filled surfaces
    public static var invertedForeground: Color {
        #if canImport(UIKit)
        return Color(uiColor: .systemBackground)
        #else
        return Color.white
        #endif
    }

    /// Subtle Apple semantic accents for status indicators, statutory badges & multi-series charts
    #if canImport(UIKit)
    public static let inkBlue = Color(uiColor: .systemBlue)
    public static let coral = Color(uiColor: .systemRed)
    public static let emerald = Color(uiColor: .systemGreen)
    public static let amber = Color(uiColor: .systemOrange)
    public static let slate = Color(uiColor: .systemIndigo)
    #else
    public static let inkBlue = Color.blue
    public static let coral = Color.red
    public static let emerald = Color.green
    public static let amber = Color.orange
    public static let slate = Color.indigo
    #endif

    public static func categoryColor(_ category: String) -> Color {
        switch category {
        case "核心专注": return Color.primary
        case "专业精读": return slate
        case "方案设计": return inkBlue
        case "日常事务": return emerald
        default:
            let palette: [Color] = [inkBlue, slate, emerald, amber, coral]
            let hash = abs(category.hashValue)
            return palette[hash % palette.count]
        }
    }

    public static func priorityColor(_ priority: TaskPriority) -> Color {
        switch priority {
        case .high: return coral
        case .medium: return Color.primary
        case .low: return Color.secondary
        }
    }

    /// Monochrome high-contrast heatmap scale matching Light & Dark appearances
    public static func heatmapColor(level: Int, colorScheme: ColorScheme) -> Color {
        let base = colorScheme == .dark ? Color.white : Color.black
        switch level {
        case 0:
            return base.opacity(colorScheme == .dark ? 0.08 : 0.05)
        case 1:
            return base.opacity(0.22)
        case 2:
            return base.opacity(0.44)
        case 3:
            return base.opacity(0.70)
        default:
            return base.opacity(0.94)
        }
    }

    public static func formatClock(_ totalSeconds: Int) -> String {
        let clamped = max(0, totalSeconds)
        let hrs = clamped / 3600
        let mins = (clamped % 3600) / 60
        let secs = clamped % 60
        if hrs > 0 {
            return String(format: "%d:%02d:%02d", hrs, mins, secs)
        }
        return String(format: "%02d:%02d", mins, secs)
    }

    public static func formatDurationMinutes(_ minutes: Int) -> String {
        if minutes < 60 {
            return "\(minutes) 分钟"
        }
        let hrs = minutes / 60
        let rem = minutes % 60
        if rem == 0 {
            return "\(hrs) 小时"
        }
        return "\(hrs) 小时 \(rem) 分"
    }
}

// MARK: - Unified Pure Flat Settings Row Icon Container (v0.5+)

/// Uniform 28x28pt continuous rounded-square flat icon container used across 100% of Settings rows.
public struct FlowSettingsRowIcon: View {
    public let symbolName: String
    public var tint: Color
    public var isDestructive: Bool

    public init(_ symbolName: String, tint: Color = .primary, isDestructive: Bool = false) {
        self.symbolName = symbolName
        self.tint = tint
        self.isDestructive = isDestructive
    }

    public var body: some View {
        let resolvedColor = isDestructive ? FlowTheme.coral : tint
        ZStack {
            RoundedRectangle(cornerRadius: 7, style: .continuous)
                .fill(resolvedColor.opacity(isDestructive ? 0.13 : 0.08))
                .frame(width: 28, height: 28)
            Image(systemName: symbolName)
                .font(.system(size: 13.5, weight: .semibold))
                .foregroundStyle(resolvedColor)
        }
    }
}

// MARK: - Pure Flat Content Design System (Matching To-Do & Me Pages)
// Note: Native Apple Liquid Glass is strictly reserved for the top NavigationStack toolbar action buttons
// and the bottom TabView / tabViewBottomAccessory. All in-page content uses crisp, zero-blur flat surfaces.

public struct FlowFlatPrimaryButtonStyle: ButtonStyle {
    public var cornerRadius: CGFloat

    public init(cornerRadius: CGFloat = 12) {
        self.cornerRadius = cornerRadius
    }

    public func makeBody(configuration: Configuration) -> some View {
        configuration.label
            .foregroundStyle(FlowTheme.invertedForeground)
            .background(
                Color.primary.opacity(configuration.isPressed ? 0.82 : 1.0),
                in: RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
            )
            .scaleEffect(configuration.isPressed ? 0.988 : 1.0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }
}

public struct FlowFlatSecondaryButtonStyle: ButtonStyle {
    public var cornerRadius: CGFloat

    public init(cornerRadius: CGFloat = 12) {
        self.cornerRadius = cornerRadius
    }

    public func makeBody(configuration: Configuration) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        configuration.label
            .foregroundStyle(.primary)
            .background(
                flatSurfaceFill.opacity(configuration.isPressed ? 0.72 : 1.0),
                in: shape
            )
            .overlay(
                shape.strokeBorder(Color.primary.opacity(0.09), lineWidth: 0.6)
            )
            .scaleEffect(configuration.isPressed ? 0.988 : 1.0)
            .animation(.easeOut(duration: 0.12), value: configuration.isPressed)
    }

    private var flatSurfaceFill: Color {
        #if canImport(UIKit)
        return Color(uiColor: .secondarySystemGroupedBackground)
        #else
        return Color.gray.opacity(0.14)
        #endif
    }
}

public extension View {
    /// Crisp flat card matching the `.insetGrouped` rows of To-Do & Me (zero blur, zero offscreen compositing).
    @ViewBuilder
    func flowFlatCard(cornerRadius: CGFloat = 14, hasBorder: Bool = true) -> some View {
        let shape = RoundedRectangle(cornerRadius: cornerRadius, style: .continuous)
        #if canImport(UIKit)
        self
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: shape)
            .overlay {
                if hasBorder {
                    shape.strokeBorder(Color.primary.opacity(0.06), lineWidth: 0.5)
                }
            }
        #else
        self
            .background(Color.gray.opacity(0.12), in: shape)
            .overlay {
                if hasBorder {
                    shape.strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
                }
            }
        #endif
    }

    /// Crisp flat capsule pill matching To-Do & Me flat tags (zero blur).
    @ViewBuilder
    func flowFlatCapsule(hasBorder: Bool = true) -> some View {
        #if canImport(UIKit)
        self
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: Capsule())
            .overlay {
                if hasBorder {
                    Capsule().strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
                }
            }
        #else
        self
            .background(Color.gray.opacity(0.12), in: Capsule())
            .overlay {
                if hasBorder {
                    Capsule().strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.5)
                }
            }
        #endif
    }

    /// Pure flat monochrome primary filled button style.
    func flowFlatPrimaryButton(cornerRadius: CGFloat = 12) -> some View {
        self.buttonStyle(FlowFlatPrimaryButtonStyle(cornerRadius: cornerRadius))
    }

    /// Pure flat secondary card-surface button style.
    func flowFlatSecondaryButton(cornerRadius: CGFloat = 12) -> some View {
        self.buttonStyle(FlowFlatSecondaryButtonStyle(cornerRadius: cornerRadius))
    }
}

/// Vector SwiftUI rendition of Flow's monochrome chronograph + TimeBlock icon for Light & Dark previews
public struct FlowMonochromeIconPreview: View {
    public var forceDark: Bool?
    public var size: CGFloat = 68

    @Environment(\.colorScheme) private var systemScheme

    public init(forceDark: Bool? = nil, size: CGFloat = 68) {
        self.forceDark = forceDark
        self.size = size
    }

    private var isDark: Bool {
        forceDark ?? (systemScheme == .dark)
    }

    public var body: some View {
        let bgTop = isDark ? Color(white: 0.10) : Color(white: 0.99)
        let bgBottom = isDark ? Color(white: 0.04) : Color(white: 0.93)
        let fg = isDark ? Color(white: 0.97) : Color(white: 0.06)

        Canvas { context, canvasSize in
            let w = canvasSize.width
            let c = CGPoint(x: w * 0.5, y: w * 0.5)
            let outerR = w * 0.373
            let mainR = w * 0.238
            let strokeW = w * 0.074

            var outerCircle = Path()
            outerCircle.addArc(center: c, radius: outerR, startAngle: .degrees(0), endAngle: .degrees(360), clockwise: false)
            context.stroke(outerCircle, with: .color(fg.opacity(0.14)), lineWidth: max(1, w * 0.005))

            var track = Path()
            track.addArc(center: c, radius: mainR, startAngle: .degrees(0), endAngle: .degrees(360), clockwise: false)
            context.stroke(track, with: .color(fg.opacity(0.09)), lineWidth: strokeW)

            var arc = Path()
            arc.addArc(center: c, radius: mainR, startAngle: .degrees(-86), endAngle: .degrees(162), clockwise: false)
            context.stroke(arc, with: .color(fg), style: StrokeStyle(lineWidth: strokeW, lineCap: .round))

            let blockAngle = -136.0 * Double.pi / 180.0
            let bx = c.x + CGFloat(cos(blockAngle)) * mainR
            let by = c.y + CGFloat(sin(blockAngle)) * mainR
            let bSize = w * 0.102
            let bRect = CGRect(x: bx - bSize / 2, y: by - bSize / 2, width: bSize, height: bSize)
            context.fill(Path(roundedRect: bRect, cornerRadius: bSize * 0.25), with: .color(fg))

            var hand = Path()
            hand.move(to: c)
            let hAngle = -40.0 * Double.pi / 180.0
            hand.addLine(to: CGPoint(x: c.x + CGFloat(cos(hAngle)) * (w * 0.115), y: c.y + CGFloat(sin(hAngle)) * (w * 0.115)))
            context.stroke(hand, with: .color(fg), style: StrokeStyle(lineWidth: w * 0.032, lineCap: .round))

            let dotR = w * 0.031
            let dotRect = CGRect(x: c.x - dotR, y: c.y - dotR, width: dotR * 2, height: dotR * 2)
            context.fill(Path(ellipseIn: dotRect), with: .color(fg))
        }
        .frame(width: size, height: size)
        .background(
            LinearGradient(colors: [bgTop, bgBottom], startPoint: .topLeading, endPoint: .bottomTrailing)
        )
        .clipShape(RoundedRectangle(cornerRadius: size * 0.225, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: size * 0.225, style: .continuous)
                .strokeBorder(Color.primary.opacity(0.12), lineWidth: 0.8)
        )
    }
}
