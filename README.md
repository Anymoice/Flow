# Flow — Apple Liquid Glass Native Focus & Timeblocking (iOS / iPadOS)

**Flow (`v0.3.0`)** 是一款专为 **iPhone 与 iPad** 打造的极简黑白高质感待办、24h 日历时间块与抗漂移番茄心流工具。全系基于苹果最新 **iOS 26 / iOS 27 SDK (Liquid Glass)** 原生控件构建，并采用 **Swift `@Observable` 零轮询架构** 实现 120fps ProMotion 丝滑响应。

## v0.3.0 核心升级

1. **苹果最新 iOS 26 / iOS 27 原生 Liquid Glass 控件**
   - 编译链路全面切换至 `macos-26-intel` 最新 Xcode 26.6 / 27 SDK（显式关闭 `UIDesignRequiresCompatibility` 旧版兼容层）。
   - 采用原生 `Tab(...)`、向下滚动自动收缩标签栏 `.tabBarMinimizeBehavior(.onScrollDown)`、原生底部悬浮计时舱 `.tabViewBottomAccessory`、`GlassEffectContainer`、`.glassEffect()`、`.buttonStyle(.glassProminent)` 与 `ToolbarSpacer`。
2. **120fps 极致流畅度重构**
   - **零 1Hz 全局重绘**：彻底移除旧版 `ObservableObject` 每秒广播的 `store.now` 定时器，改为精准异步截止唤醒 + 叶节点局部 `TimelineView`，静态表盘采用 `.drawingGroup()` Metal 硬件加速。
   - **零主线程 I/O 阻塞**：交互操作采用 O(1) 内存瞬时响应 + 350ms 异步防抖落盘，`EventKit` 日历查询移至后台线程，统计面板按 `dataRevision` 记忆化缓存，A4 PDF 与 3x 海报改为按需渲染。
3. **自然语言智能捕获与手势时间轴**
   - 支持一句话速记（如 `明天下午3点半 方案推敲 #方案设计 !紧急 3番茄 @每周`）实时解析时间、分类、优先级、番茄数与重复周期，并自动排入 24h 时间轴。
   - 24h 时间轴支持手指直接上下拖拽改期（15 分钟磁吸触感反馈）、底部手柄拉伸时长、双指捏合缩放密度，以及避开系统日程的一键 **智能排期**。
4. **艾森豪威尔四象限、重复任务与目标倒数日**
   - 待办页支持一键切换清单列表与 2×2 四象限矩阵；支持每天/工作日/每周自动滚动生成下一周期任务；顶部置顶重要目标倒数日（同步至桌面与锁屏小组件）。
5. **横屏常亮桌面时钟、闪念速记与心流星级复盘**
   - 手机横放或一键进入全屏纯黑常亮桌面时钟（StandBy 风格）；专注途中支持免打断闪念速记并一键转待办；专注完成后支持 1–5 星心流评分与一句话复盘。
6. **主屏交互式小组件、A4 矢量 PDF 周报与面容 ID 隐私锁**
   - 桌面小组件支持免打开 App 直接勾选完成首要待办与启动专注；统计页支持周环比双线趋势图与原生 `UIGraphicsPDFRenderer` A4 复盘报告导出；“我的”页新增 Face ID / 密码隐私锁与本地自动快照时光机。
