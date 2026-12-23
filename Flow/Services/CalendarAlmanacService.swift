import Foundation

public enum HolidayDisplayMode: String, Codable, CaseIterable, Identifiable, Sendable {
    case chineseOnly
    case westernOnly
    case both
    case off

    public var id: String { rawValue }

    public var label: String {
        switch self {
        case .chineseOnly: return "中国节日"
        case .westernOnly: return "西方节日"
        case .both: return "中西方合并"
        case .off: return "关闭节日"
        }
    }

    public var shortLabel: String {
        switch self {
        case .chineseOnly: return "中节"
        case .westernOnly: return "西节"
        case .both: return "中外"
        case .off: return "无节日"
        }
    }
}

public enum StatutoryDayStatus: String, Codable, Equatable, Sendable {
    case rest
    case makeupWork

    public var badgeText: String {
        switch self {
        case .rest: return "休"
        case .makeupWork: return "班"
        }
    }
}

public struct ChineseAlmanacDetail: Equatable, Sendable {
    public let lunarMonthDayText: String
    public let lunarShortDayText: String
    public let yearGanzhiAndZodiac: String
    public let monthGanzhi: String
    public let dayGanzhi: String
    public let dutyTwelveOfficer: String
    public let solarTermOnDay: String?
    public let auspiciousItems: [String]
    public let inauspiciousItems: [String]
    public let clashAndShaText: String
    public let luckyDirectionsText: String
    public let pengzuTabooText: String
}

public struct DayCulturalSummary: Equatable, Sendable {
    public let year: Int
    public let month: Int
    public let day: Int
    public let chineseHolidays: [String]
    public let westernHolidays: [String]
    public let solarTerm: String?
    public let statutoryStatus: StatutoryDayStatus?
    public let almanac: ChineseAlmanacDetail

    /// Concise subtitle displayed beneath the day number inside Week & Month Calendar cells.
    public func cellSubtitle(mode: HolidayDisplayMode, showAlmanacLunarFallback: Bool) -> String? {
        switch mode {
        case .chineseOnly:
            if let first = chineseHolidays.first { return first }
            if let term = solarTerm { return term }
            return showAlmanacLunarFallback ? almanac.lunarShortDayText : nil
        case .westernOnly:
            return westernHolidays.first
        case .both:
            if let cn = chineseHolidays.first { return cn }
            if let term = solarTerm { return term }
            if let ws = westernHolidays.first { return ws }
            return showAlmanacLunarFallback ? almanac.lunarShortDayText : nil
        case .off:
            return showAlmanacLunarFallback ? almanac.lunarShortDayText : nil
        }
    }

    public func hasPrimaryHoliday(in mode: HolidayDisplayMode) -> Bool {
        switch mode {
        case .chineseOnly:
            return !chineseHolidays.isEmpty || solarTerm != nil
        case .westernOnly:
            return !westernHolidays.isEmpty
        case .both:
            return !chineseHolidays.isEmpty || !westernHolidays.isEmpty || solarTerm != nil
        case .off:
            return false
        }
    }

    public func visibleHolidays(in mode: HolidayDisplayMode) -> [String] {
        var list: [String] = []
        switch mode {
        case .chineseOnly:
            list.append(contentsOf: chineseHolidays)
            if let term = solarTerm, !list.contains(term) { list.append("节气·\(term)") }
        case .westernOnly:
            list.append(contentsOf: westernHolidays)
        case .both:
            list.append(contentsOf: chineseHolidays)
            if let term = solarTerm, !list.contains(term) { list.append("节气·\(term)") }
            for w in westernHolidays where !list.contains(w) { list.append(w) }
        case .off:
            break
        }
        return list
    }
}

/// Offline high-speed Cultural Calendar, Chinese/Western Holidays, State Council Statutory Schedule & Traditional Almanac Engine.
public enum CalendarAlmanacService {
    private static let cacheLock = NSLock()
    private static var dayCache: [Int: DayCulturalSummary] = [:]

    private static let heavenlyStems = ["甲", "乙", "丙", "丁", "戊", "己", "庚", "辛", "壬", "癸"]
    private static let earthlyBranches = ["子", "丑", "寅", "卯", "辰", "巳", "午", "未", "申", "酉", "戌", "亥"]
    private static let zodiacAnimals = ["鼠", "牛", "虎", "兔", "龙", "蛇", "马", "羊", "猴", "鸡", "狗", "猪"]
    private static let shaDirections = ["南", "东", "北", "西", "南", "东", "北", "西", "南", "东", "北", "西"]

