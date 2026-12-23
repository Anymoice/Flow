import Foundation

public struct ParsedQuickTaskDraft: Equatable, Sendable {
    public var cleanTitle: String
    public var category: String?
    public var priority: TaskPriority?
    public var isUrgent: Bool
    public var estimatedPomodoros: Int?
    public var recurrence: TaskRecurrenceRule
    public var detectedDate: Date?
    public var hasExplicitTime: Bool

    public init(
        cleanTitle: String,
        category: String? = nil,
        priority: TaskPriority? = nil,
        isUrgent: Bool = false,
        estimatedPomodoros: Int? = nil,
        recurrence: TaskRecurrenceRule = .none,
        detectedDate: Date? = nil,
        hasExplicitTime: Bool = false
    ) {
        self.cleanTitle = cleanTitle
        self.category = category
        self.priority = priority
        self.isUrgent = isUrgent
        self.estimatedPomodoros = estimatedPomodoros
        self.recurrence = recurrence
        self.detectedDate = detectedDate
        self.hasExplicitTime = hasExplicitTime
    }

    public var hasExtractedMetadata: Bool {
        category != nil ||
        priority != nil ||
        isUrgent ||
        estimatedPomodoros != nil ||
        recurrence != .none ||
        detectedDate != nil
    }

    public func previewChips(calendar: Calendar = .current) -> [String] {
        var chips: [String] = []
        if let cat = category {
            chips.append("#\(cat)")
        }
        if let prio = priority {
            chips.append(prio.label)
        }
        if isUrgent {
            chips.append("紧急")
        }
        if let pomos = estimatedPomodoros {
            chips.append("\(pomos) 番茄")
        }
        if recurrence != .none {
            chips.append("重复:\(recurrence.label)")
        }
        if let dt = detectedDate {
            let f = DateFormatter()
            f.locale = Locale(identifier: "zh_CN")
            f.timeZone = calendar.timeZone
            f.dateFormat = hasExplicitTime ? "M月d日 HH:mm (自动排期)" : "M月d日"
            chips.append(f.string(from: dt))
        }
        return chips
    }
}

