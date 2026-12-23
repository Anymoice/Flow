import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct ProfileSettingsView: View {
    @Environment(FlowStore.self) private var store
    @Environment(BiometricLockService.self) private var biometricLock

    private let updater = UpdateCheckerService.shared
    @State private var showingAccountSheet = false

    private var previewBadges: [BadgeProgressStatus] {
        let unlocked = store.badgeStatuses.filter { $0.isUnlocked }
        let locked = store.badgeStatuses
            .filter { !$0.isUnlocked }
            .sorted { $0.progressFraction > $1.progressFraction }
        return Array((unlocked + locked).prefix(4))
    }

    private var calendarSummaryText: String {
        var parts: [String] = [store.preferences.holidayDisplayMode.shortLabel]
        if store.preferences.showChineseStatutoryHolidays { parts.append("休班") }
        if store.preferences.showChineseAlmanac { parts.append("黄历") }
        return parts.joined(separator: " · ")
    }

    private var privacySummaryText: String {
        if store.preferences.biometricLockEnabled {
            return "\(biometricLock.biometricTypeLabel)已开"
        }
        return store.preferences.liveActivityEnabled ? "灵动岛直控" : "基础模式"
    }

    var body: some View {
        NavigationStack {
            List {
                profilePassCardSection

                badgeShowcaseSection

                Section("核心偏好设定") {
                    NavigationLink {
                        AppearanceSettingsDetailView()
                    } label: {
                        FlatSettingsHubRow(
                            icon: "circle.lefthalf.filled",
                            title: "外观与视觉层级",
                            summary: store.appearanceMode.label
                        )
                    }

                    NavigationLink {
                        FocusTimerSettingsDetailView()
                    } label: {
                        FlatSettingsHubRow(
                            icon: "timer",
                            title: "专注与番茄钟设定",
                            summary: "\(store.preferences.focusMinutes)分 · 目标\(store.preferences.dailyGoalMinutes)分"
                        )
                    }

                    NavigationLink {
                        CalendarCulturalSettingsDetailView()
                    } label: {
                        FlatSettingsHubRow(
                            icon: "calendar",
                            title: "日历、节假日与黄历",
                            summary: calendarSummaryText
                        )
                    }

                    NavigationLink {
                        MilestoneAndCategoryManagerView()
                    } label: {
                        FlatSettingsHubRow(
                            icon: "flag.checkered",
                            title: "习惯、模板与分类管理",
                            summary: "\(store.microHabits.count)习惯 · \(store.categories.count)分类"
                        )
                    }
                }

                Section("系统生态、数据与版本") {
                    NavigationLink {
                        SystemPrivacySettingsDetailView()
                    } label: {
                        FlatSettingsHubRow(
                            icon: "lock.shield",
                            title: "系统集成与隐私安全",
                            summary: privacySummaryText
                        )
                    }

                    NavigationLink {
                        BackupAndUpdateSettingsDetailView()
                    } label: {
                        FlatSettingsHubRow(
                            icon: "arrow.triangle.2.circlepath",
                            title: "数据备份与版本更新",
                            summary: "v\(updater.currentAppVersion)"
                        )
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("我的")
            .sheet(isPresented: $showingAccountSheet) {
                AccountArchitectureSheet()
            }
        }
    }

    // MARK: - Module 1: Profile Pass & Focus Rank Header

    private var profilePassCardSection: some View {
        Section {
            Button {
                showingAccountSheet = true
            } label: {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 14) {
                        ZStack {
                            if let equipped = store.profile.equippedBadge {
                                Circle()
                                    .fill(Color.primary)
                                    .frame(width: 56, height: 56)
                                Image(systemName: equipped.symbolName)
                                    .font(.system(size: 24, weight: .bold))
                                    .foregroundStyle(FlowTheme.invertedForeground)
                            } else {
                                Circle()
                                    .fill(Color.primary.opacity(0.08))
                                    .frame(width: 56, height: 56)
                                Image(systemName: store.profile.avatarSymbol)
                                    .font(.system(size: 28))
                                    .foregroundStyle(.primary)
                            }
                        }

                        VStack(alignment: .leading, spacing: 4) {
                            HStack(spacing: 6) {
                                Text(store.profile.displayName)
                                    .font(.headline)
                                    .foregroundStyle(.primary)

                                Text(store.currentFocusRankTitle)
                                    .font(.caption2.weight(.semibold))
                                    .padding(.horizontal, 7)
                                    .padding(.vertical, 2)
                                    .background(Color.primary.opacity(0.09), in: Capsule())
                                    .foregroundStyle(.primary)
                            }

                            Text(store.profile.motto)
                                .font(.caption)
                                .foregroundStyle(.secondary)
                                .lineLimit(1)

                            if let equipped = store.profile.equippedBadge {
                                Text("佩戴勋章：\(equipped.title) · ID: \(store.profile.flowID)")
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(.tertiary)
                                    .lineLimit(1)
                            } else {
                                Text("ID: \(store.profile.flowID) · \(store.profile.accountStatus.badgeTitle)")
                                    .font(.caption2.monospacedDigit())
                                    .foregroundStyle(.tertiary)
                            }
                        }

                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }

                    Divider()

                    HStack(spacing: 0) {
                        ProfileMiniMetricCell(
                            label: "累计心流",
                            value: FlowTheme.formatDurationMinutes(store.cachedTotalFocusMinutes)
                        )
                        ProfileMiniMetricCell(
                            label: "连续打卡",
                            value: "\(store.streakFreezeStatus.currentStreakDays) 天"
                        )
                        ProfileMiniMetricCell(
                            label: "休整护盾",
                            value: store.preferences.streakFreezeEnabled
                                ? "\(store.streakFreezeStatus.availableShields) / \(store.streakFreezeStatus.maxReserveShields)"
                                : "已关闭"
                        )
                    }
                }
                .padding(.vertical, 4)
            }
            .buttonStyle(.plain)
        }
    }

    // MARK: - Module 2: Monochrome Achievement Badge Showcase (16 Badges)

    private var badgeShowcaseSection: some View {
        Section {
            NavigationLink {
                AchievementBadgeGalleryView()
            } label: {
                VStack(alignment: .leading, spacing: 12) {
                    HStack(spacing: 10) {
                        FlowSettingsRowIcon("medal.fill")
                        VStack(alignment: .leading, spacing: 1) {
                            Text("心流成就徽章馆")
                                .font(.subheadline.weight(.semibold))
                                .foregroundStyle(.primary)
                            Text("16 枚极简黑白勋章自动点亮，可佩戴至个人通行证")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text("\(store.unlockedBadgesCount) / \(store.badgeStatuses.count)")
                            .font(.subheadline.monospacedDigit().weight(.bold))
                            .foregroundStyle(.primary)
                    }

                    if !previewBadges.isEmpty {
                        HStack(spacing: 8) {
                            ForEach(previewBadges) { status in
                                VStack(spacing: 6) {
                                    ZStack {
                                        Circle()
                                            .fill(status.isUnlocked ? Color.primary : Color.primary.opacity(0.05))
                                            .frame(width: 42, height: 42)
                                        if !status.isUnlocked {
                                            Circle()
                                                .strokeBorder(Color.primary.opacity(0.14), lineWidth: 0.8)
                                                .frame(width: 42, height: 42)
                                        }
                                        Image(systemName: status.badge.symbolName)
                                            .font(.system(size: 16, weight: .semibold))
                                            .foregroundStyle(status.isUnlocked ? FlowTheme.invertedForeground : .secondary.opacity(0.55))
                                    }

                                    Text(status.badge.title)
                                        .font(.caption2.weight(status.isUnlocked ? .semibold : .regular))
                                        .foregroundStyle(status.isUnlocked ? .primary : .secondary)
                                        .lineLimit(1)
                                }
                                .frame(maxWidth: .infinity)
                            }
                        }
                        .padding(.top, 2)
                    }
                }
                .padding(.vertical, 4)
            }
        }
    }
}

private struct ProfileMiniMetricCell: View {
    let label: String
    let value: String

    var body: some View {
        VStack(spacing: 2) {
            Text(value)
                .font(.footnote.monospacedDigit().weight(.bold))
                .foregroundStyle(.primary)
                .lineLimit(1)
            Text(label)
                .font(.caption2)
                .foregroundStyle(.secondary)
        }
        .frame(maxWidth: .infinity)
    }
}

private struct FlatSettingsHubRow: View {
    let icon: String
    let title: String
    let summary: String

    var body: some View {
        HStack(spacing: 12) {
            FlowSettingsRowIcon(icon)
            Text(title)
                .font(.body)
                .foregroundStyle(.primary)
            Spacer(minLength: 6)
            Text(summary)
                .font(.footnote)
                .foregroundStyle(.secondary)
                .lineLimit(1)
        }
        .padding(.vertical, 2)
    }
}

// MARK: - Full Achievement Badge Gallery & Shareable 4x4 Poster

struct AchievementBadgeGalleryView: View {
    @Environment(FlowStore.self) private var store
    @State private var badgePosterImage: Image?
    @State private var showingShareSheet = false

    private let gridColumns = [GridItem(.flexible(), spacing: 12), GridItem(.flexible(), spacing: 12)]

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                galleryOverviewHeaderCard

                ForEach(BadgeCategory.allCases) { category in
                    let items = store.badgeStatuses.filter { $0.badge.category == category }
                    VStack(alignment: .leading, spacing: 10) {
                        VStack(alignment: .leading, spacing: 2) {
                            HStack {
                                Text(category.rawValue)
                                    .font(.subheadline.weight(.bold))
                                Spacer()
                                let litCount = items.filter { $0.isUnlocked }.count
                                Text("\(litCount) / \(items.count)")
                                    .font(.caption.monospacedDigit().weight(.semibold))
                                    .foregroundStyle(.secondary)
                            }
                            Text(category.subtitle)
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        .padding(.horizontal, 2)

                        LazyVGrid(columns: gridColumns, spacing: 12) {
                            ForEach(items) { status in
                                FlatBadgeMedalCard(
                                    status: status,
                                    isEquipped: store.profile.equippedBadgeId == status.badge.rawValue,
                                    onToggleEquip: {
                                        if store.profile.equippedBadgeId == status.badge.rawValue {
                                            store.equipBadge(nil)
                                        } else {
                                            store.equipBadge(status.badge)
                                        }
                                    }
                                )
                            }
                        }
                    }
                }
            }
            .padding(16)
        }
        .background(Color(uiColor: .systemGroupedBackground))
        .navigationTitle("心流成就徽章")
        .navigationBarTitleDisplayMode(.inline)
        .toolbar {
            ToolbarItem(placement: .topBarTrailing) {
                Button {
                    renderBadgeWallPoster()
                    showingShareSheet = true
                } label: {
                    Image(systemName: "square.and.arrow.up")
                }
                .accessibilityLabel("分享心流成就徽章海报")
            }
        }
        .sheet(isPresented: $showingShareSheet) {
            BadgePosterShareSheet(posterImage: badgePosterImage)
        }
    }

    private var galleryOverviewHeaderCard: some View {
        let total = max(1, store.badgeStatuses.count)
        let unlocked = store.unlockedBadgesCount
        let ratio = Double(unlocked) / Double(total)

        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                VStack(alignment: .leading, spacing: 3) {
                    Text("\(store.profile.displayName) · \(store.currentFocusRankTitle)")
                        .font(.subheadline.weight(.bold))
                    Text("已点亮 \(unlocked) / \(total) 枚黑白心流勋章")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
                Spacer()
                Text("\(Int(round(ratio * 100)))%")
                    .font(.title3.monospacedDigit().weight(.bold))
            }

            ProgressView(value: ratio)
                .tint(.primary)

            HStack(spacing: 12) {
                Label("累计专注 \(FlowTheme.formatDurationMinutes(store.cachedTotalFocusMinutes))", systemImage: "clock")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                Spacer()
                Label(
                    store.preferences.streakFreezeEnabled
                        ? "护盾储备 \(store.streakFreezeStatus.availableShields)/2（再达标 \(store.streakFreezeStatus.daysUntilNextShield) 天+1）"
                        : "节律休整护盾已关闭",
                    systemImage: "shield.lefthalf.filled"
                )
                .font(.caption2)
                .foregroundStyle(.secondary)
            }
        }
        .padding(14)
        .flowFlatCard(cornerRadius: 14)
    }

    @MainActor
    private func renderBadgeWallPoster() {
        let poster = BadgeWallPosterCard(
            displayName: store.profile.displayName,
            rankTitle: store.currentFocusRankTitle,
            totalDurationText: FlowTheme.formatDurationMinutes(store.cachedTotalFocusMinutes),
            unlockedCount: store.unlockedBadgesCount,
            statuses: store.badgeStatuses
        )
        let renderer = ImageRenderer(content: poster)
        renderer.scale = 3.0
        if let uiImg = renderer.uiImage {
            badgePosterImage = Image(uiImage: uiImg)
        }
    }
}

