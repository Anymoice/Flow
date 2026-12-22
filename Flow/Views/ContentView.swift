import SwiftUI
import UIKit

struct ContentView: View {
    @EnvironmentObject private var store: FlowStore

    var body: some View {
        ZStack(alignment: .bottom) {
            TabView(selection: $store.selectedTab) {
                TodoListView()
                    .tabItem {
                        Label("待办", systemImage: "checklist")
                    }
                    .tag(AppTab.todo)

                CalendarTimelineView()
                    .tabItem {
                        Label("日历", systemImage: "calendar.day.timeline.left")
                    }
                    .tag(AppTab.calendar)

                PomodoroView()
                    .tabItem {
                        Label("专注", systemImage: "timer")
                    }
                    .tag(AppTab.timer)

                AnalyticsView()
                    .tabItem {
                        Label("统计", systemImage: "chart.bar.xaxis")
                    }
                    .tag(AppTab.analytics)
            }

            if store.activeTimer.phase != .idle && store.selectedTab != .timer {
                FloatingTimerBanner()
                    .padding(.horizontal, 16)
                    .padding(.bottom, 58)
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
        let secs = store.activeTimer.remainingSeconds(at: store.now)
        return FlowTheme.formatClock(secs)
    }

    var body: some View {
        Button {
            store.selectedTab = .timer
        } label: {
            HStack(spacing: 12) {
                Circle()
                    .fill(store.activeTimer.phase == .paused ? FlowTheme.amber : FlowTheme.coral)
                    .frame(width: 8, height: 8)

                Text(boundTaskTitle)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Spacer(minLength: 8)

                Text(clockText)
                    .font(.subheadline.monospacedDigit().weight(.semibold))
                    .foregroundStyle(FlowTheme.accent)

                Image(systemName: "chevron.right")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 11)
            .background(.ultraThinMaterial, in: Capsule())
            .overlay(
                Capsule()
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 1)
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
                                        .foregroundStyle(FlowTheme.accent)
                                }
                            }
                        }
                    }
                }
            }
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
