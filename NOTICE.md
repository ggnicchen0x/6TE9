# 版权与第三方声明

本文件用于满足 GPL-3.0 的版权、来源与许可声明要求，不是推广或致谢内容。

本项目包含或参考了以下第三方代码与技术：

- **3105**，作者 YangJiii，GPL-3.0。3106 基于 3105 2.0 源码修改。
- **worse_query**，作者 Taj C（forcequitOS），GPL-3.0-or-later。iOS 26.7+/27.x 的沙箱逃逸实现。
- **GestaltX**，作者 huamidev，GPL-3.0。MobileGestalt 预设键名与机型映射交叉核对来源。
- **WCMigrate (XChatTransfer)**，作者 yangokok886，GPL-3.0。双应用文件夹迁移（替换/合并/转换）、持久化检查点续传、配置备份包与重命名审计的**设计参考**——本仓库为独立实现，未复制任何代码；迁移引擎见 `MigrationEngine.swift` 等文件。
- **YumEdit**，作者 H4CNPE，GPL-3.0。Siri AI 机型映射与区域修改护栏参考。
- **Erosion-CN**，作者 Kianuni，GPL-3.0。Erosion 简中加固版：防重启反弹规则、类型保真方法与出厂基线发现（Audio Intelligence 真机验证）。v1.0.5 的 Wi-Fi HTTP 互传与 chmod 权限编辑为功能参考；v1.0.6 的 MobileGestalt `CacheData` 布局解析与运行中 `libMobileGestalt.dylib` 段扫描（`MGCacheLayout.swift` / `MGImageReader.m`）为移植实现。
- **Regitela**，作者贡献者列表见上游仓库。A10 + iOS 17 内核链挂死判定、从已加载镜像判断越狱环境的方法、`regionInfo` 双键兼容与 15 项区域表为参考来源；本仓库为独立实现，见 `SupportPolicy.swift` / `JailbreakDetector.swift` / `RegionKeyPolicy.swift` / `RegionTargets.swift`。
- **WQManager**，作者 hseons，GPL-3.0。清理器安全策略与测量预算制设计参考。
- **WQ Files**，作者 kolbicz，GPL-3.0-or-later。LaunchServices 数据库直读、CSStore2 记录布局（含 iOS 26.5）与扫描诊断日志的参考实现。
- **AltGallery**，作者 bebound。软件源默认清单（AltStore 格式，61 个应用的聚合目录）。
- **WQ Files**，作者 Christoph Kolbicz，GPL-3.0-or-later。Caches 交换安全、授权缓存、容器标识回退等产品化实现参考；`ThreeOneOSSix/helpers/LaunchServicesStore.swift` 是 `WQLaunchServices.m` 中 LaunchServices `bdsl` CSStore 解析器的 Swift 移植（容器路径 ↔ bundle id、显示名、布局选择与边界检查）。
- **FilzaSlop**，作者 0xjohnnydev 及贡献者。MHA-C2 应用发现与沙盒逃逸基础。
- **Pocket Poster / Nugget / GoldenNugget**，作者 LeminLimez、GoldensHQ 及贡献者，GPL-3.0。`.tendies` 壁纸格式与相关实现基础；状态栏覆盖结构（经典 struct 布局）与偏好键参考（经 Facet 项目交叉核对）。
- **Dopamine**，作者 opa334 及贡献者。iOS 17/18 内核利用基础。
- **CrazyMind90**。FilzaSlop 沙盒逃逸基础。
- **hotd0g**，作者 Simon Münch（lostfnm），GPL-3.0。iOS 15.0–27.3 RC 的沙箱逃逸实现。`ThreeOneOSSix/exploit/hotd0g/Hotd0gShim.h` 与 `Hotd0gShim.m` 以原版（commit `7419636`）为基底修改移植（保留原 GPL-3.0 文件头；本地修改包括真实扩展句柄释放与连接重置导出、XPC 连接状态机与超时唤醒修复、photos 路由 Library 支持及候选相对深度/多 carrier 重试、去除全量缓存 inode 遍历、非探针 bookmark 键裁剪、`hd_read` 上限与路径匹配校验）；`helpers/Hotd0gAccess.swift` 与 `SandboxAccess.swift` 的 `.hotd0g` 后端与多后端回退为封装与接入。
- **AirBeep**，作者 LinkPass888 及贡献者，GPL-3.0。hotd0g 连接启动探针去掉 `getVoiceShortcuts` 控制调用以避免按需拉起连接被提前杀死（`f0726fa`）及多源 photo carrier 回退（`b394d5d`）的实测经验参考；通话录音提示音路径、目标扩展名映射，以及随包静音音频资源 `AirBeepStartSilence.m4a` / `AirBeepStartSilence.caf` / `AirBeepStopSilence.caf`（经 Facet 项目转引至本仓库 `ThreeOneOSSix/Features/CardFX/Resources/SilentTones/`）。
- **Facet**，作者 huamidev（huami1314）及贡献者，GPL-3.0（<https://github.com/huami1314/Facet>）。本轮将其系统定制功能合并移植到 3106（全部改接到 3106 自有 `SandboxAccess` 授权与 `VerifiedFileWriter` 安全写管线，未并入 Facet 的独立 hotd0g 连接/shim，未使用其 ZIPFoundation 依赖，也未建立其 WidgetKit 扩展 target）：钱包卡面文件尺寸映射、53 款配色参数与裁剪叠加逻辑、`1536×969` 规格；隔空投送永久所有人键值（`OverrideTimeLimitEveryoneMode`/`DiscoverableMode`）与 `com.apple.Sharing.prefsChanged` 通知；手表跨版本 `NanoRegistry` 配对键值；液态玻璃键表与伴生键规则（含 companion keys）及预览模型；CarPlay `.cpbitmap` 末尾 trailer/元数据格式解析；锁屏密码键位缓存目录与目标 PNG 命名正则/导入映射规则；自定义 WebClip 图标字段结构及 `IconLayout` 插槽编辑语义（`FXLayoutCore`）；应用角标 `applicationState.db` SQL 键名与行值备份策略及 AppIntents 结构；状态栏经典 struct 字段偏移、`.archive` 结构与 `BinaryPlist` 编码格式参考（Swift 重写）；原生相机 `com.apple.camera.plist` 键名与 `.GlobalPreferences` 系统键；主屏幕本地布局整理规则（先解散含目标成员的旧文件夹再分组、应用 multiset 守恒、最大文件夹层数与单屏容量限制）；`cfprefsd` `_CFPreferencesFlushCachesForIdentifier` 前后刷盘与只恢复 owned 键快照机制。
- **Erosion**，作者 jailbreakdotparty 及贡献者，GPL-3.0。Erosion 上游原版（Erosion-CN 的上游），部分原始功能结构由此衍生而来。

本项目的原始部分按 GPL-3.0 发布。上述第三方代码仍受其各自版权与许可证约束；本项目不重新许可这些代码。

二次修改或再分发时，必须保留本文件与 `LICENSE`，并注明修改内容。