private struct FlatBadgeMedalCard: View {
    let status: BadgeProgressStatus
    let isEquipped: Bool
    let onToggleEquip: () -> Void

    private var unlockDateString: String {
        guard let dt = status.unlockedAt else { return "已点亮" }
        let f = DateFormatter()
        f.dateFormat = "yyyy.MM.dd"
        return "\(f.string(from: dt)) 点亮"
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(alignment: .top) {
                ZStack {
                    Circle()
                        .fill(status.isUnlocked ? Color.primary : Color.primary.opacity(0.05))
                        .frame(width: 46, height: 46)
                    if status.isUnlocked {
                        Circle()
                            .strokeBorder(FlowTheme.invertedForeground.opacity(0.22), lineWidth: 1)
                            .frame(width: 40, height: 40)
                    } else {
                        Circle()
                            .strokeBorder(Color.primary.opacity(0.14), style: StrokeStyle(lineWidth: 0.9, dash: [3, 2]))
                            .frame(width: 46, height: 46)
                    }
                    Image(systemName: status.badge.symbolName)
                        .font(.system(size: 18, weight: .bold))
                        .foregroundStyle(status.isUnlocked ? FlowTheme.invertedForeground : .secondary.opacity(0.5))
                }

                Spacer()

                if status.isUnlocked {
                    Button(action: onToggleEquip) {
                        Text(isEquipped ? "已佩戴" : "佩戴")
                            .font(.caption2.weight(.semibold))
                            .foregroundStyle(isEquipped ? FlowTheme.invertedForeground : .primary)
                            .padding(.horizontal, 9)
                            .padding(.vertical, 4)
                            .background(
                                isEquipped ? Color.primary : Color.primary.opacity(0.08),
                                in: Capsule()
                            )
                    }
                    .buttonStyle(.plain)
                } else {
                    Image(systemName: "lock.fill")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                        .padding(4)
                }
            }

            VStack(alignment: .leading, spacing: 3) {
                Text(status.badge.title)
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(status.isUnlocked ? .primary : .secondary)

                Text(status.badge.requirementDescription)
                    .font(.caption2)
                    .foregroundStyle(.secondary)
                    .lineLimit(2)
                    .fixedSize(horizontal: false, vertical: true)
            }

            Spacer(minLength: 0)

            if status.isUnlocked {
                Text(unlockDateString)
                    .font(.caption2.monospacedDigit().weight(.medium))
                    .foregroundStyle(.secondary)
            } else {
                VStack(alignment: .leading, spacing: 4) {
                    ProgressView(value: status.progressFraction)
                        .tint(.primary)
                    Text(status.progressText)
                        .font(.caption2.monospacedDigit())
                        .foregroundStyle(.tertiary)
                }
            }
        }
        .padding(12)
        .frame(minHeight: 158, alignment: .topLeading)
        .flowFlatCard(cornerRadius: 14)
    }
}