    private static let lunarMonthNames = [
        "正月", "二月", "三月", "四月", "五月", "六月",
        "七月", "八月", "九月", "十月", "冬月", "腊月"
    ]
    private static let lunarDayNames = [
        "初一", "初二", "初三", "初四", "初五", "初六", "初七", "初八", "初九", "初十",
        "十一", "十二", "十三", "十四", "十五", "十六", "十七", "十八", "十九", "二十",
        "廿一", "廿二", "廿三", "廿四", "廿五", "廿六", "廿七", "廿八", "廿九", "三十"
    ]

    private static let jianchuOfficers = ["建", "除", "满", "平", "定", "执", "破", "危", "成", "收", "开", "闭"]

    private static let jianchuRules: [(yi: [String], ji: [String])] = [
        (["研学", "规划", "出行", "拜访"], ["动土", "开仓"]),         // 建
        (["扫舍", "复盘", "解除", "求医"], ["远行", "赴任"]),         // 除
        (["祈福", "签约", "纳财", "修造"], ["栽种", "安葬"]),         // 满
        (["修整", "收纳", "涂泥", "平治"], ["开市", "远行"]),         // 平
        (["专注", "立券", "会友", "安床"], ["词讼", "出行"]),         // 定
        (["捕捉", "立约", "祭祀", "营造"], ["移徙", "远游"]),         // 执
        (["破屋", "拆解", "求医", "治病"], ["签约", "嫁娶", "开市"]),   // 破
        (["静修", "安床", "审慎", "祭祀"], ["登高", "行船", "动土"]),   // 危
        (["入学", "开市", "签约", "搬迁"], ["词讼", "争执"]),         // 成
        (["纳财", "归档", "收获", "储蓄"], ["安葬", "远行"]),         // 收
        (["研学", "开市", "出行", "入宅"], ["安葬", "动土"]),         // 开
        (["闭关", "筑堤", "补垣", "收藏"], ["开市", "出行", "求医"])    // 闭
    ]

    private static let stemPengzu = [
        "甲不开仓", "乙不栽植", "丙不修灶", "丁不剃头", "戊不受田",
        "己不破券", "庚不经络", "辛不合酱", "壬不泱水", "癸不词讼"
    ]
    private static let branchPengzu = [
        "子不问卜", "丑不冠带", "寅不祭祀", "卯不穿井", "辰不哭泣", "巳不远行",
        "午不苫盖", "未不服药", "申不安床", "酉不会客", "戌不吃犬", "亥不嫁娶"
    ]
    private static let joyDirections = ["东北", "西北", "西南", "正南", "东南", "东北", "西北", "西南", "正南", "东南"]
    private static let wealthDirections = ["东北", "东北", "正西", "正西", "正北", "正北", "正东", "正东", "正南", "正南"]

    // MARK: - Official State Council Statutory Holiday & Makeup Workday Tables (2026 & 2027)
    // Grounded in State Council Circulars 国办发明电〔2025〕7号 (2026) and 国办发明电〔2026〕10号 (2027).

    private static let statutoryRestDays: Set<Int> = {
        var s = Set<Int>()
        func addRange(_ y: Int, _ m: Int, _ dStart: Int, _ dEnd: Int) {
            for d in dStart...dEnd { s.insert(y * 10_000 + m * 100 + d) }
        }
        // 2026 Official Rest Days
        addRange(2026, 1, 1, 3)     // 元旦 1.1-1.3
        addRange(2026, 2, 15, 23)   // 春节 2.15-2.23 (9天)
        addRange(2026, 4, 4, 6)     // 清明 4.4-4.6
        addRange(2026, 5, 1, 5)     // 劳动节 5.1-5.5
        addRange(2026, 6, 19, 21)   // 端午 6.19-6.21
        addRange(2026, 9, 25, 27)   // 中秋 9.25-9.27
        addRange(2026, 10, 1, 7)    // 国庆 10.1-10.7

        // 2027 Official Rest Days
        addRange(2027, 1, 1, 3)     // 元旦 1.1-1.3
        addRange(2027, 2, 5, 13)    // 春节 2.5(除夕)-2.13 (9天)
        addRange(2027, 4, 3, 5)     // 清明 4.3-4.5
        addRange(2027, 5, 1, 5)     // 劳动节 5.1-5.5
        addRange(2027, 6, 9, 9)     // 端午 6.9
        addRange(2027, 9, 15, 15)   // 中秋 9.15
        addRange(2027, 10, 1, 7)    // 国庆 10.1-10.7
        return s
    }()

