import SwiftUI

public enum FlowTheme {
    public static let accent = Color(red: 0.22, green: 0.39, blue: 0.88)
    public static let coral = Color(red: 0.89, green: 0.35, blue: 0.29)
    public static let emerald = Color(red: 0.16, green: 0.62, blue: 0.44)
    public static let amber = Color(red: 0.86, green: 0.56, blue: 0.14)
    public static let violet = Color(red: 0.48, green: 0.34, blue: 0.82)

    public static func categoryColor(_ category: String) -> Color {
        switch category {
        case "核心专注": return accent
        case "专业精读": return violet
        case "方案设计": return coral
        case "日常事务": return emerald
        default:
            let palette = [accent, violet, coral, emerald, amber]
            let hash = abs(category.hashValue)
            return palette[hash % palette.count]
        }
    }

    public static func priorityColor(_ priority: TaskPriority) -> Color {
        switch priority {
        case .high: return coral
        case .medium: return accent
        case .low: return Color.secondary
        }
    }

    public static func heatmapColor(level: Int, colorScheme: ColorScheme) -> Color {
        switch level {
        case 0:
            return colorScheme == .dark
                ? Color.white.opacity(0.08)
                : Color.black.opacity(0.05)
        case 1:
            return accent.opacity(0.26)
        case 2:
            return accent.opacity(0.48)
        case 3:
            return accent.opacity(0.74)
        default:
            return accent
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
