# AGENTS.md — Autonomous Agent Engineering Guide for Flow (iOS / iPadOS)

This repository (`Anymoice/Flow`, bundle identifier `com.anymoice.flow`) is a pure native SwiftUI monochrome productivity suite for **iPhone and iPad** combining To-Do (Eisenhower Matrix & NLP quick capture), Cultural Calendar (Chinese/Western holidays, State Council statutory rest/workdays, offline Traditional Almanac & 24h draggable TimeBlocks), Chronograph Focus Timer (Live Activities, Control Center Widget, Ambient Audio & Desk Clock), and Focus Analytics (Swift Charts & vector A4 PDF reports).

Every autonomous coding agent (**Google Jules**, **Google Antigravity**, **Gemini CLI**, etc.) MUST follow all rules below when planning, editing, testing, and shipping changes.

---

## 1. Non-Negotiable Product & Visual Rules

1. **Strictly iOS & iPadOS Only (`TARGETED_DEVICE_FAMILY: "1,2"`)**:
   - **NEVER** add a macOS target, Mac Catalyst target, or macOS desktop UI. This app is exclusively built for iPhone and iPad.
2. **Strict Visual Hierarchy — Native Liquid Glass Navigation vs. Pure Flat Content**:
   - **Allowed Liquid Glass Surfaces (ONLY Two Places)**:
     1. Bottom `TabView` (`Tab`, `.tabBarMinimizeBehavior(.onScrollDown)`, and `.tabViewBottomAccessory`).
     2. Top `NavigationStack` `.toolbar` action buttons (`ToolbarItem`, `ToolbarItemGroup`, and `ToolbarSpacer`).
   - **Mandatory Pure Flat Content Everywhere Else**:
     - Every in-page card, list, calendar grid, almanac panel, timeline block, focus control button, chart container, sheet, and privacy overlay **MUST** use clean, zero-blur monochrome flat design matching the `待办` (To-Do) and `我的` (Me) `.insetGrouped` style.
     - Always use the flat design modifiers in `Flow/Core/Theme.swift`: `.flowFlatCard()`, `.flowFlatCapsule()`, `.flowFlatPrimaryButton()`, and `.flowFlatSecondaryButton()`.
     - **NEVER** introduce `.glassEffect(...)`, `GlassEffectContainer`, `.buttonStyle(.glass)`, or `.buttonStyle(.glassProminent)` inside page content views.
3. **Locked 120fps Runtime Smoothness**:
   - Keep `FlowStore` on `@MainActor @Observable` with **zero 1Hz global timer** (use wall-clock timestamps + exact deadline `Task.sleep` wakeup + leaf-only `TimelineView` inside ticking clock subviews).
   - Maintain O(1) derived caches (`cachedTodayFocusMinutes`, `cachedPeakStartHour`, `cachedPomodorosByTask`, `CalendarAlmanacService.dayCache`), 350ms debounced persistence (`schedulePersistence`), and non-blocking `EventKit` / `CoreSpotlight` calls.
   - Decompose complex SwiftUI `body` expressions into small private subviews so `swiftc` type-checks instantaneously without exponential type-inference blowups.

---

## 2. Repository Structure & Target Isolation

- `project.yml`: XcodeGen specification defining two iOS targets (`Flow` application + `FlowWidgets` widget extension).
- `Shared/`: Compiled into **both** `Flow` and `FlowWidgets` (`FlowActivityAttributes.swift`, `FlowWidgetIntents.swift`).
  - **CRITICAL**: Files in `Shared/` and `FlowWidgets/` MUST NOT reference app-target-only types (`FlowTheme`, `FlowStore`, `CalendarAlmanacService`, `HolidayDisplayMode`, etc.). Communicate across targets via `FlowWidgetSummarySnapshot` and `FlowWidgetActionBridge`.
- `Flow/Core/`: `Models.swift`, `Theme.swift`, `FlowStore.swift`, `SwiftDataEntities.swift`, `AnalyticsEngine.swift`.
- `Flow/Services/`: `CalendarAlmanacService.swift`, `NaturalLanguageService.swift`, `EventKitService.swift`, `AmbientAudioService.swift`, `LiveActivityManager.swift`, `BiometricLockService.swift`, `PDFReportService.swift`, `SystemIntegrationService.swift`, `FlowAppIntents.swift`, `UpdateCheckerService.swift`.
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
  Flow/Services/NaturalLanguageService.swift \
  Flow/Services/UpdateCheckerService.swift \
  scripts/verify_core.swift \
  -o /tmp/verify_core
/tmp/verify_core
```

> **Headless Test Rule**: Never add unconditional `import SwiftUI` or `import UIKit` to `Models.swift`, `AnalyticsEngine.swift`, `CalendarAlmanacService.swift`, `NaturalLanguageService.swift`, or `UpdateCheckerService.swift` so `/tmp/verify_core` builds cleanly in any macOS CLI or Linux Swift VM environment. Always add unit tests to `scripts/verify_core.swift` for new business logic.

---

## 4. CI / Cloud IPA Packaging Rules (`.github/workflows/build-ipa.yml`)

- **Runner & SDK**: Keep `macos-26-intel` with `Xcode 26.6+` (`iphoneos26.5`+ SDK) and `UIDesignRequiresCompatibility = false` in `Flow/Info.plist`. Do not use iOS 27.0-only unguarded symbols that are absent from `iphoneos26.5` (guard iOS 26.0 / 26.1 APIs with `if #available(iOS 26.0, *)` / `if #available(iOS 26.1, *)`).
- **Low-RAM Fast Build Flags (DO NOT REMOVE)**:
  - Keep `-jobs 2 SWIFT_COMPILATION_MODE=singlefile SWIFT_OPTIMIZATION_LEVEL=-Osize COMPILER_INDEX_STORE_ENABLE=NO DEBUG_INFORMATION_FORMAT=dwarf`. Switching to `wholemodule` `-O` or complex multi-mark `TupleChartContent` in `Swift Charts` causes runner RAM OOM on `macos-26-intel`.
- **Unsigned Extension Embedding**:
  - Keep `Flow` and `FlowWidgets` built as separate schemes without an Xcode `Embed App Extensions` phase in `project.yml`; CI manually copies `FlowWidgets.appex` into `Flow.app/PlugIns/` and signs both ad-hoc (`codesign --force --sign - --timestamp=none`) to produce `Flow.ipa`.
- **Version Bumps & Backward-Compatible Data Migration**:
  - Whenever releasing a new version (e.g., `0.5.0` / Build `5`), update:
    1. `project.yml` (`MARKETING_VERSION` & `CURRENT_PROJECT_VERSION`)
    2. `Flow/Services/UpdateCheckerService.swift` fallback version/build strings
    3. `.github/workflows/build-ipa.yml` default `TAG_NAME` and release notes
    4. `FlowDatabaseSnapshot` & `FlowStore` persistence migration (`decodeIfPresent` defaults for all new fields so existing user data migrates without loss).
