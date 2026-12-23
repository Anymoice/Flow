# GEMINI.md — Project Context & Autonomous Workflow Rules for Flow

You are developing **Flow** (`Anymoice/Flow`, `com.anymoice.flow`), a high-contrast monochrome native SwiftUI productivity app exclusively for **iOS and iPadOS**.

## Core Mandates

1. **Platform**: Strictly **iOS & iPadOS only** (`TARGETED_DEVICE_FAMILY: "1,2"`, `platform: iOS`). Never add a macOS or Mac Catalyst target.
2. **UI Visual Hierarchy (Strict Rule)**:
   - **Native Apple Liquid Glass**: ONLY on the bottom `TabView` (`.tabBarMinimizeBehavior(.onScrollDown)` + `.tabViewBottomAccessory`) and top `NavigationStack` `.toolbar` action buttons (`ToolbarItem` + `ToolbarSpacer`).
   - **Pure Monochrome Flat Content Everywhere Else**: All interior page views, cards, calendar cells, almanac cards, 24h `TimeBlock` cards, focus buttons, analytics charts, achievement medals, sheets, and lock overlays MUST use pure flat surfaces matching `待办` and `我的` (`.insetGrouped` lists + `.flowFlatCard()`, `.flowFlatCapsule()`, `.flowFlatPrimaryButton()`, `.flowFlatSecondaryButton()`, and `FlowSettingsRowIcon` on 100% of settings rows).
   - **Zero Content Glass**: Never use `.glassEffect`, `GlassEffectContainer`, `.buttonStyle(.glass)`, or `.buttonStyle(.glassProminent)` inside page content views.
3. **120fps Performance**:
   - Preserve `@MainActor @Observable FlowStore` with zero 1Hz global timer, leaf-only `TimelineView` for active countdown text/rings, O(1) lookup caches, and 350ms debounced persistence.
4. **Target Isolation (`Flow` vs. `FlowWidgets`)**:
   - `Shared/` and `FlowWidgets/` must never reference types defined only under `Flow/`.
5. **Backward-Compatible User Data**:
   - Every new property on `Codable` models must use `decodeIfPresent` with sensible defaults so existing users upgrading via `Flow.ipa` never lose data.

## Required Verification Before Commit

Always run and pass:

```bash
plutil -lint Flow/Info.plist FlowWidgets/Info.plist
find Flow Shared FlowWidgets -name "*.swift" -print0 | xargs -0 swiftc -parse
swiftc \
  Flow/Core/Models.swift \
  Flow/Core/AnalyticsEngine.swift \
  Flow/Services/CalendarAlmanacService.swift \
  Flow/Services/AchievementBadgeService.swift \
  Flow/Services/NaturalLanguageService.swift \
  Flow/Services/UpdateCheckerService.swift \
  scripts/verify_core.swift \
  -o /tmp/verify_core && /tmp/verify_core
```

## Local Auto-Push Daemon & Cloud IPA Build

- On this Mac, `com.anymoice.flow.autopush` (`launchd`) watches `.git/refs/heads/main` and automatically pushes new `main` commits to GitHub within seconds (check `/tmp/flow-autopush.log`).
- GitHub Actions (`macos-26-intel`, `Xcode 26.6+`, `-jobs 2 SWIFT_COMPILATION_MODE=singlefile SWIFT_OPTIMIZATION_LEVEL=-Osize`) automatically builds and publishes `Flow.ipa` to GitHub Releases.
