import Foundation
#if canImport(UIKit)
import UIKit

public enum PDFReportService {
    /// Generates a vector monochrome A4 Focus Review PDF using Apple native UIGraphicsPDFRenderer.
    @MainActor
    public static func generateA4Report(
        profile: UserProfile,
        rangeTitle: String,
        snapshot: AnalyticsDashboardSnapshot,
        milestones: [CountdownMilestone],
        recentSessions: [FocusSession]
    ) -> URL? {
        let pageRect = CGRect(x: 0, y: 0, width: 595.2, height: 841.8) // Standard A4 @ 72 DPI
        let margin: CGFloat = 44.0
        let contentWidth = pageRect.width - margin * 2

        let format = UIGraphicsPDFRendererFormat()
        format.documentInfo = [
            kCGPDFContextTitle as String: "Flow 专注统计复盘报告 - \(rangeTitle)",
            kCGPDFContextAuthor as String: profile.displayName,
            kCGPDFContextCreator as String: "Flow iOS v0.6 Native"
        ]

        let renderer = UIGraphicsPDFRenderer(bounds: pageRect, format: format)
        let data = renderer.pdfData { ctx in
            ctx.beginPage()
            let cg = ctx.cgContext

            let inkBlack = UIColor(white: 0.08, alpha: 1.0)
            let inkSecondary = UIColor(white: 0.42, alpha: 1.0)
            let ruleGray = UIColor(white: 0.86, alpha: 1.0)
            let cardFill = UIColor(white: 0.96, alpha: 1.0)

            var y: CGFloat = margin

            // 1. Editorial Header
            let brandAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 10, weight: .bold),
                .foregroundColor: inkSecondary,
                .kern: 1.8
            ]
            NSString(string: "FLOW · APPLE NATIVE FOCUS REPORT").draw(at: CGPoint(x: margin, y: y), withAttributes: brandAttrs)
            y += 18

