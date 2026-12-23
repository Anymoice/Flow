# GEMINI.md — Project Context & Autonomous Workflow Rules for Flow

You are developing **Flow** (`Anymoice/Flow`, `com.anymoice.flow`), a high-contrast monochrome native SwiftUI productivity app exclusively for **iOS and iPadOS**.

Read and strictly enforce every architectural, UI, testing, and CI rule below (mirrors `AGENTS.md`).

## Core Mandates

1. **Platform**: Strictly **iOS & iPadOS only** (`TARGETED_DEVICE_FAMILY: "1,2"`, `platform: iOS`). Never add a macOS or Mac Catalyst target.
2. **UI Visual Hierarchy (Strict Rule)**:
   - **Native Apple Liquid Glass**: ONLY on the bottom `TabView` (`.tabBarMinimizeBehavior(.onScrollDown)` + `.tabViewBottomAccessory`) and top `NavigationStack` `.toolbar` action buttons (`ToolbarItem` + `ToolbarSpacer`).
   - **Pure Monochrome Flat Content Everywhere Else**: All interior page views, cards, calendar cells, almanac cards, 24h `TimeBlock` cards, focus buttons, analytics charts, sheets, and lock overlays MUST use pure flat surfaces matching `待办` and `我的` (`.insetGrouped` lists + `.flowFlatCard()`, `.flowFlatCapsule()`, `.flowFlatPrimaryButton()`, `.flowFlatSecondaryButton()` from `Flow/Core/Theme.swift`).
   - **Zero Content Glass**: Never use `.glassEffect`, `GlassEffectContainer`, `.buttonStyle(.glass)`, or `.buttonStyle(.glassProminent)` inside page content views.
3. **120fps Performance**:
   - Preserve `@MainActor @Observable FlowStore` with zero 1Hz global timer, leaf-only `TimelineView` for active countdown text/rings, O(1) lookup caches, and 350ms debounced persistence.
   - Break SwiftUI views into small sub-components for fast type-checking and minimal diff invalidation.
4. **Target Isolation (`Flow` vs. `FlowWidgets`)**:
   - `Shared/` and `FlowWidgets/` must never reference types defined only under `Flow/` (such as `FlowTheme`, `FlowStore`, `CalendarAlmanacService`, or `HolidayDisplayMode`).
5. **Backward-Compatible User Data**:
   - Every new property on `Codable` models (`TaskItem`, `TimeBlock`, `FocusSession`, `TimerPreferences`, `FlowDatabaseSnapshot`, `FlowWidgetSummarySnapshot`) must use `decodeIfPresent` with sensible defaults so existing users upgrading via `Flow.ipa` never lose data.

## Required Verification Before Commit / Push

Always run and pass:

```bash
plutil -lint Flow/Info.plist FlowWidgets/Info.plist
find Flow Shared FlowWidgets -name "*.swift" -print0 | xargs -0 swiftc -parse
swiftc \
  Flow/Core/Models.swift \
  Flow/Core/AnalyticsEngine.swift \
  Flow/Services/CalendarAlmanacService.swift \
  Flow/Services/NaturalLanguageService.swift \
  Flow/Services/UpdateCheckerService.swift \
  scripts/verify_core.swift \
  -o /tmp/verify_core && /tmp/verify_core
```

If an iOS SDK (`xcrun --sdk iphoneos --show-sdk-path`) and `xcodegen` are available in the environment, also run `xcodegen generate` and verify `FlowWidgets` and `Flow` build cleanly.

## GitHub Actions Cloud IPA Build Rules (`.github/workflows/build-ipa.yml`)

- Runner: `macos-26-intel` (`Xcode 26.6+`, `iphoneos26.5`+ SDK).
- Keep `-jobs 2 SWIFT_COMPILATION_MODE=singlefile SWIFT_OPTIMIZATION_LEVEL=-Osize COMPILER_INDEX_STORE_ENABLE=NO DEBUG_INFORMATION_FORMAT=dwarf` and flat single-`LineMark` `Swift Charts` series so CI builds finish in ~3 minutes under 800 MB RAM without OOM.
- Keep `Flow` and `FlowWidgets` as separate schemes with manual `.appex` embedding + ad-hoc signing (`codesign --force --sign - --timestamp=none`) to produce `Flow.ipa` and publish to GitHub Releases.
