# Flow

**Flow** 是一款原生 iOS 效率与心流管理应用（SwiftUI + Swift Charts，支持 iOS 17.0+），通过统一的 **`Task`（待办）→ `TimeBlock`（日历时间块）→ `FocusSession`（专注会话流水）** 本地优先数据模型，将计划排期、番茄专注与数据复盘串联成完整闭环。

## 核心功能模块

1. **待办清单（To-Do）**
   - 快速创建待办、科目/分类标签、三档优先级、一级子任务拆解与预估番茄数
   - 左滑一键排入今日日历空闲时段，点击播放按钮直接带入任务上下文开启番茄钟
2. **日历时间块（Calendar & Timeblocking）**
   - 7 日横向周视图切换与从待办一键排入日程
   - **计划 vs 实际双栏对照视图**：左侧展示计划时间块，右侧实时对照当日实际完成的专注会话轨迹
3. **防漂移番茄钟（Pomodoro & Stopwatch）**
   - 支持**番茄倒计时**与**心流正计时**双模式，自动衔接短休息与长休息周期
   - 基于目标结束时间戳（Wall-Clock Timestamp Delta）与本地通知（`UNUserNotificationCenter`），彻底解决后台挂起或锁屏导致的计时漂移
   - 支持无绑定“即兴专注”，专注完成后自动弹窗一键归类到已有或新建任务
4. **专注可视化（Focus Analytics）**
   - **近 12 周（84 天）GitHub 风格专注热力图**（跨午夜会话自动按自然日边界精准切分）
   - **科目/分类投入环形占比图**与 **24 小时专注时段分布柱状图**（自动识别黄金专注窗口）
   - **预估 vs 实际耗时偏差校准表**，持续辅助优化任务拆解能力

## 下载与安装 `.ipa`

仓库地址：https://github.com/Anymoice/Flow

每次向 `main` 分支推送代码或打 `v*` 标签时，GitHub Actions（`.github/workflows/build-ipa.yml`）都会在云端 macOS 构建环境中自动打包生成 `Flow.ipa`：

1. 前往本仓库主页右侧的 **Releases** 栏（或顶部 **Actions → Build iOS IPA** 构建产物）下载最新的 `Flow.ipa`。
2. 使用以下任意工具将 `Flow.ipa` 签名安装到你的 iPhone 或 iPad：
   - **Sideloadly** / **AltStore** / **SideStore**（使用个人免费 Apple ID 即可自签安装）
   - **TrollStore** / 企业或开发者证书签名工具

## 本地开发构建（需 macOS + Xcode 16+）

```bash
brew install xcodegen
xcodegen generate
open Flow.xcodeproj
```