    private static let statutoryMakeupWorkdays: Set<Int> = [
        // 2026 Official Makeup Workdays ("班")
        2026_01_04, // 元旦调休 (周日)
        2026_02_14, // 春节前调休 (周六)
        2026_02_28, // 春节后调休 (周六)
        2026_05_09, // 劳动节调休 (周六)
        2026_09_20, // 国庆前调休 (周日)
        2026_10_10, // 国庆后调休 (周六)

        // 2027 Official Makeup Workdays ("班")
        2027_01_31, // 春节前调休 (周日)
        2027_02_14, // 春节后调休 (周日)
        2027_05_08, // 劳动节调休 (周六)
        2027_09_26, // 国庆前调休 (周日)
        2027_10_09  // 国庆后调休 (周六)
    ]

    public static func statutoryStatus(for date: Date, calendar: Calendar = .current) -> StatutoryDayStatus? {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        guard let y = comps.year, let m = comps.month, let d = comps.day else { return nil }
        return statutoryStatus(year: y, month: m, day: d)
    }

    public static func statutoryStatus(year: Int, month: Int, day: Int) -> StatutoryDayStatus? {
        let key = year * 10_000 + month * 100 + day
        if statutoryRestDays.contains(key) { return .rest }
        if statutoryMakeupWorkdays.contains(key) { return .makeupWork }
        return nil
    }

    /// Returns true if the given day is an effective working day (honoring statutory rest & weekend makeup workdays when enabled).
    public static func isEffectiveWorkday(
        _ date: Date,
        respectChineseStatutory: Bool,
        calendar: Calendar = .current
    ) -> Bool {
        if respectChineseStatutory, let stat = statutoryStatus(for: date, calendar: calendar) {
            return stat == .makeupWork
        }
        let wd = calendar.component(.weekday, from: date)
        return wd >= 2 && wd <= 6
    }

    // MARK: - O(1) Cached Full Cultural Summary Lookup

    public static func summary(for date: Date, calendar: Calendar = .current) -> DayCulturalSummary {
        let comps = calendar.dateComponents([.year, .month, .day], from: date)
        let y = comps.year ?? 2026
        let m = comps.month ?? 1
        let d = comps.day ?? 1
        let key = y * 10_000 + m * 100 + d

        cacheLock.lock()
        if let hit = dayCache[key] {
            cacheLock.unlock()
            return hit
        }
        cacheLock.unlock()

        let normalizedDate = calendar.date(from: DateComponents(year: y, month: m, day: d, hour: 12)) ?? date
        let built = computeSummary(for: normalizedDate, year: y, month: m, day: d, gregorian: calendar)

        cacheLock.lock()
        if dayCache.count > 1500 {
            dayCache.removeAll(keepingCapacity: true)
        }
        dayCache[key] = built
        cacheLock.unlock()
        return built
    }