public enum NaturalLanguageTaskParser {
    /// Parses natural language quick-add strings using Apple Foundation NSDataDetector + structured Chinese/symbol tokens.
    /// Supports expressions like: "明天下午3点 城市总体规划快题演练 #方案设计 !高优 3番茄 @每周"
    public static func parse(
        _ rawInput: String,
        focusMinutesPerPomodoro: Int = 25,
        referenceDate: Date = Date(),
        calendar: Calendar = .current
    ) -> ParsedQuickTaskDraft {
        var working = rawInput.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !working.isEmpty else {
            return ParsedQuickTaskDraft(cleanTitle: "")
        }

        var extractedCategory: String?
        var extractedPriority: TaskPriority?
        var extractedUrgent = false
        var extractedPomos: Int?
        var extractedRecurrence: TaskRecurrenceRule = .none
        var detectedDate: Date?
        var hasExplicitTime = false

        // 1. Extract #Category tag
        if let catMatch = firstMatch(pattern: "#([^\\s#]+)", in: working),
           catMatch.ranges.count >= 2,
           let groupRange = Range(catMatch.ranges[1], in: working),
           let fullRange = Range(catMatch.ranges[0], in: working) {
            let catName = String(working[groupRange]).trimmingCharacters(in: .punctuationCharacters)
            if !catName.isEmpty {
                extractedCategory = catName
                working.removeSubrange(fullRange)
            }
        }

        // 2. Extract Recurrence (@每天 / 每天 / 每个工作日 / 每周)
        let recurrencePatterns: [(String, TaskRecurrenceRule)] = [
            ("@?每(个)?工作日", .weekdays),
            ("@?每天|@?每日", .daily),
            ("@?每周", .weekly)
        ]
        for (pat, rule) in recurrencePatterns {
            if let m = firstMatch(pattern: pat, in: working),
               let r = Range(m.ranges[0], in: working) {
                extractedRecurrence = rule
                working.removeSubrange(r)
                break
            }
        }

        // 3. Extract Pomodoro count or duration ("3番茄", "3个番茄", "4p", "90分钟")
        if let pomoMatch = firstMatch(pattern: "(\\d{1,2})\\s*(?:个)?(?:番茄|pomo|P|p)(?![a-zA-Z])", in: working),
           pomoMatch.ranges.count >= 2,
           let numRange = Range(pomoMatch.ranges[1], in: working),
           let fullRange = Range(pomoMatch.ranges[0], in: working),
           let val = Int(working[numRange]) {
            extractedPomos = max(1, min(16, val))
            working.removeSubrange(fullRange)
        } else if let minMatch = firstMatch(pattern: "(\\d{2,3})\\s*分钟", in: working),
                  minMatch.ranges.count >= 2,
                  let numRange = Range(minMatch.ranges[1], in: working),
                  let fullRange = Range(minMatch.ranges[0], in: working),
                  let mins = Int(working[numRange]) {
            let unit = max(15, focusMinutesPerPomodoro)
            extractedPomos = max(1, min(16, Int(ceil(Double(mins) / Double(unit)))))
            working.removeSubrange(fullRange)
        }

        // 4. Extract Priority & Urgency markers ("!!", "!高优", "!重要", "!紧急", "!低优", trailing "!")
        let priorityRules: [(String, TaskPriority?, Bool)] = [
            ("!!+|!紧急|紧急", .high, true),
            ("!高优|!重要|高优先级|高优", .high, false),
            ("!低优|低优先级", .low, false),
            ("(?:^|\\s)!(?=\\s|$)", .high, false)
        ]
        for (pat, prio, urg) in priorityRules {
            if let m = firstMatch(pattern: pat, in: working),
               let r = Range(m.ranges[0], in: working) {
                if let p = prio { extractedPriority = p }
                if urg { extractedUrgent = true }
                working.removeSubrange(r)
                break
            }
        }

        // 5. Parse Chinese relative day + clock time ("今天/明天/后天/今晚 + 上午/下午/晚上 + HH:mm / H点半 / H点")
        var dayOffset: Int?
        let dayTokens: [(String, Int, Int?)] = [
            ("今晚|今天晚上", 0, 20),
            ("明晚|明天晚上", 1, 20),
            ("今天|今日", 0, nil),
            ("明天|明日", 1, nil),
            ("后天", 2, nil)
        ]
        var impliedEveningHour: Int?
        for (pat, offset, defaultHr) in dayTokens {
            if let m = firstMatch(pattern: pat, in: working),
               let r = Range(m.ranges[0], in: working) {
                dayOffset = offset
                impliedEveningHour = defaultHr
                working.removeSubrange(r)
                break
            }
        }

        // Explicit clock expressions: "下午3点半", "上午9:30", "14:30", "15点"
        if let timeMatch = firstMatch(
            pattern: "(上午|早上|中午|下午|傍晚|晚上)?\\s*(\\d{1,2})(?:[:：点时](\\d{1,2}|半)?)\\s*分?",
            in: working
        ),
           timeMatch.ranges.count >= 3,
           let hrRange = Range(timeMatch.ranges[2], in: working),
           let fullRange = Range(timeMatch.ranges[0], in: working),
           var hour = Int(working[hrRange]) {
            let rawMatched = String(working[fullRange])
            // Ensure it actually had a time separator (: / 点 / 时)
            if rawMatched.contains(":") || rawMatched.contains("：") || rawMatched.contains("点") || rawMatched.contains("时") {
                var period = ""
                if timeMatch.ranges[1].location != NSNotFound,
                   let pRange = Range(timeMatch.ranges[1], in: working) {
                    period = String(working[pRange])
                }
                var minute = 0
                if timeMatch.ranges.count >= 4,
                   timeMatch.ranges[3].location != NSNotFound,
                   let mRange = Range(timeMatch.ranges[3], in: working) {
                    let minToken = String(working[mRange])
                    if minToken == "半" {
                        minute = 30
                    } else if let parsedMin = Int(minToken) {
                        minute = min(59, max(0, parsedMin))
                    }
                }

                if (period == "下午" || period == "傍晚" || period == "晚上" || impliedEveningHour != nil) && hour < 12 {
                    hour += 12
                } else if period == "中午" && hour < 11 {
                    hour += 12
                }
                hour = min(23, max(0, hour))

                let targetDayBase = calendar.date(
                    byAdding: .day,
                    value: dayOffset ?? 0,
                    to: calendar.startOfDay(for: referenceDate)
                ) ?? referenceDate
                detectedDate = calendar.date(bySettingHour: hour, minute: minute, second: 0, of: targetDayBase)
                hasExplicitTime = true
                working.removeSubrange(fullRange)
            }
        }

        // 6. Fallback to Apple native NSDataDetector for dates ("12月28日 10:00", "next Friday", "2026-12-30")
        if detectedDate == nil {
            if let off = dayOffset {
                let base = calendar.date(
                    byAdding: .day,
                    value: off,
                    to: calendar.startOfDay(for: referenceDate)
                ) ?? referenceDate
                if let eveningHr = impliedEveningHour {
                    detectedDate = calendar.date(bySettingHour: eveningHr, minute: 0, second: 0, of: base)
                    hasExplicitTime = true
                } else {
                    detectedDate = base
                }
            } else if let detector = try? NSDataDetector(types: NSTextCheckingResult.CheckingType.date.rawValue) {
                let nsRange = NSRange(working.startIndex..<working.endIndex, in: working)
                if let match = detector.firstMatch(in: working, options: [], range: nsRange),
                   let foundDate = match.date,
                   let swiftRange = Range(match.range, in: working) {
                    let snippet = String(working[swiftRange])
                    detectedDate = foundDate
                    hasExplicitTime = snippet.contains(":") || snippet.contains("：") || snippet.contains("点") || snippet.lowercased().contains("am") || snippet.lowercased().contains("pm")
                    working.removeSubrange(swiftRange)
                }
            }
        }

        let collapsedTitle = working
            .components(separatedBy: .whitespacesAndNewlines)
            .filter { !$0.isEmpty }
            .joined(separator: " ")
            .trimmingCharacters(in: CharacterSet(charactersIn: "，,。；;-— "))

        let finalTitle = collapsedTitle.isEmpty
            ? rawInput.trimmingCharacters(in: .whitespacesAndNewlines)
            : collapsedTitle

        return ParsedQuickTaskDraft(
            cleanTitle: finalTitle,
            category: extractedCategory,
            priority: extractedPriority,
            isUrgent: extractedUrgent,
            estimatedPomodoros: extractedPomos,
            recurrence: extractedRecurrence,
            detectedDate: detectedDate,
            hasExplicitTime: hasExplicitTime
        )
    }

    private struct RegexMatchResult {
        let ranges: [NSRange]
    }

    private static func firstMatch(pattern: String, in text: String) -> RegexMatchResult? {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: []) else { return nil }
        let full = NSRange(text.startIndex..<text.endIndex, in: text)
        guard let match = regex.firstMatch(in: text, options: [], range: full) else { return nil }
        let ranges = (0..<match.numberOfRanges).map { match.range(at: $0) }
        return RegexMatchResult(ranges: ranges)
    }
}
