import SwiftUI
import UIKit

struct ContentView: View {
    @Environment(FlowStore.self) private var store
    @Environment(BiometricLockService.self) private var biometricLock
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass
    @Environment(\.verticalSizeClass) private var verticalSizeClass

    private var showAccessoryMiniTimer: Bool {
        store.activeTimer.phase != .idle && store.selectedTab != .timer
    }

    private var shouldShowLandscapeDeskClock: Bool {
        if store.isDeskClockPresented {
            return true
        }
        return verticalSizeClass == .compact
            && horizontalSizeClass != .regular
            && (store.activeTimer.phase != .idle || store.selectedTab == .timer)
    }

    var body: some View {
        @Bindable var bindableStore = store

        ZStack {
            mainNavigationContainer(selection: $bindableStore.selectedTab)

            if shouldShowLandscapeDeskClock {
                LandscapeDeskClockOverlay()
                    .transition(.opacity)
                    .zIndex(10)
            }

            if store.preferences.biometricLockEnabled && biometricLock.isLocked {
                BiometricPrivacyShieldView()
                    .transition(.opacity)
                    .zIndex(20)
            }
        }
        .animation(.snappy(duration: 0.25), value: store.activeTimer.phase)
        .animation(.easeInOut(duration: 0.2), value: biometricLock.isLocked)
        .sheet(
            isPresented: Binding(
                get: { store.pendingReflectionSessionId != nil },
                set: { if !$0 { store.pendingReflectionSessionId = nil } }
            )
        ) {
            if let sessionId = store.pendingReflectionSessionId {
                SessionReflectionSheet(sessionId: sessionId)
            }
        }
    }

    @ViewBuilder
    private func mainNavigationContainer(selection: Binding<AppTab>) -> some View {
        if horizontalSizeClass == .regular {
            iPadSplitNavigation(selection: selection)
        } else {
            iPhoneNativeTabNavigation(selection: selection)
        }
    }

    private func iPadSplitNavigation(selection: Binding<AppTab>) -> some View {
        ZStack(alignment: .bottom) {
            NavigationSplitView {
                List(AppTab.allCases, selection: Binding(
                    get: { Optional(selection.wrappedValue) },
                    set: { if let tab = $0 { selection.wrappedValue = tab } }
                )) { tab in
                    Label(tab.title, systemImage: tab.symbolName)
                        .tag(tab)
                }
                .navigationTitle("Flow")
            } detail: {
                activeTabRootView(for: selection.wrappedValue)
            }

            if showAccessoryMiniTimer {
                LiquidGlassMiniTimerAccessory()
                    .padding(.horizontal, 24)
                    .padding(.bottom, 20)
                    .frame(maxWidth: 480)
            }
        }
    }

    @ViewBuilder
    private func iPhoneNativeTabNavigation(selection: Binding<AppTab>) -> some View {
        let baseTabView = TabView(selection: selection) {
            ForEach(AppTab.allCases) { tab in
                Tab(tab.title, systemImage: tab.symbolName, value: tab) {
                    activeTabRootView(for: tab)
                }
            }
        }

        if #available(iOS 26.1, *) {
            baseTabView
                .tabBarMinimizeBehavior(.onScrollDown)
                .applyiOS27TabBarPlacementIfAvailable()
                .tabViewBottomAccessory(isEnabled: showAccessoryMiniTimer) {
                    LiquidGlassMiniTimerAccessory()
                }
        } else if #available(iOS 26.0, *) {
            if showAccessoryMiniTimer {
                baseTabView
                    .tabBarMinimizeBehavior(.onScrollDown)
                    .tabViewBottomAccessory {
                        LiquidGlassMiniTimerAccessory()
                    }
            } else {
                baseTabView
                    .tabBarMinimizeBehavior(.onScrollDown)
            }
        } else {
            ZStack(alignment: .bottom) {
                baseTabView
                if showAccessoryMiniTimer {
                    LiquidGlassMiniTimerAccessory()
                        .flowGlassCapsule(interactive: true)
                        .padding(.horizontal, 16)
                        .padding(.bottom, 58)
                }
            }
        }
    }

    @ViewBuilder
    private func activeTabRootView(for tab: AppTab) -> some View {
        switch tab {
        case .todo:
            TodoListView()
        case .calendar:
            CalendarTimelineView()
        case .timer:
            PomodoroView()
        case .analytics:
            AnalyticsView()
        case .profile:
            ProfileSettingsView()
        }
    }
}

private extension View {
    @ViewBuilder
    func applyiOS27TabBarPlacementIfAvailable() -> some View {
        #if compiler(>=6.3)
        if #available(iOS 27.0, *) {
            self.defaultTabBarPlacement(.tabBar)
        } else {
            self
        }
        #else
        self
        #endif
    }
}

/// Native iOS 26 / iOS 27 TabViewBottomAccessory content using a leaf-only TimelineView so zero sibling views redraw.
private struct LiquidGlassMiniTimerAccessory: View {
    @Environment(FlowStore.self) private var store

