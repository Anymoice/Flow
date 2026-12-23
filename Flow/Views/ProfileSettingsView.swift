import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct ProfileSettingsView: View {
    @Environment(FlowStore.self) private var store
    @Environment(BiometricLockService.self) private var biometricLock

    private let updater = UpdateCheckerService.shared

    @State private var showingAccountSheet = false
    @State private var showingMilestoneSheet = false
    @State private var showingLocalSnapshotsSheet = false
    @State private var showingBackupExporter = false
    @State private var showingBackupImporter = false
    @State private var showingClearConfirm = false
    @State private var backupDocument: FlowBackupDocument?
    @State private var alertTitle: String = ""
    @State private var alertMessage: String = ""
    @State private var showingInfoAlert = false

    private var totalFocusHoursText: String {
        let valid = AnalyticsEngine.validSessions(
            from: store.sessions,
            minimumValidMinutes: store.preferences.minimumValidMinutes
        )
        let totalMins = Int(round(Double(valid.reduce(0) { $0 + $1.durationSeconds }) / 60.0))
        return FlowTheme.formatDurationMinutes(totalMins)
    }

    var body: some View {
        @Bindable var bindableStore = store

        NavigationStack {
            List {
                accountPassSection

                appearanceAndHierarchySection(appearanceMode: $bindableStore.appearanceMode)

                calendarCulturalSettingsSection

                milestoneAndPrivacySection

                focusAndPomodoroSettingsSection

                appleEcosystemPermissionsSection

                githubUpdateCheckerSection

                backupAndSnapshotsSection
            }
            .listStyle(.insetGrouped)
            .navigationTitle("我的")
            .sheet(isPresented: $showingAccountSheet) {
                AccountArchitectureSheet()
            }
            .sheet(isPresented: $showingMilestoneSheet) {
                MilestoneManagerSheet()
            }
            .sheet(isPresented: $showingLocalSnapshotsSheet) {
                LocalSnapshotTimeMachineSheet()
            }
            .fileExporter(
                isPresented: $showingBackupExporter,
                document: backupDocument,
                contentType: .json,
                defaultFilename: "Flow-Backup-v4.json"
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
                Text("此操作将清空当前设备 SwiftData 中的全部待办、时间块与专注记录（可随时从本地快照时光机或 iCloud 备份恢复）。")
            }
            .alert(alertTitle, isPresented: $showingInfoAlert) {
                Button("好", role: .cancel) {}
            } message: {
                Text(alertMessage)
            }
        }
    }

    // MARK: - Sections

    private var accountPassSection: some View {
        Section {
            Button {
                showingAccountSheet = true
            } label: {
                HStack(spacing: 14) {
                    ZStack {
                        Circle()
                            .fill(Color.primary.opacity(0.08))
                            .frame(width: 56, height: 56)
                        Image(systemName: store.profile.avatarSymbol)
                            .font(.system(size: 28))
                            .foregroundStyle(.primary)
                    }

                    VStack(alignment: .leading, spacing: 4) {
                        HStack(spacing: 6) {
                            Text(store.profile.displayName)
                                .font(.headline)
                                .foregroundStyle(.primary)
                            Text(store.profile.accountStatus.badgeTitle)
                                .font(.caption2.weight(.medium))
                                .padding(.horizontal, 6)
                                .padding(.vertical, 2)
                                .background(Color.primary.opacity(0.09), in: Capsule())
                                .foregroundStyle(.secondary)
                        }

                        Text(store.profile.motto)
                            .font(.caption)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)

                        Text("ID: \(store.profile.flowID) · 累计专注 \(totalFocusHoursText)")
                            .font(.caption2.monospacedDigit())
                            .foregroundStyle(.tertiary)
                    }

                    Spacer()
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundStyle(.tertiary)
                }
                .padding(.vertical, 4)
            }
        } header: {
            Text("账号与通行证")
        } footer: {
            Text("基于 @Observable 零轮询架构与本地 SwiftData 数据库驱动；点击卡片可编辑个人档案与预绑定 Apple ID。")
        }
    }

    private func appearanceAndHierarchySection(appearanceMode: Binding<AppearanceMode>) -> some View {
        Section("黑白扁平界面与原生导航层级") {
            Picker("界面外观", selection: appearanceMode) {
                ForEach(AppearanceMode.allCases) { mode in
                    Text(mode.label).tag(mode)
                }
            }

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
                        .font(.subheadline.weight(.medium))
                    Text("顶部功能键与底部标签栏调用 Apple 原生 Liquid Glass，所有页面内容区统一采用零模糊黑白扁平化设计。")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(.vertical, 4)
        }
    }

    private var calendarCulturalSettingsSection: some View {
        Section {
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

            Toggle(
                "显示中国法定节假日（休 / 班角标）",
                isOn: Binding(
                    get: { store.preferences.showChineseStatutoryHolidays },
                    set: { store.setShowChineseStatutoryHolidays($0) }
                )
            )

            Toggle(
                "显示农历与传统黄历（干支 / 节气 / 宜忌）",
                isOn: Binding(
                    get: { store.preferences.showChineseAlmanac },
                    set: { store.setShowChineseAlmanac($0) }
                )
            )
        } header: {
            Text("日历节日、法定调休与传统黄历")
        } footer: {
            Text("也可直接在“日历”页右上角地球按钮一键切换；开启中国法定节假日后，“工作日”周期任务会自动跳过法定休假并识别周末调休上班日。")
        }
    }

    private var milestoneAndPrivacySection: some View {
        Section("倒数日目标与隐私安全") {
            Button {
                showingMilestoneSheet = true
            } label: {
                HStack {
                    Label("管理重要倒数日 / 里程碑", systemImage: "flag.checkered")
                        .foregroundStyle(.primary)
                    Spacer()
                    if let primary = store.primaryPinnedMilestone {
                        let days = primary.daysRemaining()
                        Text("\(primary.title) · \(days >= 0 ? "D-\(days)" : "D+\(abs(days))")")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    } else {
                        Text("\(store.milestones.count) 个")
                            .font(.caption)
                            .foregroundStyle(.secondary)
                    }
                    Image(systemName: "chevron.right")
                        .font(.caption2)
                        .foregroundStyle(.tertiary)
                }
            }

            Toggle(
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
            ) {
                Label("启用\(biometricLock.biometricTypeLabel)隐私锁", systemImage: biometricLock.biometricSymbolName)
            }

            if store.preferences.biometricLockEnabled {
                Button {
                    biometricLock.lockIfNeeded(enabled: true)
                } label: {
                    Label("立即锁定 Flow", systemImage: "lock.fill")
                }
            }
        }
    }

    private var focusAndPomodoroSettingsSection: some View {
        Section("专注、常亮桌面钟与基础设置") {
            Stepper(
                "每日专注目标：\(store.preferences.dailyGoalMinutes) 分钟",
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

            Stepper(
                "单轮番茄时长：\(store.preferences.focusMinutes) 分钟",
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

            Stepper(
                "短休息 / 长休息：\(store.preferences.shortBreakMinutes) / \(store.preferences.longBreakMinutes) 分钟",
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

            Toggle(
                "横屏桌面时钟保持屏幕常亮",
                isOn: Binding(
                    get: { store.preferences.deskClockKeepAwake },
                    set: {
                        var p = store.preferences
                        p.deskClockKeepAwake = $0
                        store.updatePreferences(p)
                    }
                )
            )

            Toggle(
                "专注完成后弹出星级评分与复盘",
                isOn: Binding(
                    get: { store.preferences.promptReflectionAfterFocus },
                    set: {
                        var p = store.preferences
                        p.promptReflectionAfterFocus = $0
                        store.updatePreferences(p)
                    }
                )
            )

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

            Picker(
                "默认原生合成白噪音",
                selection: Binding(
                    get: { store.preferences.ambientPreset },
                    set: { store.setAmbientPreset($0) }
                )
            ) {
                ForEach(AmbientSoundPreset.allCases) { preset in
                    Text(preset.label).tag(preset)
                }
            }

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

    private var appleEcosystemPermissionsSection: some View {
        Section("Apple 原生系统集成（含控制中心组件）") {
            Toggle(
                "锁屏实时活动与灵动岛 (ActivityKit)",
                isOn: Binding(
                    get: { store.preferences.liveActivityEnabled },
                    set: {
                        var p = store.preferences
                        p.liveActivityEnabled = $0
                        store.updatePreferences(p)
                    }
                )
            )

            Toggle(
                "日历时间轴叠加系统日程 (EventKit)",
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

            Button {
                Task {
                    let count = await store.importIncompleteAppleReminders()
                    showAlert(
                        title: "系统提醒事项同步",
                        message: count > 0 ? "成功导入 \(count) 条未完成提醒事项。" : "没有发现新的未完成系统提醒事项。"
                    )
                }
            } label: {
                Label("一键导入系统“提醒事项”", systemImage: "checklist")
            }

            Button {
                SystemIntegrationService.shared.reindexSpotlightTasks(store.tasks)
                showAlert(title: "Spotlight 索引已刷新", message: "现在可在 iPhone 主屏幕下拉搜索直接定位你的待办事项。")
            } label: {
                Label("重建主屏下拉 Spotlight 索引", systemImage: "magnifyingglass")
            }
        }
    }

    private var githubUpdateCheckerSection: some View {
        Section {
            HStack {
                Text("当前版本")
                Spacer()
                Text("v\(updater.currentAppVersion) (Build \(updater.currentBuildNumber))")
                    .font(.subheadline.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            Button {
                Task { await updater.checkLatestRelease() }
            } label: {
                HStack {
                    Label("检查 GitHub 更新", systemImage: "arrow.triangle.2.circlepath")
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
                    HStack {
                        Label("访问 GitHub 开源仓库 (Anymoice/Flow)", systemImage: "link")
                        Spacer()
                        Image(systemName: "arrow.up.right")
                            .font(.caption)
                            .foregroundStyle(.tertiary)
                    }
                }
            }
        } header: {
            Text("版本与 GitHub 更新检查")
        } footer: {
            if let checked = updater.lastCheckedAt {
                Text("上次检查时间：\(checked.formatted(date: .abbreviated, time: .shortened))")
            } else {
                Text("直接读取 GitHub Releases 接口检测是否有新打包的 Flow.ipa。")
            }
        }
    }

    private var backupAndSnapshotsSection: some View {
        Section("快照时光机、iCloud 云盘备份与数据管理") {
            Button {
                showingLocalSnapshotsSheet = true
            } label: {
                HStack {
                    Label("本地自动快照时光机", systemImage: "clock.arrow.trianglehead.counterclockwise.rotate.90")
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
                Label("导出备份到“文件 / iCloud 云盘”", systemImage: "icloud.and.arrow.up")
            }

            Button {
                showingBackupImporter = true
            } label: {
                Label("从“文件 / iCloud 云盘”恢复备份", systemImage: "icloud.and.arrow.down")
            }

            Button("恢复初始演示数据") {
                store.resetDemoData()
                showAlert(title: "已恢复示例数据", message: "演示待办、时间块、倒数日与专注统计记录已重新载入。")
            }

            Button("清空全部本地数据", role: .destructive) {
                showingClearConfirm = true
            }
        }
    }

    @ViewBuilder
    private var updateStatusView: some View {
        switch updater.status {
        case .idle, .checking:
            EmptyView()

        case .upToDate(let latestTag, _):
            HStack(spacing: 8) {
                Image(systemName: "checkmark.seal.fill")
                    .foregroundStyle(FlowTheme.emerald)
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
            HStack(spacing: 8) {
                Image(systemName: "exclamationmark.triangle.fill")
                    .foregroundStyle(FlowTheme.amber)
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
                    showAlert(title: "恢复成功", message: "全部待办、日程、倒数日与专注统计已导入 SwiftData 数据库。")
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
                        Label("立即创建当前状态快照", systemImage: "plus.circle.fill")
                            .fontWeight(.semibold)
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

                    Picker("头像徽章", selection: $avatarSymbol) {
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
                    LabeledContent("数据表 Schema", value: "v4 (中外节日/法定调休/离线黄历)")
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