private struct BadgePosterShareSheet: View {
    @Environment(\.dismiss) private var dismiss
    let posterImage: Image?

    var body: some View {
        NavigationStack {
            VStack(spacing: 18) {
                if let img = posterImage {
                    img
                        .resizable()
                        .scaledToFit()
                        .frame(maxHeight: 380)
                        .clipShape(RoundedRectangle(cornerRadius: 18, style: .continuous))
                        .padding(.horizontal, 20)

                    ShareLink(item: img, preview: SharePreview("Flow 心流成就勋章墙", image: img)) {
                        Label("分享黑白极简成就勋章海报", systemImage: "square.and.arrow.up")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 13)
                    }
                    .flowFlatPrimaryButton(cornerRadius: 12)
                    .padding(.horizontal, 24)
                } else {
                    ProgressView("正在渲染高清勋章海报…")
                }
            }
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("分享成就勋章墙")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

private struct BadgeWallPosterCard: View {
    let displayName: String
    let rankTitle: String
    let totalDurationText: String
    let unlockedCount: Int
    let statuses: [BadgeProgressStatus]

    private let cols = Array(repeating: GridItem(.flexible(), spacing: 10), count: 4)

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack {
                FlowMonochromeIconPreview(forceDark: true, size: 40)
                VStack(alignment: .leading, spacing: 2) {
                    Text("FLOW ACHIEVEMENT MEDALS")
                        .font(.caption2.weight(.bold))
                        .tracking(1.3)
                        .foregroundStyle(Color.white.opacity(0.55))
                    Text("\(displayName) · \(rankTitle)")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(.white)
                }
                Spacer()
                Text("\(unlockedCount)/\(statuses.count)")
                    .font(.headline.monospacedDigit().weight(.bold))
                    .foregroundStyle(.white)
            }

            Divider().overlay(Color.white.opacity(0.14))

            LazyVGrid(columns: cols, spacing: 12) {
                ForEach(statuses) { st in
                    VStack(spacing: 5) {
                        ZStack {
                            Circle()
                                .fill(st.isUnlocked ? Color.white : Color.white.opacity(0.08))
                                .frame(width: 38, height: 38)
                            Image(systemName: st.badge.symbolName)
                                .font(.system(size: 14.5, weight: .bold))
                                .foregroundStyle(st.isUnlocked ? Color.black : Color.white.opacity(0.28))
                        }
                        Text(st.badge.title)
                            .font(.system(size: 9, weight: st.isUnlocked ? .semibold : .regular))
                            .foregroundStyle(st.isUnlocked ? Color.white : Color.white.opacity(0.38))
                            .lineLimit(1)
                    }
                }
            }

            HStack {
                Text("累计专注 \(totalDurationText)")
                    .font(.caption2.monospacedDigit())
                    .foregroundStyle(Color.white.opacity(0.6))
                Spacer()
                Text("Flow v0.6 · Monochrome Edition")
                    .font(.caption2)
                    .foregroundStyle(Color.white.opacity(0.42))
            }
            .padding(.top, 2)
        }
        .padding(22)
        .frame(width: 356)
        .background(Color(white: 0.06), in: RoundedRectangle(cornerRadius: 22, style: .continuous))
    }
}

// MARK: - Secondary Screen 1: Appearance & Visual Hierarchy

private struct AppearanceSettingsDetailView: View {
    @Environment(FlowStore.self) private var store