    private var boundTaskTitle: String {
        if store.activeTimer.phase.isBreak {
            return store.activeTimer.phase.title
        }
        if let tid = store.activeTimer.selectedTaskId,
           let task = store.tasks.first(where: { $0.id == tid }) {
            return task.title
        }
        return "即兴专注进行中"
    }

    var body: some View {
        HStack(spacing: 10) {
            Button {
                store.selectedTab = .timer
            } label: {
                HStack(spacing: 8) {
                    Circle()
                        .fill(store.activeTimer.phase == .paused ? FlowTheme.amber : Color.primary)
                        .frame(width: 8, height: 8)

                    Text(boundTaskTitle)
                        .font(.subheadline.weight(.medium))
                        .foregroundStyle(.primary)
                        .lineLimit(1)

                    Spacer(minLength: 6)

                    TimelineView(.periodic(from: .now, by: 1.0)) { context in
                        Text(FlowTheme.formatClock(store.activeTimer.remainingSeconds(at: context.date)))
                            .font(.subheadline.monospacedDigit().weight(.semibold))
                            .foregroundStyle(.primary)
                    }
                }
                .contentShape(Rectangle())
            }
            .buttonStyle(.plain)

            Button {
                if store.activeTimer.phase == .paused {
                    store.resumeTimer()
                } else {
                    store.pauseTimer()
                }
            } label: {
                Image(systemName: store.activeTimer.phase == .paused ? "play.fill" : "pause.fill")
                    .font(.caption.weight(.bold))
                    .frame(width: 28, height: 28)
            }
            .buttonStyle(.plain)
        }
        .padding(.horizontal, 14)
        .padding(.vertical, 6)
    }
}

/// Full-screen monochrome Always-On Desk / StandBy Clock for landscape focus
struct LandscapeDeskClockOverlay: View {
    @Environment(FlowStore.self) private var store
    @State private var showControls: Bool = true

    private var taskTitle: String {
        if store.activeTimer.phase.isBreak {
            return store.activeTimer.phase.title
        }
        if let tid = store.activeTimer.selectedTaskId,
           let task = store.tasks.first(where: { $0.id == tid }) {
            return task.title
        }
        return "FLOW · 心流专注"
    }

    var body: some View {
        ZStack {
            Color.black.ignoresSafeArea()

            VStack(spacing: 14) {
                HStack {
                    HStack(spacing: 8) {
                        Circle()
                            .fill(store.activeTimer.phase == .paused ? Color.orange : Color.white)
                            .frame(width: 8, height: 8)
                        Text(taskTitle)
                            .font(.subheadline.weight(.medium))
                            .foregroundStyle(Color.white.opacity(0.78))
                            .lineLimit(1)
                    }

                    Spacer()

                    if showControls {
                        FlowGlassGroup(spacing: 10) {
                            HStack(spacing: 10) {
                                Button {
                                    if store.activeTimer.phase == .idle {
                                        store.startTimerPhase()
                                    } else if store.activeTimer.phase == .paused {
                                        store.resumeTimer()
                                    } else {
                                        store.pauseTimer()
                                    }
                                } label: {
                                    Image(systemName: (store.activeTimer.phase == .idle || store.activeTimer.phase == .paused) ? "play.fill" : "pause.fill")
                                        .foregroundStyle(.white)
                                        .frame(width: 36, height: 36)
                                }
                                .flowGlassButtonStyle()

                                Button {
                                    store.isDeskClockPresented = false
                                } label: {
                                    Image(systemName: "arrow.down.right.and.arrow.up.left")
                                        .foregroundStyle(.white)
                                        .frame(width: 36, height: 36)
                                }
                                .flowGlassButtonStyle()
                            }
                        }
                    }
                }
                .padding(.horizontal, 28)
                .padding(.top, 16)

                Spacer()

                TimelineView(.periodic(from: .now, by: 1.0)) { context in
                    let secs = store.activeTimer.remainingSeconds(at: context.date)
                    Text(FlowTheme.formatClock(secs))
                        .font(.system(size: 112, weight: .ultraLight, design: .default).monospacedDigit())
                        .foregroundStyle(.white)
                        .minimumScaleFactor(0.5)
                        .lineLimit(1)
                        .padding(.horizontal, 24)
                }

                Spacer()

                HStack(spacing: 16) {
                    let total = max(2, store.preferences.cyclesBeforeLongBreak)
                    let cur = store.activeTimer.completedFocusCycles % total
                    HStack(spacing: 6) {
                        ForEach(0..<total, id: \.self) { idx in
                            Capsule()
                                .fill(idx < cur ? Color.white : Color.white.opacity(0.22))
                                .frame(width: idx < cur ? 18 : 7, height: 5)
                        }
                    }
                    Text(store.preferences.deskClockKeepAwake ? "常亮桌面时钟已开启" : "轻触屏幕隐藏控制栏")
                        .font(.caption2)
                        .foregroundStyle(Color.white.opacity(0.45))
                }
                .padding(.bottom, 18)
            }
        }
        .contentShape(Rectangle())
        .onTapGesture {
            withAnimation(.easeInOut(duration: 0.2)) {
                showControls.toggle()
            }
        }
        .onAppear {
            if store.preferences.deskClockKeepAwake {
                UIApplication.shared.isIdleTimerDisabled = true
            }
        }
        .onDisappear {
            UIApplication.shared.isIdleTimerDisabled = false
        }
    }
}

