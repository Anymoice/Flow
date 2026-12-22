import SwiftUI
import UIKit

struct ContentView: View {
    @EnvironmentObject private var store: FlowStore
    @Environment(\.horizontalSizeClass) private var horizontalSizeClass

    var body: some View {
        ZStack(alignment: .bottom) {
            if horizontalSizeClass == .regular {
                NavigationSplitView {
                    List(AppTab.allCases, selection: Binding(
                        get: { Optional(store.selectedTab) },
                        set: { if let tab = $0 { store.selectedTab = tab } }
                    )) { tab in
                        Label(tab.title, systemImage: tab.symbolName)
                            .tag(tab)
                    }
                    .navigationTitle("Flow")
                } detail: {
                    activeTabRootView(for: store.selectedTab)
                }
            } else {
                TabView(selection: $store.selectedTab) {
                    ForEach(AppTab.allCases) { tab in
                        activeTabRootView(for: tab)
                            .tabItem {
                                Label(tab.title, systemImage: tab.symbolName)
                            }
                            .tag(tab)
                    }
                }
            }

            if store.activeTimer.phase != .idle && store.selectedTab != .timer {
                FloatingTimerBanner()
                    .padding(.horizontal, 16)
                    .padding(.bottom, horizontalSizeClass == .regular ? 20 : 58)
                    .transition(.move(edge: .bottom).combined(with: .opacity))
            }
        }
        .animation(.easeInOut(duration: 0.2), value: store.activeTimer.phase)
        .sheet(
            isPresented: Binding(
                get: { store.pendingAttributionSessionId != nil },
                set: { if !$0 { store.pendingAttributionSessionId = nil } }
            )
        ) {
            if let sessionId = store.pendingAttributionSessionId {
                SessionAttributionSheet(sessionId: sessionId)
                    .environmentObject(store)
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

private struct FloatingTimerBanner: View {
    @EnvironmentObject private var store: FlowStore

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

    private var clockText: String {
        FlowTheme.formatClock(store.activeTimer.remainingSeconds(at: store.now))
    }

    var body: some View {
        Button {
            store.selectedTab = .timer
        } label: {
            HStack(spacing: 12) {
                Circle()
                    .fill(store.activeTimer.phase == .paused ? FlowTheme.amber : Color.primary)
                    .frame(width: 8, height: 8)

                Text(boundTaskTitle)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Spacer(minLength: 8)

                if store.preferences.ambientPreset != .off && store.activeTimer.phase == .focusing {
                    Image(systemName: store.preferences.ambientPreset.symbolName)
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Text(clockText)
                    .font(.subheadline.monospacedDigit().weight(.semibold))
                    .foregroundStyle(.primary)

                Image(systemName: "chevron.right")
                    .font(.caption2.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
            .background(.regularMaterial, in: Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(Color.primary.opacity(0.10), lineWidth: 0.8)
            )
            .shadow(color: .black.opacity(0.08), radius: 8, y: 3)
        }
        .buttonStyle(.plain)
    }
}

struct SessionAttributionSheet: View {
    @EnvironmentObject private var store: FlowStore
    @Environment(\.dismiss) private var dismiss
    let sessionId: UUID
    @State private var quickNewTaskTitle = ""

    private var uncompletedTasks: [TaskItem] {
        store.tasks.filter { !$0.isCompleted }
    }

    var body: some View {
        NavigationStack {
            List {
                Section("新建并归属任务") {
                    HStack {
                        TextField("输入刚才专注的任务名称…", text: $quickNewTaskTitle)
                        Button("创建并绑定") {
                            let trimmed = quickNewTaskTitle.trimmingCharacters(in: .whitespacesAndNewlines)
                            guard !trimmed.isEmpty else { return }
                            let newTask = TaskItem(title: trimmed, category: "核心专注", priority: .medium, estimatedPomodoros: 1)
                            store.addTask(newTask)
                            store.attributeSession(sessionId, toTask: newTask)
                            dismiss()
                        }
                        .disabled(quickNewTaskTitle.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty)
                    }
                }

                if !uncompletedTasks.isEmpty {
                    Section("归属到已有待办") {
                        ForEach(uncompletedTasks) { task in
                            Button {
                                store.attributeSession(sessionId, toTask: task)
                                dismiss()
                            } label: {
                                HStack {
                                    VStack(alignment: .leading, spacing: 3) {
                                        Text(task.title)
                                            .foregroundStyle(.primary)
                                        Text(task.category)
                                            .font(.caption)
                                            .foregroundStyle(.secondary)
                                    }
                                    Spacer()
                                    Image(systemName: "arrow.up.right.circle")
                                        .foregroundStyle(.primary)
                                }
                            }
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("归类本次即兴专注")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("保持不绑定") {
                        store.pendingAttributionSessionId = nil
                        dismiss()
                    }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