    private static func computeSummary(
        for noonDate: Date,
        year: Int,
        month: Int,
        day: Int,
        gregorian: Calendar
    ) -> DayCulturalSummary {
        var chineseCal = Calendar(identifier: .chinese)
        chineseCal.timeZone = gregorian.timeZone

        let lunarComps = chineseCal.dateComponents([.year, .month, .day, .isLeapMonth], from: noonDate)
        let lunarM = max(1, min(12, lunarComps.month ?? 1))
        let lunarD = max(1, min(30, lunarComps.day ?? 1))
        let isLeap = lunarComps.isLeapMonth ?? false

        // Detect Chinese New Year's Eve (除夕): tomorrow in Lunar calendar is 正月初一 (non-leap)
        var isLunarNewYearsEve = false
        if let tomorrow = gregorian.date(byAdding: .day, value: 1, to: noonDate) {
            let tLunar = chineseCal.dateComponents([.month, .day, .isLeapMonth], from: tomorrow)
            if tLunar.month == 1 && tLunar.day == 1 && !(tLunar.isLeapMonth ?? false) {
                isLunarNewYearsEve = true
            }
        }

        let solarTerm = solarTermName(year: year, month: month, day: day)
        let cnHolidays = computeChineseHolidays(
            month: month,
            day: day,
            lunarMonth: lunarM,
            lunarDay: lunarD,
            isLeapMonth: isLeap,
            isNewYearsEve: isLunarNewYearsEve,
            solarTerm: solarTerm
        )
        let wsHolidays = computeWesternHolidays(year: year, month: month, day: day, calendar: gregorian)
        let stat = statutoryStatus(year: year, month: month, day: day)
        let almanac = computeAlmanac(
            year: year,
            month: month,
            day: day,
            lunarMonth: lunarM,
            lunarDay: lunarD,
            isLeapMonth: isLeap,
            solarTerm: solarTerm
        )

        return DayCulturalSummary(
            year: year,
            month: month,
            day: day,
            chineseHolidays: cnHolidays,
            westernHolidays: wsHolidays,
            solarTerm: solarTerm,
            statutoryStatus: stat,
            almanac: almanac
        )
    }

    // MARK: - Chinese Holidays (Lunar + Solar Terms + Fixed Gregorian)

    private static func computeChineseHolidays(
        month: Int,
        day: Int,
        lunarMonth: Int,
        lunarDay: Int,
        isLeapMonth: Bool,
        isNewYearsEve: Bool,
        solarTerm: String?
    ) -> [String] {
        var result: [String] = []

        if isNewYearsEve {
            result.append("除夕")
        }
        if !isLeapMonth {
            switch (lunarMonth, lunarDay) {
            case (1, 1): result.append("春节")
            case (1, 15): result.append("元宵节")
            case (2, 2): result.append("龙抬头")
            case (5, 5): result.append("端午节")
            case (7, 7): result.append("七夕")
            case (7, 15): result.append("中元节")
            case (8, 15): result.append("中秋节")
            case (9, 9): result.append("重阳节")
            case (12, 8): result.append("腊八节")
            case (12, 23): result.append("北方小年")
            case (12, 24): result.append("南方小年")
            default: break
            }
        }

        if solarTerm == "清明" {
            result.append("清明节")
        }

        switch (month, day) {
        case (1, 1): result.append("元旦")
        case (3, 8): result.append("妇女节")
        case (5, 1): result.append("劳动节")
        case (5, 4): result.append("青年节")
        case (6, 1): result.append("儿童节")
        case (8, 1): result.append("建军节")
        case (9, 10): result.append("教师节")
        case (10, 1): result.append("国庆节")
        default: break
        }

        return result
    }

    // MARK: - Western Holidays (Fixed + Meeus Easter & Nth Weekday)

    private static func computeWesternHolidays(
        year: Int,
        month: Int,
        day: Int,
        calendar: Calendar
    ) -> [String] {
        var result: [String] = []

        switch (month, day) {
        case (1, 1): result.append("新年 New Year")
        case (2, 14): result.append("情人节")
        case (3, 17): result.append("圣帕特里克节")
        case (4, 1): result.append("愚人节")
        case (10, 31): result.append("万圣夜")
        case (11, 1): result.append("诸圣节")
        case (12, 24): result.append("平安夜")
        case (12, 25): result.append("圣诞节")
        case (12, 31): result.append("跨年夜")
        default: break
        }

        // Dynamic Easter Sunday & Good Friday (Meeus/Jones/Butcher Gregorian algorithm)
        let easter = gregorianEasterMonthDay(year: year)
        if month == easter.month && day == easter.day {
            result.append("复活节")
        } else if let easterDate = calendar.date(from: DateComponents(year: year, month: easter.month, day: easter.day, hour: 12)),
                  let goodFriday = calendar.date(byAdding: .day, value: -2, to: easterDate) {
            let gf = calendar.dateComponents([.month, .day], from: goodFriday)
            if gf.month == month && gf.day == day {
                result.append("受难日")
            }
        }

        // Mother's Day: 2nd Sunday in May (weekday 1 = Sunday)
        if month == 5 && day == nthWeekdayOfMonth(year: year, month: 5, weekday: 1, nth: 2, calendar: calendar) {
            result.append("母亲节")
        }
        // Father's Day: 3rd Sunday in June
        if month == 6 && day == nthWeekdayOfMonth(year: year, month: 6, weekday: 1, nth: 3, calendar: calendar) {
            result.append("父亲节")
        }
        // Thanksgiving: 4th Thursday in November (weekday 5 = Thursday)
        if month == 11 && day == nthWeekdayOfMonth(year: year, month: 11, weekday: 5, nth: 4, calendar: calendar) {
            result.append("感恩节")
        }

        return result
    }