/// Face ID / Passcode privacy shield overlay built with iOS 26/27 Liquid Glass
private struct BiometricPrivacyShieldView: View {
    @Environment(BiometricLockService.self) private var biometricLock

    var body: some View {
        ZStack {
            Rectangle()
                .fill(.ultraThinMaterial)
                .ignoresSafeArea()

            VStack(spacing: 20) {
                FlowMonochromeIconPreview(size: 76)

                VStack(spacing: 6) {
                    Text("Flow 已锁定")
                        .font(.title3.weight(.bold))
                    Text("使用\(biometricLock.biometricTypeLabel)验证身份以保护专注与日程隐私")
                        .font(.footnote)
                        .foregroundStyle(.secondary)
                        .multilineTextAlignment(.center)
                }

                if let err = biometricLock.lastErrorMessage {
                    Text(err)
                        .font(.caption2)
                        .foregroundStyle(FlowTheme.coral)
                        .multilineTextAlignment(.center)
                }

                Button {
                    Task { _ = await biometricLock.unlock() }
                } label: {
                    Label("使用\(biometricLock.biometricTypeLabel)解锁", systemImage: biometricLock.biometricSymbolName)
                        .font(.subheadline.weight(.semibold))
                        .padding(.horizontal, 18)
                        .padding(.vertical, 6)
                }
                .flowProminentButtonStyle()
                .disabled(biometricLock.isAuthenticating)
            }
            .padding(28)
            .frame(maxWidth: 320)
            .flowGlassCard(cornerRadius: 24)
        }
    }
}

/// Post-focus reflection, 1-5 star flow rating & optional impromptu task attribution sheet
struct SessionReflectionSheet: View {
    @Environment(FlowStore.self) private var store
    @Environment(\.dismiss) private var dismiss

    let sessionId: UUID
    @State private var selectedRating: Int = 5
    @State private var reflectionNote: String = ""
    @State private var selectedTaskId: UUID?
    @State private var quickNewTaskTitle: String = ""

    private var targetSession: FocusSession? {
        store.sessions.first { $0.id == sessionId }
    }

    private var isImpromptuSession: Bool {
        targetSession?.taskId == nil
    }

    private var pendingTasks: [TaskItem] {
        store.tasks.filter { !$0.isCompleted }
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("本轮心流质量评分") {
                    HStack(spacing: 14) {
                        ForEach(1...5, id: \.self) { star in
                            Button {
                                selectedRating = star
                                store.triggerSelectionHaptic()
                            } label: {
                                Image(systemName: star <= selectedRating ? "star.fill" : "star")
                                    .font(.title2)
                                    .foregroundStyle(star <= selectedRating ? Color.primary : Color.secondary.opacity(0.4))
                            }
                            .buttonStyle(.plain)
                        }
                        Spacer()
                        Text("\(selectedRating) / 5")
                            .font(.subheadline.monospacedDigit().weight(.semibold))
                            .foregroundStyle(.secondary)
                    }
                    .padding(.vertical, 4)

                    TextField("一句话记录刚才的推进成果或卡点（可选）…", text: $reflectionNote, axis: .vertical)
                        .lineLimit(2...4)
                }

                if isImpromptuSession {
                    Section("归属本次即兴专注（可选）") {
                        Picker("关联已有待办", selection: $selectedTaskId) {
                            Text("保持“即兴专注”").tag(UUID?.none)
                            ForEach(pendingTasks) { task in
                                Text(task.title).tag(UUID?.some(task.id))
                            }
                        }

                        if selectedTaskId == nil {
                            TextField("或直接新建并归属任务名称…", text: $quickNewTaskTitle)
                        }
                    }
                }
            }
            .navigationTitle("专注完成复盘")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("跳过") {
                        store.pendingReflectionSessionId = nil
                        dismiss()
                    }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        commitReflection()
                        dismiss()
                    }
                    .fontWeight(.semibold)
                }
            }
        }
        .presentationDetents([.medium, .large])
    }

    private func commitReflection() {
        var resolvedTask: TaskItem?
        if let tid = selectedTaskId {
            resolvedTask = store.tasks.first { $0.id == tid }
        } else {
            let trimmed = quickNewTaskTitle.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty {
                let created = TaskItem(title: trimmed, category: "核心专注", priority: .medium, estimatedPomodoros: 1)
                store.addTask(created)
                resolvedTask = created
            }
        }

        store.saveSessionReflection(
            sessionId: sessionId,
            rating: selectedRating,
            note: reflectionNote,
            attributedTask: resolvedTask
        )
    }
}
