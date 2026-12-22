# Flow (v0.2 Apple Native Ecosystem Edition)

**Flow** 是一款遵循 Apple Human Interface Guidelines 打造的纯原生 iOS / iPadOS 效率与心流管理应用（支持 iOS 17.0+），采用极简黑白深浅自适应设计语言，将 **待办清单、日历 24 小时时间轴、防休眠漂移番茄钟、专注热力图可视化与个人中心** 深度融入苹果原生系统生态。

仓库地址：https://github.com/Anymoice/Flow

## v0.2 全新苹果原生特性

- **黑白极简双模式图标与自适应主题**：内置浅色（Light）、深色（Dark）与系统染色（Tinted）三套 1024px 精密计时几何桌面图标，应用内支持跟随系统 / 浅色 / 深色一键切换。
- **SwiftData 原生数据库 + iCloud 云盘备份**：升级为苹果官方 `SwiftData`（`@Model`）持久化引擎（自动兼容迁移 v0.1 数据），并接入原生 `.fileExporter` / `.fileImporter` 直连系统“文件”App 与 iCloud Drive。
- **ActivityKit 灵动岛、锁屏实时活动与 WidgetKit 小组件**：内置 `FlowWidgets` 原生扩展，开启专注后自动在灵动岛与锁屏渲染系统级倒计时，并提供主屏幕与锁屏圆形目标进度小组件。
- **EventKit 系统日历与提醒事项双向联动**：24 小时实时红线时间轴直接叠加显示 iPhone 原生日历日程，支持将时间块一键写入系统日历，以及从系统“提醒事项”批量导入待办并回写完成状态。
- **AVAudioEngine 原生实时合成白噪音与锁屏媒体控制**：纯算法实时合成深沉褐噪音、细雨粉红噪与 400Hz 阿尔法波（零音频文件体积膨胀），支持后台播放与系统控制中心 / 锁屏媒体面板直接暂停或继续。
- **AppIntents 快捷指令、Siri、操作按钮与 CoreSpotlight**：自动注册“开始专注”、“新建待办”、“播报今日专注”系统快捷指令（可绑定 iPhone 侧边 Action Button），所有待办自动建立主屏下拉 Spotlight 搜索索引。
- **全新“我的”页面与 GitHub 在线更新检查**：集成个人专注通行证与未来云账号预绑定架构、基础节律与权限设置，以及直连 GitHub Releases API 的一键版本更新检查与 `.ipa` 直链下载。
- **原生分享与标准格式导出**：支持 `Swift Charts` 手指滑动十字准星检视、`ImageRenderer` 生成高清黑白专注海报，以及 `ShareLink` 原生导出 `.ics` 日历文件与 `.csv` 统计明细。

## 下载与安装 `.ipa`

每次向 `main` 分支推送代码时，GitHub Actions（`.github/workflows/build-ipa.yml`）都会自动编译主应用与 `FlowWidgets` 小组件扩展，并在仓库 **Releases** 页面发布最新 `Flow.ipa`（支持 Sideloadly、AltStore、SideStore 等个人免费 Apple ID 自签安装）。
