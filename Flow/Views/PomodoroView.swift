import SwiftUI
import UIKit
import TipKit

struct PomodoroView: View {
    @EnvironmentObject private var store: FlowStore
    @StateObject private var audioService = AmbientAudioService.shared
    @State private var showingTaskPicker = false
    @State private var showingSoundPopover = false

    private let liveActivityTip = FocusLiveActivityTip()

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

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(spacing: 20) {
                    TipView(liveActivityTip)
                        .padding(.horizontal, 20)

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

                    taskBindingButton

                    monochromeChronographDial
                        .padding(.vertical, 6)

                    statusAndCycleRow

                    nativeControlButtons

                    ambientAudioControlStrip

                    recentTodaySessionsList
                }
                .padding(.vertical, 12)
            }
            .background(Color(uiColor: .systemGroupedBackground))
            .navigationTitle("专注")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    if store.preferences.liveActivityEnabled {
                        Label("灵动岛就绪", systemImage: "iphone")
                            .labelStyle(.iconOnly)
                            .foregroundStyle(.secondary)
                    }
                }
                ToolbarItem(placement: .topBarTrailing) {
                    Menu {
                        Section("白噪音音色（AVAudioEngine 原生合成）") {
                            Picker("环境音", selection: Binding(
                                get: { store.preferences.ambientPreset },
                                set: { store.setAmbientPreset($0) }
                            )) {
                                ForEach(AmbientSoundPreset.allCases) { preset in
                                    Label(preset.label, systemImage: preset.symbolName)
                                        .tag(preset)
                                }
                            }
                        }

                        Section("快速切换单轮时长") {
                            ForEach([15, 25, 35, 45, 60], id: \.self) { mins in
                                Button {
                                    var prefs = store.preferences
                                    prefs.focusMinutes = mins
                                    store.updatePreferences(prefs)
                                } label: {
                                    HStack {
                                        Text("\(mins) 分钟")
                                        if store.preferences.focusMinutes == mins {
                                            Image(systemName: "checkmark")
                                        }
                                    }
                                }
                                .disabled(store.activeTimer.phase != .idle)
                            }
                        }
                    } label: {
                        Image(systemName: store.preferences.ambientPreset == .off ? "waveform.circle" : "waveform.circle.fill")
                    }
                }
            }
            .sheet(isPresented: $showingTaskPicker) {
                FocusTaskPickerSheet()
                    .environmentObject(store)
            }
        }
    }

    private var taskBindingButton: some View {
        Button {
            showingTaskPicker = true
        } label: {
            HStack(spacing: 8) {
                Circle()
                    .fill(Color.primary)
                    .frame(width: 7, height: 7)

                Text(boundTask?.title ?? "即兴专注 · 完成后可归属任务")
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
            .overlay(
                Capsule()
                    .strokeBorder(Color.primary.opacity(0.08), lineWidth: 0.8)
            )
        }
        .buttonStyle(.plain)
        .padding(.horizontal, 20)
    }

    private var monochromeChronographDial: some View {
        let displaySeconds = store.activeTimer.remainingSeconds(at: store.now)
        return ZStack {
            // 60 monochrome watch graduation ticks
            Canvas { context, size in
                let center = CGPoint(x: size.width / 2, y: size.height / 2)
                let outerR = size.width / 2 - 2
                for tick in 0..<60 {
                    let isMajor = (tick % 5 == 0)
                    let angle = Double(tick) * (2.0 * Double.pi / 60.0)
                    let innerR = outerR - (isMajor ? 10 : 5)
                    var p = Path()
                    p.move(to: CGPoint(x: center.x + CGFloat(cos(angle)) * innerR, y: center.y + CGFloat(sin(angle)) * innerR))
                    p.addLine(to: CGPoint(x: center.x + CGFloat(cos(angle)) * outerR, y: center.y + CGFloat(sin(angle)) * outerR))
                    context.stroke(
                        p,
                        with: .color(Color.primary.opacity(isMajor ? 0.28 : 0.10)),
                        style: StrokeStyle(lineWidth: isMajor ? 1.6 : 1.0, lineCap: .round)
                    )
                }
            }

            Circle()
                .stroke(Color.primary.opacity(0.08), lineWidth: 11)
                .padding(20)

            Circle()
                .trim(from: 0, to: ringProgress)
                .stroke(
                    Color.primary,
                    style: StrokeStyle(lineWidth: 11, lineCap: .round)
                )
                .rotationEffect(.degrees(-90))
                .padding(20)
                .animation(.linear(duration: 0.35), value: ringProgress)

            VStack(spacing: 8) {
                Text(store.activeTimer.phase.title.uppercased())
                    .font(.caption.weight(.semibold))
                    .tracking(1.2)
                    .foregroundStyle(.secondary)

                Text(FlowTheme.formatClock(displaySeconds))
                    .font(.system(size: 54, weight: .light, design: .default).monospacedDigit())
                    .foregroundStyle(.primary)

                if let task = boundTask {
                    Text("\(task.category) · \(store.completedPomodorosCount(for: task.id))/\(task.estimatedPomodoros) 番茄")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                } else {
                    Text(store.preferences.liveActivityEnabled ? "灵动岛与锁屏实时同步中" : "时间戳抗休眠漂移引擎")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
            .padding(28)
        }
        .frame(width: 284, height: 284)
    }

    private var statusAndCycleRow: some View {
        let total = max(2, store.preferences.cyclesBeforeLongBreak)
        let currentCycleInGroup = store.activeTimer.completedFocusCycles % total
        return HStack(spacing: 8) {
            ForEach(0..<total, id: \.self) { index in
                Capsule()
                    .fill(index < currentCycleInGroup ? Color.primary : Color.primary.opacity(0.14))
                    .frame(width: index < currentCycleInGroup ? 20 : 8, height: 5)
            }
            Text("循环 \(currentCycleInGroup)/\(total)")
                .font(.caption2.monospacedDigit())
                .foregroundStyle(.secondary)
                .padding(.leading, 4)
        }
    }

    @ViewBuilder
    private var nativeControlButtons: some View {
        switch store.activeTimer.phase {
        case .idle:
            Button {
                store.startTimerPhase()
            } label: {
                Label("开始专注", systemImage: "play.fill")
                    .font(.headline)
                    .foregroundStyle(FlowTheme.invertedForeground)
                    .frame(maxWidth: .infinity)
                    .padding(.vertical, 15)
                    .background(Color.primary, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
            }
            .buttonStyle(.plain)
            .padding(.horizontal, 32)

        case .focusing:
            HStack(spacing: 12) {
                Button {
                    store.pauseTimer()
                } label: {
                    Label("暂停", systemImage: "pause.fill")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)

                Button {
                    store.finishOrStopActiveTimer(markCompleted: true)
                } label: {
                    Label("完成本轮", systemImage: "checkmark")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(FlowTheme.invertedForeground)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Color.primary, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 28)

        case .paused:
            HStack(spacing: 12) {
                Button {
                    store.resumeTimer()
                } label: {
                    Label("继续", systemImage: "play.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(FlowTheme.invertedForeground)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Color.primary, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)

                Button {
                    store.finishOrStopActiveTimer(markCompleted: false)
                } label: {
                    Label("放弃本轮", systemImage: "xmark")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(FlowTheme.coral)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 28)

        case .shortBreak, .longBreak:
            HStack(spacing: 12) {
                Button {
                    store.pauseTimer()
                } label: {
                    Label("暂停休息", systemImage: "pause.fill")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)

                Button {
                    store.skipBreak()
                } label: {
                    Label("跳过休息", systemImage: "forward.end.fill")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(FlowTheme.invertedForeground)
                        .frame(maxWidth: .infinity)
                        .padding(.vertical, 14)
                        .background(Color.primary, in: RoundedRectangle(cornerRadius: 14, style: .continuous))
                }
                .buttonStyle(.plain)
            }
            .padding(.horizontal, 28)
        }
    }

    private var ambientAudioControlStrip: some View {
        VStack(spacing: 10) {
            HStack {
                Label("原生合成白噪音", systemImage: store.preferences.ambientPreset.symbolName)
                    .font(.footnote.weight(.medium))
                Spacer()
                Picker("白噪音", selection: Binding(
                    get: { store.preferences.ambientPreset },
                    set: { store.setAmbientPreset($0) }
                )) {
                    ForEach(AmbientSoundPreset.allCases) { preset in
                        Text(preset.label).tag(preset)
                    }
                }
                .pickerStyle(.menu)
            }

            if store.preferences.ambientPreset != .off {
                HStack(spacing: 10) {
                    Image(systemName: "speaker.fill")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                    Slider(
                        value: Binding(
                            get: { store.preferences.ambientVolume },
                            set: { store.setAmbientVolume($0) }
                        ),
                        in: 0.05...1.0
                    )
                    Image(systemName: "speaker.wave.3.fill")
                        .font(.caption2)
                        .foregroundStyle(.secondary)
                }
            }
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
        .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 14, style: .continuous))
        .padding(.horizontal, 20)
    }

    private var recentTodaySessionsList: some View {
        let cal = Calendar.current
        let todayList = store.sessions.filter { cal.isDateInToday($0.startedAt) }
        return VStack(alignment: .leading, spacing: 8) {
            HStack {
                Text("今日专注流水")
                    .font(.subheadline.weight(.semibold))
                Spacer()
                Text("\(todayList.count) 条")
                    .font(.caption.monospacedDigit())
                    .foregroundStyle(.secondary)
            }

            if todayList.isEmpty {
                Text("暂无今日流水，点击开始专注后将自动同步至灵动岛与 SwiftData 数据库。")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .frame(maxWidth: .infinity, alignment: .leading)
                    .padding(14)
                    .background(Color(uiColor: .secondarySystemGroupedBackground), in: RoundedRectangle(cornerRadius: 12))
            } else {
                ForEach(todayList.prefix(5)) { session in
                    HStack {
                        Circle()
                            .fill(Color.primary)
                            .frame(width: 6, height: 6)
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
                                    .foregroundStyle(.primary)
                            }
                        }
                    }
                }

                Section("绑定待完成事项") {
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
                                        .foregroundStyle(.primary)
                                }
                            }
                        }
                    }
                }
            }
            .listStyle(.insetGrouped)
            .navigationTitle("选择专注目标")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("关闭") { dismiss() }
                }
            }
        }
        .presentationDetents([.medium, .large])
    }
}