    public static func gregorianEasterMonthDay(year: Int) -> (month: Int, day: Int) {
        let a = year % 19
        let b = year / 100
        let c = year % 100
        let d = b / 4
        let e = b % 4
        let f = (b + 8) / 25
        let g = (b - f + 1) / 3
        let h = (19 * a + b - d - g + 15) % 30
        let i = c / 4
        let k = c % 4
        let l = (32 + 2 * e + 2 * i - h - k) % 7
        let m = (a + 11 * h + 22 * l) / 451
        let month = (h + l - 7 * m + 114) / 31
        let day = ((h + l - 7 * m + 114) % 31) + 1
        return (month, day)
    }

    private static func nthWeekdayOfMonth(
        year: Int,
        month: Int,
        weekday: Int,
        nth: Int,
        calendar: Calendar
    ) -> Int {
        guard let first = calendar.date(from: DateComponents(year: year, month: month, day: 1, hour: 12)) else {
            return -1
        }
        let firstWd = calendar.component(.weekday, from: first)
        let offset = (weekday - firstWd + 7) % 7
        return 1 + offset + (nth - 1) * 7
    }

    // MARK: - 24 Solar Terms (21st-Century Astronomical Constant Formula)

    // 2 terms per month from Jan (小寒, 大寒) through Dec (大雪, 冬至)
    private static let solarTermNamesByMonth: [(String, Double, String, Double)] = [
        ("小寒", 5.4055, "大寒", 20.12),
        ("立春", 3.87,   "雨水", 18.73),
        ("惊蛰", 5.63,   "春分", 20.646),
        ("清明", 4.81,   "谷雨", 20.1),
        ("立夏", 5.52,   "小满", 21.04),
        ("芒种", 5.678,  "夏至", 21.37),
        ("小暑", 7.108,  "大暑", 22.83),
        ("立秋", 7.5,    "处暑", 23.13),
        ("白露", 7.646,  "秋分", 23.042),
        ("寒露", 8.318,  "霜降", 23.438),
        ("立冬", 7.438,  "小雪", 22.36),
        ("大雪", 7.18,   "冬至", 21.94)
    ]

    public static func solarTermDay(year: Int, month: Int, isSecondTerm: Bool) -> Int {
        guard (2000...2099).contains(year), (1...12).contains(month) else { return -1 }
        let y = year % 100
        let spec = solarTermNamesByMonth[month - 1]
        let c = isSecondTerm ? spec.3 : spec.1
        let leapCount = (month <= 2) ? ((y - 1) / 4) : (y / 4)
        var calculated = Int(Double(y) * 0.2422 + c) - max(0, leapCount)
        // Standard 21st-century 1-day astronomical corrections
        if year == 2026 && month == 2 && isSecondTerm { calculated -= 1 } // 2026 雨水 2月18日
        if year == 2084 && month == 3 && isSecondTerm { calculated += 1 }
        return calculated
    }

    public static func solarTermName(year: Int, month: Int, day: Int) -> String? {
        guard (1...12).contains(month) else { return nil }
        let spec = solarTermNamesByMonth[month - 1]
        if day == solarTermDay(year: year, month: month, isSecondTerm: false) {
            return spec.0
        }
        if day == solarTermDay(year: year, month: month, isSecondTerm: true) {
            return spec.2
        }
        return nil
    }

    // MARK: - Traditional Chinese Almanac (干支纪年/月/日 · 建除十二直 · 宜忌 · 冲煞)

