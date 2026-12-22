import SwiftUI
import UIKit

struct PomodoroView: View {
    @EnvironmentObject private var store: FlowStore
    @State private var showingTaskPicker = false
    @State private var showingSettings = false

    private var boundTask: TaskItem? {
        guard let tid = store.activeTimer.selectedTaskId else { return nil }
        return store.tasks.first { $0.id == tid }
    }

    private var ringProgress: CGFloat {
        let timer = store.activeTimer
        if timer.mode == .stopwatch && !timer.phase.isBreak {
            let elapsed = Double(timer.currentElapsedSeconds(at: store.now))
            let unit = Double(max(60, store.preferences.focusMinutes * 60))
            return CGFloat((elapsed.truncatingRemainder(dividingBy: unit)) / unit)
        }
        guard timer.plannedDurationSeconds > 0 else { return 0 }
        let rem = Double(timer.remainingSeconds(at: store.now))
        let total = Double(timer.plannedDurationSeconds)
        return CGFloat(max(0.0, min(1.0, 1.0 - (rem / total))))
    }

    private var ringColor: Color {
        if store.activeTimer.phase.isBreak || (store.activeTimer.phase == .paused && store.activeTimer.phaseBeforePause?.isBreak == true) {
            return FlowTheme.emerald
        }
        if store.activeTimer.phase == .paused {
            return FlowTheme.amber
        }
        return FlowTheme.accent
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 22) {
                    if store.activeTimer.phase == .idle {
                        Picker("专注模式", selection: Binding(
                            get: { store.activeTimer.mode },
                            set: { store.setTimerMode($0) }
                        )) {
                            ForEach(FocusMode.allCases) { mode in
                                Text(mode.label).tag(mode)
                            }
                        }
                        .pickerStyle(.segmented)
                        .padding(.horizontal, 24)
                    }

                    taskBindingChip

                    timerRingDial
                        .padding(.vertical, 8)

                    cycleDotsIndicator

                    controlButtonsRow

                    recentTodaySessionsSection
                }
                .padding(.vertical, 14)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("专注")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        showingSettings = true
                    } label: {
                        Image(systemName: "slider.horizontal.3")
                    }
                }
            }
            .sheet(isPresented: $showingTaskPicker) {
                FocusTaskPickerSheet()
                    .environmentObject(store)
            }
            .sheet(isPresented: $showingSettings) {
                TimerSettingsSheet()
                    .environmentObject(store)
            }
        }
    }

    private var taskBindingChip: some View {
        Button {
            showingTaskPicker = true
        } label: {
            HStack(spacing: 8) {
                Circle()
                    .fill(boundTask.map { FlowTheme.categoryColor($0.category) } ?? Color.secondary)
                    .frame(width: 8, height: 8)

                Text(boundTask?.title ?? "即兴专注（未绑定任务，结束后可归类）")
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.primary)
                    .lineLimit(1)

                Image(systemName: "chevron.up.chevron.down")
                    .font(.caption2)
                    .foregroundStyle(.secondary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 10)
            .background(Color(uiColor: .secondarySystemGroupedBackground), in: Capsule())
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 20)
    }

    private var timerRingDial: some View {
        let displaySeconds = store.activeTimer.remainingSeconds(at: store.now)
        return ZStack {
            Circle()
                .stroke(Color.primary.opacity(0.07), lineWidth: 14)

            Circle()
                .trim(from: 0, to: ringProgress)
                .stroke(
                    ringColor,
                    style: StrokeStyle(lineWidth: 14, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .animation(.linear(duration: 0.4), value: ringProgress)

            VStack(spacing: 8) {
                Text(store.activeTimer.phase.title)
                    .font(.subheadline.weight(.medium))
                    .foregroundStyle(.secondary)

                Text(FlowTheme.formatClock(displaySeconds))
                    .font(.system(size: 54, weight: .semibold, design: .rounded).monospacedDigit())
                    .foregroundStyle(.primary)

                if let task = boundTask {
                    Text("\(task.category) · 已完成 \(store.completedPomodorosCount(for: task.id))/\(task.estimatedPomodoros) 番茄")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Text(store.activeTimer.mode == .pomodoro
                         ? "单轮 \(store.preferences.focusMinutes) 分钟 · 防休眠漂移计时"
                         : "正向记录心流时长")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(24)
        }
        .frame(width: 268, height: 268)
    }

    private var cycleDotsIndicator: some View {
        let total = max(2, store.preferences.cyclesBeforeLongBreak)
        let currentCycleInGroup = store.activeTimer.completedFocusCycles % total
        return HStack(spacing: 8) {
            ForEach(0..<total, id: \.self) { index in
                Capsule()
                    .fill(index < currentCycleInGroup ? FlowTheme.accent : Color.primary.opacity(0.12))
                    .frame(width: index < currentCycleInGroup ? 20 : 10, height: 6)
            }
            Text("本组第 \(currentCycleInGroup)/\(total) 轮")
                .font(.caption2)
                .foregroundStyle(.secondary)
                .padding(.leading, 4)
        }
    }

    @ViewBuilder
    private var controlButtonsRow: some View {
        switch store.activeTimer.phase {
        case .idle:
            Button {
                store.startTimerPhase()
            } label: {
                Label("开始专注", systemImage: "play.fill")
                    .font(.headline)
                    .foregroundStyle(.white)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 15)
                    .background(FlowTheme.accent, in: RoundedRectangle(cornerRadius: 16))
            }
            .padding(.horizontal, 32)

        case .focusing:
            HStack(spacing: 14) {
                Button {
                    store.pauseTimer()
                } label: {
                    Label("暂停", systemImage: "pause.fill")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
                }
                .foregroundStyle(.primary)

                Button {
                    store.finishOrStopActiveTimer(markCompleted: true)
                } label: {
                    Label("提前完成", systemImage: "checkmark")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(FlowTheme.emerald, in: RoundedRectangle(cornerRadius: 14))
                }
            }
            .padding(.horizontal, 28)

        case .paused:
            VStack(spacing: 10) {
                HStack(spacing: 14) {
                    Button {
                        store.resumeTimer()
                    } label: {
                        Label("继续", systemImage: "play.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(.white)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(FlowTheme.accent, in: RoundedRectangle(cornerRadius: 14))
                    }

                    Button {
                        store.finishOrStopActiveTimer(markCompleted: false)
                    } label: {
                        Label("结束本轮", systemImage: "stop.fill")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(FlowTheme.coral)
                            .frame(maxWidth: .infinity)
                            .padding(.vertical, 14)
                            .background(FlowTheme.coral.opacity(0.12), in: RoundedRectangle(cornerRadius: 14))
                    }
                }
            }
            .padding(.horizontal, 28)

        case .shortBreak, .longBreak:
            HStack(spacing: 14) {
                Button {
                    store.pauseTimer()
                } label: {
                    Label("暂停休息", systemImage: "pause.fill")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14))
                }
                .foregroundStyle(.primary)

                Button {
                    store.skipBreak()
                } label: {
                    Label("跳过休息", systemImage: "forward.end.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(.white)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(FlowTheme.emerald, in: RoundedRectangle(cornerRadius: 14))
                }
            }
            .padding(.horizontal, 28)
        }
    }

    private var recentTodaySessionsSection: some View {
        let cal = Calendar.current
        let todayList = store.sessions.filter { cal.isDateInToday($0.startedAt) }
        return VStack(alignment: .leading, spacing: 10) {
            HStack {
                Text("今日专注流水")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text("共 \(todayList.count) 条")
                    .font(.caption)
                    .foregroundStyle(.secondary)
            }

            if todayList.isEmpty {
                Text("今天还没有记录，点击上方“开始专注”开启第一轮心流。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
            } else {
                ForEach(todayList.prefix(5)) { session in
                    HStack {
                        Circle()
                            .fill(FlowTheme.categoryColor(session.categorySnapshot))
                            .frame(width: 8, height: 8)
                        Text(session.taskTitleSnapshot)
                            .font(.footnote.weight(.medium))
                            .lineLimit(1)
                        Spacer()
                        Text("\(max(1, Int(round(Double(session.durationSeconds) / 60.0)))) 分钟")
                            .font(.caption.monospacedDigit())
                            .foregroundStyle(.secondary)
                    }
                    .padding(.horizontal, 14)
                    .padding(.vertical, 10)
                    .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 11))
                }
            }
        }
        .padding(.horizontal, 20)
        .padding(.top, 8)
    }
}

private struct FocusTaskPickerSheet: View {
    @EnvironmentObject private var store: FlowStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationStack {
            List {
                Section {
                    Button {
                        store.activeTimer.selectedTaskId = nil
                        store.activeTimer.selectedTimeBlockId = nil
                        store.saveToDisk()
                        dismiss()
                    } label: {
                        HStack {
                            Text("即兴专注（暂不绑定任务）")
                                .foregroundStyle(.primary)
                            Spacer()
                            if store.activeTimer.selectedTaskId == nil {
                                Image(systemName: "checkmark")
                                    .foregroundStyle(FlowTheme.accent)
                            }
                        }
                    }
                }

                Section("绑定未完成待办") {
                    ForEach(store.tasks.filter { !$0.isCompleted }) { task in
                        Button {
                            store.activeTimer.selectedTaskId = task.id
                            store.saveToDisk()
                            dismiss()
                        } label: {
                            HStack {
                                VStack(alignment: .leading, spacing: 3) {
                                    Text(task.title)
                                        .foregroundStyle(.primary)
                                    Text("\(task.category) · 已完成 \(store.completedPomodorosCount(for: task.id))/\(task.estimatedPomodoros) 番茄")
                                        .font(.caption)
                                        .foregroundStyle(.secondary)
                                }
                                Spacer()
                                if store.activeTimer.selectedTaskId == task.id {
                                    Image(systemName: "checkmark")
                                        .foregroundStyle(FlowTheme.accent)
                                }
                            }
                        }
                    }
                }
            }
            .navigationTitle("选择专注目标")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("完成") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}

struct TimerSettingsSheet: View {
    @EnvironmentObject private var store: FlowStore
    @Environment(\.dismiss) private var dismiss

    @State private var focusMinutes: Int = 25
    @State private var shortBreakMinutes: Int = 5
    @State private var longBreakMinutes: Int = 15
    @State private var cyclesBeforeLongBreak: Int = 4
    @State private var minimumValidMinutes: Int = 2
    @State private var showingClearConfirm = false

    var body: some View {
        NavigationStack {
            Form {
                Section("番茄节律配置") {
                    Stepper("单轮专注时长：\(focusMinutes) 分钟", value: $focusMinutes, in: 5...120, step: 5)
                    Stepper("短休息时长：\(shortBreakMinutes) 分钟", value: $shortBreakMinutes, in: 1...30)
                    Stepper("长休息时长：\(longBreakMinutes) 分钟", value: $longBreakMinutes, in: 5...45, step: 5)
                    Stepper("长休息间隔：每 \(cyclesBeforeLongBreak) 轮", value: $cyclesBeforeLongBreak, in: 2...8)
                }

                Section("统计口径") {
                    Stepper("最短有效专注阈值：\(minimumValidMinutes) 分钟", value: $minimumValidMinutes, in: 1...10)
                    Text("中途放弃且不足该时长的误触记录不会计入统计图表。")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                }

                Section("本地数据管理") {
                    Button("恢复示例演示数据") {
                        store.resetDemoData()
                        dismiss()
                    }
                    Button("清空所有本地任务与记录", role: .destructive) {
                        showingClearConfirm = true
                    }
                }
            }
            .navigationTitle("专注设置")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("取消") { dismiss() }
                }
                ToolbarItem(placement: .confirmationAction) {
                    Button("保存") {
                        store.updatePreferences(
                            TimerPreferences(
                                focusMinutes: focusMinutes,
                                shortBreakMinutes: shortBreakMinutes,
                                longBreakMinutes: longBreakMinutes,
                                cyclesBeforeLongBreak: cyclesBeforeLongBreak,
                                minimumValidMinutes: minimumValidMinutes
                            )
                        )
                        dismiss()
                    }
                }
            }
            .alert("确认清空所有本地数据？", isPresented: $showingClearConfirm) {
                Button("取消", role: .cancel) {}
                Button("确认清空", role: .destructive) {
                    store.clearAllData()
                    dismiss()
                }
            } message: {
                Text("此操作将清空当前设备上的所有待办、时间块和专注统计记录。")
            }
            .onAppear {
                let p = store.preferences
                focusMinutes = p.focusMinutes
                shortBreakMinutes = p.shortBreakMinutes
                longBreakMinutes = p.longBreakMinutes
                cyclesBeforeLongBreak = p.cyclesBeforeLongBreak
                minimumValidMinutes = p.minimumValidMinutes
            }
        }
    }
}
