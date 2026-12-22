import SwiftUI
import UIKit
import UniformTypeIdentifiers

struct ProfileSettingsView: View {
    @EnvironmentObject private var store: FlowStore
    @StateObject private var updater = UpdateCheckerService.shared
    @StateObject private var eventKit = EventKitService.shared

    @State private var showingAccountSheet = false
    @State private var showingBackupExporter = false
    @State private var showingBackupImporter = false
    @State private var showingClearConfirm = false
    @State private var backupDocument: FlowBackupDocument?
    @State private var alertTitle: String = ""
    @State private var alertMessage: String = ""
    @State private var showingInfoAlert = false

    private var totalFocusHoursText: String {
        let valid = AnalyticsEngine.validSessions(from: store.sessions, minimumValidMinutes: store.preferences.minimumValidMinutes)
        let totalMins = Int(round(Double(valid.reduce(0) { $0 + $1.durationSeconds }) / 60.0))
        return FlowTheme.formatDurationMinutes(totalMins)
    }

    var body: some View {
        NavigationStack {
            List {
                // 1. Account & Future Cloud Pass Card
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
                    Text("当前使用本地 SwiftData 数据库存储；点击卡片可编辑个人档案、预绑定 Apple ID 云同步通行证。")
                }

                // 2. Appearance & Monochrome Icon Showcase
                Section("外观与黑白双模式图标") {
                    Picker("界面外观", selection: $store.appearanceMode) {
                        ForEach(AppearanceMode.allCases) { mode in
                            Text(mode.label).tag(mode)
                        }
                    }

                    HStack(spacing: 18) {
                        VStack(spacing: 6) {
                            FlowMonochromeIconPreview(forceDark: false, size: 58)
                            Text("浅色图标")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        VStack(spacing: 6) {
                            FlowMonochromeIconPreview(forceDark: true, size: 58)
                            Text("深色图标")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                        VStack(alignment: .leading, spacing: 4) {
                            Text("原生自适应桌面图标")
                                .font(.subheadline.weight(.medium))
                            Text("已内置 iOS 浅色、深色与系统染色（Tinted）三套 1024px 黑白矢量级图标，随系统桌面自动切换。")
                                .font(.caption2)
                                .foregroundStyle(.secondary)
                        }
                    }
                    .padding(.vertical, 4)
                }

                // 3. Base Pomodoro & Sound Settings
                Section("专注与基础设置") {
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

                // 4. Apple Native Ecosystem Permissions
                Section("Apple 原生系统集成") {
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

                // 5. GitHub Direct Update Checker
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

                // 6. iCloud Drive / Files Backup & Data Management
                Section("iCloud 云盘备份与数据管理") {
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
                        showAlert(title: "已恢复示例数据", message: "演示待办、时间块与专注统计记录已重新载入。")
                    }

                    Button("清空全部本地数据", role: .destructive) {
                        showingClearConfirm = true
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("我的")
            .sheet(isPresented: $showingAccountSheet) {
                AccountArchitectureSheet()
                    .environmentObject(store)
            }
            .fileExporter(
                isPresented: $showingBackupExporter,
                document: backupDocument,
                contentType: .json,
                defaultFilename: "Flow-Backup-v2.json"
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
                switch result {
                case .success(let urls):
                    guard let first = urls.first else { return }
                    let secured = first.startAccessingSecurityScopedResource()
                    defer { if secured { first.stopAccessingSecurityScopedResource() } }
                    if let data = try? Data(contentsOf: first) {
                        do {
                            try store.importFullBackupData(data)
                            showAlert(title: "恢复成功", message: "全部待办、日程与专注统计已导入 SwiftData 数据库。")
                        } catch {
                            showAlert(title: "备份格式无效", message: error.localizedDescription)
                        }
                    }
                case .failure(let error):
                    showAlert(title: "读取失败", message: error.localizedDescription)
                }
            }
            .alert("确认清空所有本地数据？", isPresented: $showingClearConfirm) {
                Button("取消", role: .cancel) {}
                Button("确认清空", role: .destructive) {
                    store.clearAllData()
                }
            } message: {
                Text("此操作将清空当前设备 SwiftData 中的全部待办、时间块与专注记录（建议先导出 iCloud 文件备份）。")
            }
            .alert(alertTitle, isPresented: $showingInfoAlert) {
                Button("好", role: .cancel) {}
            } message: {
                Text(alertMessage)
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
                            .foregroundStyle(FlowTheme.invertedForeground)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 9)
                            .background(Color.primary, in: RoundedRectangle(cornerRadius: 10, style: .continuous))
                    }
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

    private func showAlert(title: String, message: String) {
        alertTitle = title
        alertMessage = message
        showingInfoAlert = true
    }
}

struct AccountArchitectureSheet: View {
    @EnvironmentObject private var store: FlowStore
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
                    Text("未来多端账号系统预留")
                } footer: {
                    Text("本地唯一通行证 ID（\(store.profile.flowID)）已与 SwiftData 记录绑定。未来接入云端同步服务或付费开发者 CloudKit 容器时，可直接无损合并全部历史流水。")
                }

                Section("底层存储引擎状态") {
                    LabeledContent("主数据库引擎", value: store.isUsingSwiftData ? "Apple SwiftData (ORM)" : "JSON Local Store")
                    LabeledContent("数据表 Schema", value: "v2 (支持跨午夜切分)")
                    LabeledContent("快捷指令 / Siri", value: "AppIntents 已激活")
                }
            }
            .navigationTitle("账号与云架构")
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