    private static func computeAlmanac(
        year: Int,
        month: Int,
        day: Int,
        lunarMonth: Int,
        lunarDay: Int,
        isLeapMonth: Bool,
        solarTerm: String?
    ) -> ChineseAlmanacDetail {
        let monthStr = (isLeapMonth ? "闰" : "") + lunarMonthNames[lunarMonth - 1]
        let dayStr = lunarDayNames[lunarDay - 1]
        let lunarFull = "\(monthStr)\(dayStr)"
        let lunarShort = (lunarDay == 1) ? monthStr : dayStr

        // 1. Year Ganzhi anchored at Lichun (立春, early February)
        let lichunDay = solarTermDay(year: year, month: 2, isSecondTerm: false)
        let effectiveGanzhiYear: Int
        if month < 2 || (month == 2 && lichunDay > 0 && day < lichunDay) {
            effectiveGanzhiYear = year - 1
        } else {
            effectiveGanzhiYear = year
        }
        let yearOffset = ((effectiveGanzhiYear - 1984) % 60 + 60) % 60
        let yearStem = yearOffset % 10
        let yearBranch = yearOffset % 12
        let yearGanzhiZodiac = "\(heavenlyStems[yearStem])\(earthlyBranches[yearBranch])\(zodiacAnimals[yearBranch])年"

        // 2. Solar Month Branch anchored at each month's first "Jie" (节) solar term (寅月 starts at 立春)
        let firstTermDay = solarTermDay(year: year, month: month, isSecondTerm: false)
        let passedJie = (firstTermDay <= 0) || (day >= firstTermDay)
        // Jan before 小寒 -> 子(0), Jan on/after 小寒 -> 丑(1), Feb on/after 立春 -> 寅(2)...
        let monthBranch: Int = {
            let shifted = month + (passedJie ? 0 : -1)
            // shifted == 1 (Jan after 小寒) -> 丑(1); shifted == 2 (Feb after 立春) -> 寅(2); shifted == 0 -> 子(0)
            return (shifted % 12 + 12) % 12
        }()
        // Five-Tiger-Escaping (五虎遁): 寅月(branch 2) stem starts at ((yearStem % 5) * 2 + 2) % 10
        let yinMonthStem = ((yearStem % 5) * 2 + 2) % 10
        let monthsFromYin = (monthBranch - 2 + 12) % 12
        let monthStem = (yinMonthStem + monthsFromYin) % 10
        let monthGanzhi = "\(heavenlyStems[monthStem])\(earthlyBranches[monthBranch])月"

        // 3. Exact Day Ganzhi from Gregorian Julian Day Number (2000-01-01 JDN 2451545 == 戊午 index 54)
        let jdn = julianDayNumber(year: year, month: month, day: day)
        let dayIndex60 = ((jdn - 2_451_545 + 54) % 60 + 60) % 60
        let dayStem = dayIndex60 % 10
        let dayBranch = dayIndex60 % 12
        let dayGanzhi = "\(heavenlyStems[dayStem])\(earthlyBranches[dayBranch])日"

        // 4. 12 Jianchu Duty Officer (建除十二直)
        let officerIdx = (dayBranch - monthBranch + 12) % 12
        let officerName = "\(jianchuOfficers[officerIdx])日"
        let rules = jianchuRules[officerIdx]

        // 5. Clash Zodiac & Cardinal Sha Direction (六冲与煞方)
        let clashBranch = (dayBranch + 6) % 12
        let clashAndSha = "冲\(zodiacAnimals[clashBranch])(\(earthlyBranches[clashBranch]))煞\(shaDirections[dayBranch])"
        let luckyDirs = "喜神\(joyDirections[dayStem]) · 财神\(wealthDirections[dayStem])"
        let pengzu = "\(stemPengzu[dayStem]) · \(branchPengzu[dayBranch])"

        return ChineseAlmanacDetail(
            lunarMonthDayText: lunarFull,
            lunarShortDayText: lunarShort,
            yearGanzhiAndZodiac: yearGanzhiZodiac,
            monthGanzhi: monthGanzhi,
            dayGanzhi: dayGanzhi,
            dutyTwelveOfficer: officerName,
            solarTermOnDay: solarTerm,
            auspiciousItems: rules.yi,
            inauspiciousItems: rules.ji,
            clashAndShaText: clashAndSha,
            luckyDirectionsText: luckyDirs,
            pengzuTabooText: pengzu
        )
    }

    private static func julianDayNumber(year: Int, month: Int, day: Int) -> Int {
        let a = (14 - month) / 12
        let y = year + 4800 - a
        let m = month + 12 * a - 3
        return day + (153 * m + 2) / 5 + 365 * y + y / 4 - y / 100 + y / 400 - 32045
    }
}