            let titleAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 24, weight: .bold),
                .foregroundColor: inkBlack
            ]
            NSString(string: "\(profile.displayName) · \(rangeTitle)复盘报告").draw(at: CGPoint(x: margin, y: y), withAttributes: titleAttrs)
            y += 32

            let dateFormatter = DateFormatter()
            dateFormatter.locale = Locale(identifier: "zh_CN")
            dateFormatter.dateFormat = "yyyy年M月d日 HH:mm"
            let badgeCount = profile.unlockedBadgeTimestamps.count
            let totalBadges = AchievementBadgeID.allCases.count
            let metaText = "通行证 ID：\(profile.flowID)   ·   已点亮徽章：\(badgeCount)/\(totalBadges)   ·   生成时间：\(dateFormatter.string(from: Date()))"
            let metaAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.monospacedDigitSystemFont(ofSize: 10.5, weight: .regular),
                .foregroundColor: inkSecondary
            ]
            NSString(string: metaText).draw(at: CGPoint(x: margin, y: y), withAttributes: metaAttrs)
            y += 22

            cg.setStrokeColor(inkBlack.cgColor)
            cg.setLineWidth(1.4)
            cg.move(to: CGPoint(x: margin, y: y))
            cg.addLine(to: CGPoint(x: margin + contentWidth, y: y))
            cg.strokePath()
            y += 22

            // 2. 4-Column KPI Grid
            let kpis: [(String, String)] = [
                ("累计心流时长", FlowTheme.formatDurationMinutes(snapshot.totalMinutesInRange)),
                ("有效专注轮次", "\(snapshot.sessionCountInRange) 次 (\(snapshot.completionRateText))"),
                ("连续专注天数", "\(snapshot.currentStreakDays) 天 (最高 \(snapshot.bestStreakDays) 天)"),
                ("黄金心流窗口", snapshot.peakWindowLabel)
            ]
            let boxGap: CGFloat = 10
            let boxW = (contentWidth - boxGap * 3) / 4.0
            let boxH: CGFloat = 62

            for (idx, item) in kpis.enumerated() {
                let bx = margin + CGFloat(idx) * (boxW + boxGap)
                let rect = CGRect(x: bx, y: y, width: boxW, height: boxH)
                let path = UIBezierPath(roundedRect: rect, cornerRadius: 8)
                cardFill.setFill()
                path.fill()

                let lblAttrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.systemFont(ofSize: 9.5, weight: .medium),
                    .foregroundColor: inkSecondary
                ]
                NSString(string: item.0).draw(at: CGPoint(x: bx + 10, y: y + 11), withAttributes: lblAttrs)

                let valAttrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.monospacedDigitSystemFont(ofSize: 13.5, weight: .bold),
                    .foregroundColor: inkBlack
                ]
                NSString(string: item.1).draw(
                    in: CGRect(x: bx + 10, y: y + 30, width: boxW - 16, height: 24),
                    withAttributes: valAttrs
                )
            }
            y += boxH + 26

            // 3. Category Breakdown
            let sectionTitleAttrs: [NSAttributedString.Key: Any] = [
                .font: UIFont.systemFont(ofSize: 13.5, weight: .bold),
                .foregroundColor: inkBlack
            ]
            NSString(string: "一、分类时间投入分布").draw(at: CGPoint(x: margin, y: y), withAttributes: sectionTitleAttrs)
            y += 24

            if snapshot.categoryStats.isEmpty {
                NSString(string: "当前统计周期暂无有效专注记录。").draw(at: CGPoint(x: margin, y: y), withAttributes: metaAttrs)
                y += 24
            } else {
                for stat in snapshot.categoryStats.prefix(6) {
                    let rowLabel = "\(stat.category)"
                    let rowValue = "\(FlowTheme.formatDurationMinutes(stat.minutes)) · \(Int(round(stat.percentage)))% (\(stat.sessionCount) 次)"
                    let rowAttrs: [NSAttributedString.Key: Any] = [
                        .font: UIFont.systemFont(ofSize: 11, weight: .semibold),
                        .foregroundColor: inkBlack
                    ]
                    NSString(string: rowLabel).draw(at: CGPoint(x: margin, y: y), withAttributes: rowAttrs)
                    let valSize = NSString(string: rowValue).size(withAttributes: metaAttrs)
                    NSString(string: rowValue).draw(
                        at: CGPoint(x: margin + contentWidth - valSize.width, y: y),
                        withAttributes: metaAttrs
                    )
                    y += 17

                    let trackRect = CGRect(x: margin, y: y, width: contentWidth, height: 7)
                    UIBezierPath(roundedRect: trackRect, cornerRadius: 3.5).fill(using: ruleGray)

                    let fillWidth = max(6, contentWidth * CGFloat(min(100.0, stat.percentage) / 100.0))
                    let fillRect = CGRect(x: margin, y: y, width: fillWidth, height: 7)
                    UIBezierPath(roundedRect: fillRect, cornerRadius: 3.5).fill(using: inkBlack)
                    y += 18
                }
            }

            y += 10

            // 4. Milestones Countdown Section
            if !milestones.isEmpty {
                NSString(string: "二、目标节点与倒数日").draw(at: CGPoint(x: margin, y: y), withAttributes: sectionTitleAttrs)
                y += 22
                let dayFmt = DateFormatter()
                dayFmt.dateFormat = "yyyy-MM-dd"

                for ms in milestones.prefix(4) {
                    let days = ms.daysRemaining()
                    let badge = days >= 0 ? "剩余 \(days) 天" : "已过 \(abs(days)) 天"
                    let line = "• \(ms.title)（目标日：\(dayFmt.string(from: ms.targetDate))） — \(badge)"
                    let lineAttrs: [NSAttributedString.Key: Any] = [
                        .font: UIFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium),
                        .foregroundColor: inkBlack
                    ]
                    NSString(string: line).draw(at: CGPoint(x: margin + 4, y: y), withAttributes: lineAttrs)
                    y += 19
                }
                y += 10
            }

            // 5. Recent Focus Sessions & Reflections
            NSString(string: milestones.isEmpty ? "二、近期专注流水与复盘记录" : "三、近期专注流水与复盘记录")
                .draw(at: CGPoint(x: margin, y: y), withAttributes: sectionTitleAttrs)
            y += 22

            let timeFmt = DateFormatter()
            timeFmt.dateFormat = "MM-dd HH:mm"

            for session in recentSessions.prefix(10) where y < pageRect.height - 80 {
                let mins = max(1, Int(round(Double(session.durationSeconds) / 60.0)))
                let stars = session.focusRating.map { String(repeating: "★", count: $0) } ?? ""
                let manualTag = session.isManualEntry ? "[补录] " : ""
                let headerLine = "\(timeFmt.string(from: session.startedAt))  |  \(manualTag)\(session.taskTitleSnapshot)  [\(session.categorySnapshot) · \(mins) 分钟] \(stars)"
                let itemAttrs: [NSAttributedString.Key: Any] = [
                    .font: UIFont.monospacedDigitSystemFont(ofSize: 10.5, weight: .medium),
                    .foregroundColor: inkBlack
                ]
                NSString(string: headerLine).draw(
                    in: CGRect(x: margin, y: y, width: contentWidth, height: 16),
                    withAttributes: itemAttrs
                )
                y += 16

                if !session.reflectionNote.isEmpty {
                    let noteLine = "   复盘：\(session.reflectionNote)"
                    NSString(string: noteLine).draw(
                        in: CGRect(x: margin, y: y, width: contentWidth, height: 15),
                        withAttributes: metaAttrs
                    )
                    y += 16
                }

                cg.setStrokeColor(ruleGray.cgColor)
                cg.setLineWidth(0.6)
                cg.move(to: CGPoint(x: margin, y: y + 3))
                cg.addLine(to: CGPoint(x: margin + contentWidth, y: y + 3))
                cg.strokePath()
                y += 9
            }

            // Footer
            let footerY = pageRect.height - margin + 8
            let footerText = "Generated offline by Flow v0.6 · Apple Native SwiftUI Monochrome Flat & 16-Badge Edition"
            NSString(string: footerText).draw(at: CGPoint(x: margin, y: footerY), withAttributes: metaAttrs)
        }

        let fileURL = FileManager.default.temporaryDirectory.appendingPathComponent("Flow-Focus-Report.pdf")
        do {
            try data.write(to: fileURL, options: [.atomic])
            return fileURL
        } catch {
            return nil
        }
    }
}

private extension UIBezierPath {
    func fill(using color: UIColor) {
        color.setFill()
        self.fill()
    }
}
#endif
