# AGENTS.md — Autonomous Agent Engineering Guide for Flow (iOS / iPadOS)

This repository (`Anymoice/Flow`, bundle identifier `com.anymoice.flow`) is a pure native SwiftUI monochrome productivity suite for **iPhone and iPad** combining To-Do (Eisenhower Matrix & NLP quick capture), Cultural Calendar (Chinese/Western holidays, State Council statutory rest/workdays, offline Traditional Almanac & 24h draggable TimeBlocks), Chronograph Focus Timer (Scene Presets, Live Activities, Control Center Widget, Ambient Audio & Desk Clock), Focus Analytics (Swift Charts & vector A4 PDF reports), and Monochrome Achievement Badges (`AchievementBadgeService`).

Every autonomous coding agent (**Google Antigravity**, **Gemini CLI**, etc.) MUST follow all rules below when planning, editing, testing, and shipping changes.

---

## 1. Non-Negotiable Product & Visual Rules

1. **Strictly iOS & iPadOS Only (`TARGETED_DEVICE_FAMILY: "1,2"`)**:
   - **NEVER** add a macOS target, Mac Catalyst target, or macOS desktop UI. This app is exclusively built for iPhone and iPad.
2. **Strict Visual Hierarchy — Native Liquid Glass Navigation vs. Pure Flat Content**:
   - **Allowed Liquid Glass Surfaces (ONLY Two Places)**:
     1. Bottom `TabView` (`Tab`, `.tabBarMinimizeBehavior(.onScrollDown)`, and `.tabViewBottomAccessory`).
     2. Top `NavigationStack` `.toolbar` action buttons (`ToolbarItem`, `ToolbarItemGroup`, and `ToolbarSpacer`).
   - **Mandatory Pure Flat Content Everywhere Else**:
     - Every in-page card, list, calendar grid, almanac panel, timeline block, focus control button, chart container, badge medal card, sheet, and privacy overlay **MUST** use clean, zero-blur monochrome flat design matching the `待办` (To-Do) and `我的` (Me) `.insetGrouped` style.
     - Always use the flat design modifiers in `Flow/Core/Theme.swift`: `.flowFlatCard()`, `.flowFlatCapsule()`, `.flowFlatPrimaryButton()`, `.flowFlatSecondaryButton()`, and `FlowSettingsRowIcon` (uniform 28x28pt rounded-square icon container on 100% of settings rows).
     - **NEVER** introduce `.glassEffect(...)`, `GlassEffectContainer`, `.buttonStyle(.glass)`, or `.buttonStyle(.glassProminent)` inside page content views.
3. **Locked 120fps Runtime Smoothness**:
   - Keep `FlowStore` on `@MainActor @Observable` with **zero 1Hz global timer** (use wall-clock timestamps + exact deadline `Task.sleep` wakeup + leaf-only `TimelineView` inside ticking clock subviews).
   - Maintain O(1) derived caches (`cachedTodayFocusMinutes`, `cachedTotalFocusMinutes`, `cachedPeakStartHour`, `cachedPomodorosByTask`, `badgeStatuses`, `streakFreezeStatus`, `CalendarAlmanacService.dayCache`), 350ms debounced persistence (`schedulePersistence`), and non-blocking `EventKit` / `CoreSpotlight` calls.
   - Decompose complex SwiftUI `body` expressions into small private subviews so `swiftc` type-checks instantaneously without exponential type-inference blowups.

---

## 2. Repository Structure & Target Isolation

- `project.yml`: XcodeGen specification defining two iOS targets (`Flow` application + `FlowWidgets` widget extension).
- `Shared/`: Compiled into **both** `Flow` and `FlowWidgets` (`FlowActivityAttributes.swift`, `FlowWidgetIntents.swift`).
  - **CRITICAL**: Files in `Shared/` and `FlowWidgets/` MUST NOT reference app-target-only types (`FlowTheme`, `FlowStore`, `CalendarAlmanacService`, `AchievementBadgeService`, `HolidayDisplayMode`, etc.).
- `Flow/Core/`: `Models.swift`, `Theme.swift`, `FlowStore.swift`, `SwiftDataEntities.swift`, `AnalyticsEngine.swift`.
- `Flow/Services/`: `AchievementBadgeService.swift`, `CalendarAlmanacService.swift`, `NaturalLanguageService.swift`, `EventKitService.swift`, `AmbientAudioService.swift`, `LiveActivityManager.swift`, `BiometricLockService.swift`, `PDFReportService.swift`, `SystemIntegrationService.swift`, `FlowAppIntents.swift`, `UpdateCheckerService.swift`.
- `Flow/Views/`: `ContentView.swift`, `TodoListView.swift`, `CalendarTimelineView.swift`, `PomodoroView.swift`, `AnalyticsView.swift`, `ProfileSettingsView.swift`.
- `FlowWidgets/`: `FlowWidgetsBundle.swift` (`FlowTodayFocusWidget`, `FlowMilestoneCountdownWidget`, `FlowFocusLiveActivity`, `FlowFocusControlWidget`).
- `scripts/verify_core.swift`: Fast headless unit test suite executed on every local check and CI run.

---

## 3. Mandatory Pre-Commit Verification Commands

Before committing or opening a PR, ALWAYS execute all three verification steps and ensure zero warnings/errors:

```bash
# 1. Validate Info.plist XML syntax
plutil -lint Flow/Info.plist FlowWidgets/Info.plist

# 2. Parse-check every Swift source file across app and widget targets
find Flow Shared FlowWidgets -name "*.swift" -print0 | xargs -0 swiftc -parse

# 3. Compile and execute the headless unit test suite
swiftc \
  Flow/Core/Models.swift \
  Flow/Core/AnalyticsEngine.swift \
  Flow/Services/CalendarAlmanacService.swift \
  Flow/Services/AchievementBadgeService.swift \
  Flow/Services/NaturalLanguageService.swift \
  Flow/Services/UpdateCheckerService.swift \
  scripts/verify_core.swift \
  -o /tmp/verify_core
/tmp/verify_core
```

> **Headless Test Rule**: Never add unconditional `import SwiftUI` or `import UIKit` to `Models.swift`, `AnalyticsEngine.swift`, `CalendarAlmanacService.swift`, `AchievementBadgeService.swift`, `NaturalLanguageService.swift`, or `UpdateCheckerService.swift`.

---

## 4. CI / Cloud IPA Packaging Rules (`.github/workflows/build-ipa.yml`)

- **Runner & SDK**: Keep `macos-26-intel` with `Xcode 26.6+` (`iphoneos26.5`+ SDK) and `UIDesignRequiresCompatibility = false` in `Flow/Info.plist`.
- **Low-RAM Fast Build Flags (DO NOT REMOVE)**:
  - Keep `-jobs 2 SWIFT_COMPILATION_MODE=singlefile SWIFT_OPTIMIZATION_LEVEL=-Osize COMPILER_INDEX_STORE_ENABLE=NO DEBUG_INFORMATION_FORMAT=dwarf`.
- **Unsigned Extension Embedding**:
  - Keep `Flow` and `FlowWidgets` built as separate schemes without an Xcode `Embed App Extensions` phase in `project.yml`; CI manually copies `FlowWidgets.appex` into `Flow.app/PlugIns/` and signs both ad-hoc (`codesign --force --sign - --timestamp=none`) to produce `Flow.ipa`.