    var body: some View {
        @Bindable var bindableStore = store

        List {
            Section("色彩外观模式") {
                HStack(spacing: 12) {
                    FlowSettingsRowIcon("circle.lefthalf.filled")
                    Picker("界面外观", selection: $bindableStore.appearanceMode) {
                        ForEach(AppearanceMode.allCases) { mode in
                            Text(mode.label).tag(mode)
                        }
                    }
                }
            }

            Section("桌面自适应黑白图标与 UI 规范") {
                HStack(spacing: 18) {
                    VStack(spacing: 6) {
                        FlowMonochromeIconPreview(forceDark: false, size: 56)
                        Text("浅色图标")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    VStack(spacing: 6) {
                        FlowMonochromeIconPreview(forceDark: true, size: 56)
                        Text("深色图标")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                    VStack(alignment: .leading, spacing: 4) {
                        Text("顶底原生玻璃 · 内页纯粹扁平")
                            .font(.subheadline.weight(.semibold))
                        Text("仅底部 TabView 与顶部导航按钮调用 Apple 原生 Liquid Glass，其余所有页面内容区统一为零模糊黑白扁平化设计。")
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                    }
                }
                .padding(.vertical, 4)
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("外观与视觉层级")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Secondary Screen 2: Focus, Pomodoro Scene Presets, Strict Immersion & Streak Freeze

private struct FocusTimerSettingsDetailView: View {
    @Environment(FlowStore.self) private var store

    var body: some View {
        List {
            Section {
                ForEach(FocusScenePreset.allCases) { preset in
                    let isMatched = store.preferences.matchedScenePreset == preset
                    Button {
                        store.applyFocusScenePreset(preset)
                    } label: {
                        HStack(spacing: 12) {
                            FlowSettingsRowIcon(preset.symbolName)
                            VStack(alignment: .leading, spacing: 2) {
                                Text(preset.title)
                                    .font(.subheadline.weight(.semibold))
                                    .foregroundStyle(.primary)
                                Text(preset.subtitle)
                                    .font(.caption2)
                                    .foregroundStyle(.secondary)
                            }
                            Spacer()
                            if isMatched {
                                Image(systemName: "checkmark.circle.fill")
                                    .foregroundStyle(.primary)
                            }
                        }
                    }
                    .disabled(store.activeTimer.phase != .idle)
                }
            } header: {
                Text("专注场景方案一键速切")
            } footer: {
                if store.activeTimer.phase != .idle {
                    Text("当前正在计时中，结束后即可切换场景方案。")
                }
            }

            Section("时长与每日目标微调") {
                HStack(spacing: 12) {
                    FlowSettingsRowIcon("target")
                    Stepper(
                        "每日目标：\(store.preferences.dailyGoalMinutes) 分钟",
                        value: Binding(
                            get: { store.preferences.dailyGoalMinutes },
                            set: {
                                var p = store.preferences
                                p.dailyGoalMinutes = $0
                                store.updatePreferences(p)
                            }
                        ),
                        in: 30...600,
                        step: 15
                    )
                }

                HStack(spacing: 12) {
                    FlowSettingsRowIcon("timer")
                    Stepper(
                        "单轮专注：\(store.preferences.focusMinutes) 分钟",
                        value: Binding(
                            get: { store.preferences.focusMinutes },
                            set: {
                                var p = store.preferences
                                p.focusMinutes = $0
                                store.updatePreferences(p)
                            }
                        ),
                        in: 5...120,
                        step: 5
                    )
                }

                HStack(spacing: 12) {
                    FlowSettingsRowIcon("cup.and.saucer.fill")
                    Stepper(
                        "短休息时长：\(store.preferences.shortBreakMinutes) 分钟",
                        value: Binding(
                            get: { store.preferences.shortBreakMinutes },
                            set: {
                                var p = store.preferences
                                p.shortBreakMinutes = $0
                                store.updatePreferences(p)
                            }
                        ),
                        in: 1...30
                    )
                }

                HStack(spacing: 12) {
                    FlowSettingsRowIcon("powersleep")
                    Stepper(
                        "长休息时长：\(store.preferences.longBreakMinutes) 分钟",
                        value: Binding(
                            get: { store.preferences.longBreakMinutes },
                            set: {
                                var p = store.preferences
                                p.longBreakMinutes = $0
                                store.updatePreferences(p)
                            }
                        ),
                        in: 5...60,
                        step: 5
                    )
                }

                HStack(spacing: 12) {
                    FlowSettingsRowIcon("arrow.2.squarepath")
                    Stepper(
                        "长休间隔：每 \(store.preferences.cyclesBeforeLongBreak) 轮",
                        value: Binding(
                            get: { store.preferences.cyclesBeforeLongBreak },
                            set: {
                                var p = store.preferences
                                p.cyclesBeforeLongBreak = $0
                                store.updatePreferences(p)
                            }
                        ),
                        in: 2...8
                    )
                }
            }

            Section {
                HStack(spacing: 12) {
                    FlowSettingsRowIcon("scope")
                    Toggle(
                        "启用“严格深潜模式”",
                        isOn: Binding(
                            get: { store.preferences.strictImmersionEnabled },
                            set: {
                                var p = store.preferences
                                p.strictImmersionEnabled = $0
                                store.updatePreferences(p)
                            }
                        )
                    )
                }

                HStack(spacing: 12) {
                    FlowSettingsRowIcon("shield.lefthalf.filled")
                    Toggle(
                        "启用连续打卡“节律休整护盾”",
                        isOn: Binding(
                            get: { store.preferences.streakFreezeEnabled },
                            set: {
                                var p = store.preferences
                                p.streakFreezeEnabled = $0
                                store.updatePreferences(p)
                            }
                        )
                    )
                }

                HStack(spacing: 12) {
                    FlowSettingsRowIcon("flame.fill")
                    Text("当前护盾储备")
                    Spacer()
                    Text("\(store.streakFreezeStatus.availableShields) / \(store.streakFreezeStatus.maxReserveShields) 张（再达标 \(store.streakFreezeStatus.daysUntilNextShield) 天+1）")
                        .font(.caption.monospacedDigit())
                        .foregroundStyle(.secondary)
                }
            } header: {
                Text("严格深潜与连续打卡保护")
            } footer: {
                Text("严格深潜开启后，专注满 3 分钟将拦截误触放弃，并在切出后台时发送静默拉回提醒；节律休整护盾可在单日未打卡时自动抵消断签。")
            }

            Section("环境音、常亮桌面钟与交互反馈") {
                HStack(spacing: 12) {
                    FlowSettingsRowIcon("waveform")
                    Picker(
                        "默认合成白噪音",
                        selection: Binding(
                            get: { store.preferences.ambientPreset },
                            set: { store.setAmbientPreset($0) }
                        )
                    ) {
                        ForEach(AmbientSoundPreset.allCases) { preset in
                            Text(preset.label).tag(preset)
                        }
                    }
                }

                HStack(spacing: 12) {
                    FlowSettingsRowIcon("deskclock")
                    Toggle(
                        "横屏桌面时钟保持常亮",
                        isOn: Binding(
                            get: { store.preferences.deskClockKeepAwake },
                            set: {
                                var p = store.preferences
                                p.deskClockKeepAwake = $0
                                store.updatePreferences(p)
                            }
                        )
                    )
                }

                HStack(spacing: 12) {
                    FlowSettingsRowIcon("star.bubble")
                    Toggle(
                        "专注完成后弹出星级复盘",
                        isOn: Binding(
                            get: { store.preferences.promptReflectionAfterFocus },
                            set: {
                                var p = store.preferences
                                p.promptReflectionAfterFocus = $0
                                store.updatePreferences(p)
                            }
                        )
                    )
                }

                HStack(spacing: 12) {
                    FlowSettingsRowIcon("play.circle")
                    Toggle(
                        "专注完成后自动进入休息",
                        isOn: Binding(
                            get: { store.preferences.autoStartBreak },
                            set: {
                                var p = store.preferences
                                p.autoStartBreak = $0
                                store.updatePreferences(p)
                            }
                        )
                    )
                }

                HStack(spacing: 12) {
                    FlowSettingsRowIcon("iphone.radiowaves.left.and.right")
                    Toggle(
                        "系统触感反馈 (Haptics)",
                        isOn: Binding(
                            get: { store.preferences.hapticsEnabled },
                            set: {
                                var p = store.preferences
                                p.hapticsEnabled = $0
                                store.updatePreferences(p)
                            }
                        )
                    )
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("专注与番茄钟设定")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Secondary Screen 3: Calendar, Holidays, Statutory Schedule & Almanac

private struct CalendarCulturalSettingsDetailView: View {
    @Environment(FlowStore.self) private var store

    var body: some View {
        List {
            Section {
                HStack(spacing: 12) {
                    FlowSettingsRowIcon("globe.asia.australia")
                    Picker(
                        "日历节日显示",
                        selection: Binding(
                            get: { store.preferences.holidayDisplayMode },
                            set: { store.setHolidayDisplayMode($0) }
                        )
                    ) {
                        ForEach(HolidayDisplayMode.allCases) { mode in
                            Text(mode.label).tag(mode)
                        }
                    }
                }

                HStack(spacing: 12) {
                    FlowSettingsRowIcon("briefcase.fill")
                    Toggle(
                        "中国法定节假日（休 / 班角标）",
                        isOn: Binding(
                            get: { store.preferences.showChineseStatutoryHolidays },
                            set: { store.setShowChineseStatutoryHolidays($0) }
                        )
                    )
                }

                HStack(spacing: 12) {
                    FlowSettingsRowIcon("moon.stars")
                    Toggle(
                        "农历与传统黄历（干支 / 宜忌）",
                        isOn: Binding(
                            get: { store.preferences.showChineseAlmanac },
                            set: { store.setShowChineseAlmanac($0) }
                        )
                    )
                }
            } header: {
                Text("中外节日、国务院法定调休与传统黄历")
            } footer: {
                Text("也可直接在“日历”页右上角地球按钮即时切换；开启中国法定节假日后，“工作日”重复任务会自动跳过法定休假并包含周末调休上班日。")
            }

            Section("iPhone 原生日历双向联动 (EventKit)") {
                HStack(spacing: 12) {
                    FlowSettingsRowIcon("calendar.badge.clock")
                    Toggle(
                        "24h 时间轴叠加系统日历日程",
                        isOn: Binding(
                            get: { store.preferences.overlaySystemCalendar },
                            set: { enabled in
                                var p = store.preferences
                                p.overlaySystemCalendar = enabled
                                store.updatePreferences(p)
                                if enabled {
                                    Task { _ = await store.requestAndLoadSystemCalendar(for: Date()) }
                                }
                            }
                        )
                    )
                }

                HStack(spacing: 12) {
                    FlowSettingsRowIcon("calendar.badge.plus")
                    Toggle(
                        "新建时间块自动写入系统日历",
                        isOn: Binding(
                            get: { store.preferences.autoWriteBlocksToSystemCalendar },
                            set: {
                                var p = store.preferences
                                p.autoWriteBlocksToSystemCalendar = $0
                                store.updatePreferences(p)
                            }
                        )
                    )
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("日历、节假日与黄历")
        .navigationBarTitleDisplayMode(.inline)
    }
}

// MARK: - Secondary Screen 4: Micro-Habits, Task Templates, Countdown Milestones & Category Manager

private struct MilestoneAndCategoryManagerView: View {
    @Environment(FlowStore.self) private var store

    @State private var showingMilestoneSheet = false
    @State private var showingMicroHabitsSheet = false
    @State private var showingTemplatesSheet = false
    @State private var newCategoryName: String = ""
    @State private var categoryToRename: String?
    @State private var renamedCategoryText: String = ""
    @State private var showingRenameAlert = false

    var body: some View {
        List {
            Section("日常微习惯与子步骤模板") {
                HStack(spacing: 12) {
                    FlowSettingsRowIcon("leaf")
                    Toggle(
                        "在待办顶部展示微习惯打卡栏",
                        isOn: Binding(
                            get: { store.preferences.showMicroHabitsStrip },
                            set: {
                                var p = store.preferences
                                p.showMicroHabitsStrip = $0
                                store.updatePreferences(p)
                            }
                        )
                    )
                }

                Button {
                    showingMicroHabitsSheet = true
                } label: {
                    HStack(spacing: 12) {
                        FlowSettingsRowIcon("checkmark.circle")
                        Text("管理日常微习惯与专注自动联动")
                            .foregroundStyle(.primary)
                        Spacer()
                        Text("\(store.microHabits.count) 项")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        Image(systemName: "chevron.right")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                }

                Button {
                    showingTemplatesSheet = true
                } label: {
                    HStack(spacing: 12) {
                        FlowSettingsRowIcon("doc.on.doc")
                        Text("管理常用子步骤任务模板")
                            .foregroundStyle(.primary)
                        Spacer()
                        Text("\(store.taskTemplates.count) 个")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        Image(systemName: "chevron.right")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                }
            }

            Section("目标倒数日节点（同步桌面小组件）") {
                Button {
                    showingMilestoneSheet = true
                } label: {
                    HStack(spacing: 12) {
                        FlowSettingsRowIcon("flag.checkered")
                        Text("管理目标倒数日 / 冲刺节点")
                            .foregroundStyle(.primary)
                        Spacer()
                        Text("\(store.milestones.count) 个")
                            .font(.footnote)
                            .foregroundStyle(.secondary)
                        Image(systemName: "chevron.right")
                            .font(.caption2)
                            .foregroundStyle(.tertiary)
                    }
                }

                ForEach(store.milestones) { ms in
                    let days = ms.daysRemaining()
                    HStack(spacing: 12) {
                        FlowSettingsRowIcon(ms.symbolName)
                        VStack(alignment: .leading, spacing: 2) {
                            Text(ms.title)
                                .font(.subheadline.weight(.medium))
                            Text(ms.targetDate.formatted(date: .numeric, time: .omitted))
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        Spacer()
                        Text(days >= 0 ? "D-\(days)" : "D+\(abs(days))")
                            .font(.subheadline.monospacedDigit().weight(.bold))
                    }
                }
            }

            Section {
                HStack(spacing: 12) {
                    FlowSettingsRowIcon("plus.square.on.square")
                    TextField("输入新分类名称（如：论文精读）…", text: $newCategoryName)
                        .submitLabel(.done)
                        .onSubmit(submitNewCategory)
                    if !newCategoryName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
                        Button("添加", action: submitNewCategory)
                            .font(.subheadline.weight(.semibold))
                    }
                }

                ForEach(store.categories, id: \.self) { cat in
                    let taskCount = store.tasks.filter { $0.category == cat }.count
                    HStack(spacing: 12) {
                        ZStack {
                            RoundedRectangle(cornerRadius: 7, style: .continuous)
                                .fill(FlowTheme.categoryColor(cat).opacity(0.12))
                                .frame(width: 28, height: 28)
                            Circle()
                                .fill(FlowTheme.categoryColor(cat))
                                .frame(width: 9, height: 9)
                        }

                        VStack(alignment: .leading, spacing: 2) {
                            Text(cat)
                                .font(.body)
                            Text("关联 \(taskCount) 项待办")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }

                        Spacer()

                        Button {
                            categoryToRename = cat
                            renamedCategoryText = cat
                            showingRenameAlert = true
                        } label: {
                            Image(systemName: "pencil")
                                .font(.caption.weight(.semibold))
                                .foregroundStyle(.secondary)
                                .padding(6)
                                .background(Color.primary.opacity(0.06), in: Circle())
                        }
                        .buttonStyle(.plain)
                    }
                    .swipeActions(edge: .trailing) {
                        if store.categories.count > 1 {
                            Button(role: .destructive) {
                                store.deleteCategory(cat)
                            } label: {
                                Label("删除", systemImage: "trash")
                            }
                        }
                        Button {
                            categoryToRename = cat
                            renamedCategoryText = cat
                            showingRenameAlert = true
                        } label: {
                            Label("重命名", systemImage: "pencil")
                        }
                        .tint(.gray)
                    }
                }
                .onMove { src, dst in
                    store.moveCategories(from: src, to: dst)
                }
            } header: {
                HStack {
                    Text("任务与时间块分类管理")
                    Spacer()
                    EditButton()
                        .font(.caption)
                }
            } footer: {
                Text("重命名分类会自动同步更新关联的待办事项、微习惯、模板、时间块与历史统计；删除分类会将原事项安全归入首个默认分类。")
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("习惯、模板与分类管理")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showingMilestoneSheet) {
            MilestoneManagerSheet()
        }
        .sheet(isPresented: $showingMicroHabitsSheet) {
            MicroHabitManagerSheet()
        }
        .sheet(isPresented: $showingTemplatesSheet) {
            TaskTemplateManagerSheet()
        }
        .alert("重命名分类", isPresented: $showingRenameAlert) {
            TextField("新分类名称", text: $renamedCategoryText)
            Button("取消", role: .cancel) {}
            Button("保存") {
                if let old = categoryToRename {
                    store.renameCategory(from: old, to: renamedCategoryText)
                }
            }
        } message: {
            Text("关联该分类的所有待办事项、微习惯、时间块与专注记录都会自动同步更新。")
        }
    }

    private func submitNewCategory() {
        let trimmed = newCategoryName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !trimmed.isEmpty else { return }
        store.addCategory(trimmed)
        newCategoryName = ""
    }
}

// MARK: - Secondary Screen 5: Apple System Ecosystem & Privacy Security

private struct SystemPrivacySettingsDetailView: View {
    @Environment(FlowStore.self) private var store
    @Environment(BiometricLockService.self) private var biometricLock

    @State private var alertTitle = ""
    @State private var alertMessage = ""
    @State private var showingAlert = false

    var body: some View {
        List {
            Section("生物识别隐私保护") {
                HStack(spacing: 12) {
                    FlowSettingsRowIcon(biometricLock.biometricSymbolName)
                    Toggle(
                        "启用\(biometricLock.biometricTypeLabel)应用隐私锁",
                        isOn: Binding(
                            get: { store.preferences.biometricLockEnabled },
                            set: { enabled in
                                Task {
                                    if enabled {
                                        let verified = await biometricLock.unlock()
                                        guard verified else { return }
                                    } else {
                                        biometricLock.lockIfNeeded(enabled: false)
                                    }
                                    var p = store.preferences
                                    p.biometricLockEnabled = enabled
                                    store.updatePreferences(p)
                                }
                            }
                        )
                    )
                }

                if store.preferences.biometricLockEnabled {
                    Button {
                        biometricLock.lockIfNeeded(enabled: true)
                    } label: {
                        HStack(spacing: 12) {
                            FlowSettingsRowIcon("lock.fill")
                            Text("立即锁定 Flow")
                                .foregroundStyle(.primary)
                        }
                    }
                }
            }

            Section {
                HStack(spacing: 12) {
                    FlowSettingsRowIcon("platter.filled.top.iphone")
                    Toggle(
                        "锁屏实时活动与灵动岛免解锁直控",
                        isOn: Binding(
                            get: { store.preferences.liveActivityEnabled },
                            set: {
                                var p = store.preferences
                                p.liveActivityEnabled = $0
                                store.updatePreferences(p)
                            }
                        )
                    )
                }

                Button {
                    Task {
                        let count = await store.importIncompleteAppleReminders()
                        alertTitle = "系统提醒事项同步"
                        alertMessage = count > 0 ? "已成功导入 \(count) 条未完成提醒事项。" : "没有发现新的未完成系统提醒事项。"
                        showingAlert = true
                    }
                } label: {
                    HStack(spacing: 12) {
                        FlowSettingsRowIcon("checklist")
                        Text("一键导入系统“提醒事项”")
                            .foregroundStyle(.primary)
                    }
                }

                Button {
                    SystemIntegrationService.shared.reindexSpotlightTasks(store.tasks)
                    alertTitle = "Spotlight 索引已刷新"
                    alertMessage = "现在可在 iPhone 主屏幕下拉搜索直接定位你的待办事项。"
                    showingAlert = true
                } label: {
                    HStack(spacing: 12) {
                        FlowSettingsRowIcon("magnifyingglass")
                        Text("重建主屏下拉 Spotlight 索引")
                            .foregroundStyle(.primary)
                    }
                }
            } header: {
                Text("Apple 原生系统级能力")
            } footer: {
                Text("Flow 现已提供 5 款原生组件：主屏幕交互心流、黑白点阵专注热力图（小号 7 周 / 中号 15 周）、目标倒数日、锁屏可交互灵动岛与 iOS 控制中心一键番茄开关。")
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("系统集成与隐私安全")
        .navigationBarTitleDisplayMode(.inline)
        .alert(alertTitle, isPresented: $showingAlert) {
            Button("好", role: .cancel) {}
        } message: {
            Text(alertMessage)
        }
    }
}

// MARK: - Secondary Screen 6: Backup, Snapshot Time Machine & GitHub OTA Update

private struct BackupAndUpdateSettingsDetailView: View {
    @Environment(FlowStore.self) private var store

    private let updater = UpdateCheckerService.shared

    @State private var showingLocalSnapshotsSheet = false
    @State private var showingBackupExporter = false
    @State private var showingBackupImporter = false
    @State private var showingClearConfirm = false
    @State private var backupDocument: FlowBackupDocument?
    @State private var alertTitle: String = ""
    @State private var alertMessage: String = ""
    @State private var showingInfoAlert = false

    var body: some View {
        List {
            Section {
                HStack(spacing: 12) {
                    FlowSettingsRowIcon("info.circle")
                    Text("当前版本")
                    Spacer()
                    Text("v\(updater.currentAppVersion) (Build \(updater.currentBuildNumber))")
                        .font(.subheadline.monospacedDigit())
                        .foregroundStyle(.secondary)
                }

                Button {
                    Task { await updater.checkLatestRelease() }
                } label: {
                    HStack(spacing: 12) {
                        FlowSettingsRowIcon("arrow.triangle.2.circlepath")
                        Text("检查 GitHub 在线更新")
                            .foregroundStyle(.primary)
                        Spacer()
                        if updater.status == .checking {
                            ProgressView()
                        }
                    }
                }
                .disabled(updater.status == .checking)

                updateStatusView

                if let repoURL = URL(string: updater.repositoryHomeURL) {
                    Link(destination: repoURL) {
                        HStack(spacing: 12) {
                            FlowSettingsRowIcon("link")
                            Text("访问 GitHub 开源仓库 (Anymoice/Flow)")
                                .foregroundStyle(.primary)
                            Spacer()
                            Image(systemName: "arrow.up.right")
                                .font(.caption)
                                .foregroundStyle(.tertiary)
                        }
                    }
                }
            } header: {
                Text("版本与 GitHub Releases 更新")
            } footer: {
                if let checked = updater.lastCheckedAt {
                    Text("上次检查时间：\(checked.formatted(date: .abbreviated, time: .shortened))")
                } else {
                    Text("直接查询 GitHub Releases 接口检测是否有新构建的 Flow.ipa 安装包。")
                }
            }

            Section("快照时光机与 iCloud 云盘备份") {
                Button {
                    showingLocalSnapshotsSheet = true
                } label: {
                    HStack(spacing: 12) {
                        FlowSettingsRowIcon("clock.arrow.trianglehead.counterclockwise.rotate.90")
                        Text("本地自动快照时光机")
                            .foregroundStyle(.primary)
                        Spacer()
                        Text("\(store.listLocalBackupSnapshots().count) 个还原点")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                }

                Button {
                    backupDocument = FlowBackupDocument(data: store.exportFullBackupData())
                    showingBackupExporter = true
                } label: {
                    HStack(spacing: 12) {
                        FlowSettingsRowIcon("icloud.and.arrow.up")
                        Text("导出完整备份到“文件 / iCloud 云盘”")
                            .foregroundStyle(.primary)
                    }
                }

                Button {
                    showingBackupImporter = true
                } label: {
                    HStack(spacing: 12) {
                        FlowSettingsRowIcon("icloud.and.arrow.down")
                        Text("从“文件 / iCloud 云盘”恢复备份")
                            .foregroundStyle(.primary)
                    }
                }
            }

            Section("示例数据与重置") {
                Button {
                    store.resetDemoData()
                    showAlert(title: "已恢复示例数据", message: "演示待办、微习惯、子步骤模板、时间块与专注记录已重新载入。")
                } label: {
                    HStack(spacing: 12) {
                        FlowSettingsRowIcon("sparkles.rectangle.stack")
                        Text("恢复初始演示数据")
                            .foregroundStyle(.primary)
                    }
                }

                Button(role: .destructive) {
                    showingClearConfirm = true
                } label: {
                    HStack(spacing: 12) {
                        FlowSettingsRowIcon("trash", isDestructive: true)
                        Text("清空全部本地数据")
                            .foregroundStyle(FlowTheme.coral)
                    }
                }
            }
        }
        .listStyle(.insetGrouped)
        .navigationTitle("数据备份与版本更新")
        .navigationBarTitleDisplayMode(.inline)
        .sheet(isPresented: $showingLocalSnapshotsSheet) {
            LocalSnapshotTimeMachineSheet()
        }
        .fileExporter(
            isPresented: $showingBackupExporter,
            document: backupDocument,
            contentType: .json,
            defaultFilename: "Flow-Backup-v6.json"
        ) { result in
            switch result {
            case .success:
                showAlert(title: "备份已保存", message: "已成功写入系统“文件”或 iCloud Drive。")
            case .failure(let error):
                showAlert(title: "导出失败", message: error.localizedDescription)
            }
        }
        .fileImporter(
            isPresented: $showingBackupImporter,
            allowedContentTypes: [.json],
            allowsMultipleSelection: false
        ) { result in
            handleFileImportResult(result)
        }
        .alert("确认清空所有本地数据？", isPresented: $showingClearConfirm) {
            Button("取消", role: .cancel) {}
            Button("确认清空", role: .destructive) {
                store.clearAllData()
            }
        } message: {
            Text("此操作将清空当前设备中的全部待办、微习惯、时间块、徽章进度与专注记录（可随时从本地快照时光机或 iCloud 备份恢复）。")
        }
        .alert(alertTitle, isPresented: $showingInfoAlert) {
            Button("好", role: .cancel) {}
        } message: {
            Text(alertMessage)
        }
    }

    @ViewBuilder
    private var updateStatusView: some View {
        switch updater.status {
        case .idle, .checking:
            EmptyView()

        case .upToDate(let latestTag, _):
            HStack(spacing: 12) {
                FlowSettingsRowIcon("checkmark.seal.fill", tint: FlowTheme.emerald)
                Text("当前已是最新版本（GitHub 最新 Release：\(latestTag)）")
                    .font(.footnote)
                    .foregroundStyle(.secondary)
            }

        case .updateAvailable(let release):
            VStack(alignment: .leading, spacing: 8) {
                HStack {
                    Label("发现新版本 \(release.tagName)", systemImage: "sparkles")
                        .font(.subheadline.weight(.semibold))
                    Spacer()
                    if let ipa = release.ipaAsset {
                        Text(ipa.formattedSize)
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                }

                if let notes = release.body, !notes.isEmpty {
                    Text(notes)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                        .lineLimit(4)
                }

                let targetURLString = release.ipaAsset?.browserDownloadURL ?? release.htmlURL
                if let url = URL(string: targetURLString) {
                    Link(destination: url) {
                        Text(release.ipaAsset != nil ? "直接下载最新 Flow.ipa" : "前往 GitHub Releases 查看")
                            .font(.footnote.weight(.semibold))
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 10)
                    }
                    .flowFlatPrimaryButton(cornerRadius: 10)
                }
            }
            .padding(.vertical, 4)

        case .failed(let message):
            HStack(spacing: 12) {
                FlowSettingsRowIcon("exclamationmark.triangle.fill", tint: FlowTheme.amber)
                Text("检查失败：\(message)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }
        }
    }

    private func handleFileImportResult(_ result: Result<[URL], Error>) {
        switch result {
        case .success(let urls):
            guard let first = urls.first else { return }
            let secured = first.startAccessingSecurityScopedResource()
            defer { if secured { first.stopAccessingSecurityScopedResource() } }
            if let data = try? Data(contentsOf: first) {
                do {
                    try store.importFullBackupData(data)
                    showAlert(title: "恢复成功", message: "全部待办、微习惯、模板、日程、徽章记录与专注统计已无损恢复。")
                } catch {
                    showAlert(title: "备份格式无效", message: error.localizedDescription)
                }
            }
        case .failure(let error):
            showAlert(title: "读取失败", message: error.localizedDescription)
        }
    }

    private func showAlert(title: String, message: String) {
        alertTitle = title
        alertMessage = message
        showingInfoAlert = true
    }
}

private struct LocalSnapshotTimeMachineSheet: View {
    @Environment(FlowStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var snapshots: [LocalBackupFileSummary] = []
    @State private var noticeText: String?

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        if store.createManualLocalSnapshot() != nil {
                            snapshots = store.listLocalBackupSnapshots()
                            noticeText = "已创建当前时刻的本地快照还原点"
                        }
                    } label: {
                        HStack(spacing: 12) {
                            FlowSettingsRowIcon("plus.circle.fill")
                            Text("立即创建当前状态快照")
                                .fontWeight(.semibold)
                                .foregroundStyle(.primary)
                        }
                    }
                } footer: {
                    Text("Flow 每天首次启动时会自动在本地沙盒滚动保留最近 5 天的无损 JSON 快照。")
                }

                if let msg = noticeText {
                    Section {
                        Text(msg)
                            .font(.footnote)
                            .foregroundStyle(FlowTheme.emerald)
                    }
                }

                Section("可用本地还原点") {
                    if snapshots.isEmpty {
                        Text("暂无本地快照")
                            .foregroundStyle(.secondary)
                    } else {
                        ForEach(snapshots) { snap in
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(snap.fileName)
                                        .font(.footnote.weight(.medium))
                                        .lineLimit(1)
                                    Text("\(snap.createdAt.formatted(date: .numeric, time: .shortened)) · \(snap.formattedSize)")
                                        .font(.caption2.monospacedDigit())
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                Button("恢复") {
                                    try? store.restoreLocalSnapshot(snap)
                                    noticeText = "已成功回滚至 \(snap.fileName)"
                                }
                                .font(.caption.weight(.semibold))
                                .padding(.horizontal, 10)
                                .padding(.vertical, 5)
                                .flowFlatSecondaryButton(cornerRadius: 8)
                            }
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("本地快照时光机")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .confirmationAction) {
                    Button("完成") { dismiss() }
                }
            }
            .onAppear {
                snapshots = store.listLocalBackupSnapshots()
            }
        }
    }
}

struct AccountArchitectureSheet: View {
    @Environment(FlowStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    @State private var displayName: String = ""
    @State private var motto: String = ""
    @State private var avatarSymbol: String = "person.crop.circle.fill"
    @State private var reservedEmail: String = ""
    @State private var useApplePassBinding: Bool = false

    private let avatarCandidates = [
        "person.crop.circle.fill",
        "sparkles",
        "timer",
        "flame.fill",
        "book.closed.fill",
        "moon.stars.fill"
    ]

    var body: some View {
        NavigationStack {
            Form {
                Section("个人专注档案") {
                    TextField("昵称", text: $displayName)
                    TextField("专注座右铭", text: $motto)

                    Picker("默认头像（未佩戴勋章时显示）", selection: $avatarSymbol) {
                        ForEach(avatarCandidates, id: \.self) { sym in
                            Label(sym, systemImage: sym).tag(sym)
                        }
                    }
                }

                Section {
                    Toggle("启用云端通行证预绑定 (Sign in with Apple 架构)", isOn: $useApplePassBinding)
                    if useApplePassBinding {
                        TextField("预绑定 Apple ID 邮箱或标识", text: $reservedEmail)
                            .keyboardType(.emailAddress)
                            .textInputAutocapitalization(.never)
                    }
                } header: {
                    Text("未来云端账号系统预留")
                } footer: {
                    Text("本地唯一通行证 ID（\(store.profile.flowID)）已与 SwiftData 记录绑定。")
                }

                Section("底层原生引擎状态") {
                    LabeledContent("响应式引擎", value: "Swift @Observable (零轮询 120fps)")
                    LabeledContent("UI 视觉层级", value: "顶底原生玻璃 + 内页纯净扁平")
                    LabeledContent("主数据库引擎", value: store.isUsingSwiftData ? "Apple SwiftData (ORM)" : "JSON Local Store")
                    LabeledContent("数据表 Schema", value: "v6 (微习惯/模板/16枚勋章/热力图组件)")
                }
            }
            .navigationTitle("账号与引擎架构")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        var updated = store.profile
                        let trimmedName = displayName.trimmingCharacters(in: .whitespacesAndNewlines)
                        updated.displayName = trimmedName.isEmpty ? "Flow 专注者" : trimmedName
                        updated.motto = motto.trimmingCharacters(in: .whitespacesAndNewlines)
                        updated.avatarSymbol = avatarSymbol
                        updated.reservedEmail = reservedEmail.trimmingCharacters(in: .whitespacesAndNewlines)
                        updated.accountStatus = useApplePassBinding ? .appleIDReserved : .localPass
                        store.updateProfile(updated)
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
            .onAppear {
                displayName = store.profile.displayName
                motto = store.profile.motto
                avatarSymbol = store.profile.avatarSymbol
                reservedEmail = store.profile.reservedEmail
                useApplePassBinding = (store.profile.accountStatus == .appleIDReserved)
            }
        }
    }
}
