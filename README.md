# みゃー姉 — 本地电子书阅读器

> **真机验证状态（2026-12-26）：** 已在 HarmonyOS 手机上验证，当前已实现功能未发现明显 bug。GitHub 仓库：https://github.com/satsuki-nozomu/ebookreader · Release：https://github.com/satsuki-nozomu/ebookreader/releases/tag/v1.4.0

> 当前版本：**v1.4.0（versionCode 1000400）**，已于 2026-12-26 根据用户反馈修复后完成 clean build（`BUILD SUCCESSFUL in 34 s 123 ms`，0 ArkTS error）并通过 HAP verify **32/32**。第 1 节为 1.4.0 最终数据；v1.3.0 及更早段落为历史归档。详见 [BUILD_REPORT.md](<docs/BUILD_REPORT.md>)、[VERIFICATION.md](<docs/VERIFICATION.md>)、[RELEASE_NOTES.md](<RELEASE_NOTES.md>)。

基于 **HarmonyOS NEXT / Stage 模型 / ArkTS / ArkUI** 的本地电子书阅读器。工程名 `ebookreader`，模块名 `entry`，包名保持 `com.example.ebookreader`，应用显示名（桌面、应用内标题、`app_name`、`app.json5` 与 `module.json5` 的 label 引用）为 **みゃー姉**。

应用默认**不联网**：`module.json5` 未申请网络等任何权限，不加载远程图片，无广告、无统计上报；全部数据保存在应用沙箱和 preferences 中。

## 1. 交付速览

| 项目 | 结果 |
|---|---|
| 工程/模块 | `ebookreader` / `entry` |
| 包名 | `com.example.ebookreader` |
| 最低兼容 API | 12（`compatibleSdkVersion: "5.0.0(12)"`，HAP 内 `minAPIVersion=50000012`） |
| 实际编译 SDK | HarmonyOS 6.0.1 Release，API 21（`compileSdkVersion: "6.0.1(21)"` 由本机 SDK 解析，目标 API 21） |
| 原始构建产物 | [entry-default-unsigned.hap](<entry/build/default/outputs/default/entry-default-unsigned.hap>)，2,855,736 字节 |
| 最终交付 HAP | [ebookreader-entry-default-unsigned.hap](<dist/ebookreader-entry-default-unsigned.hap>)，与原始产物**字节一致** |
| 最终 HAP SHA-256 | `b9605353264e8469c3fc43d2a331ed8b0f0b5fef5609eed6b6356524628c2659` |
| 签名状态 | **未签名（unsigned）**。工作区没有本地提供的签名材料，`signingConfigs` 为空，未伪造签名 |
| 最终 HAP 内容 | `ets/modules.abc`、`module.json`、`resources.index`、`resources/base/media/app_icon.png`、`startIcon.png`、5 个编码 rawfile、内置手册 `manual_shizhi_zhibei.epub`、`pack.info` 等（共 14 个条目） |
| 源码归档（可选） | [ebookreader-project-source-and-hap.zip](<dist/ebookreader-project-source-and-hap.zip>)，含源码/文档/测试/工具与最终 HAP；校验见 [SHA256SUMS.txt](<dist/SHA256SUMS.txt>) |
| 构建日志 | [docs/final-build.log](<docs/final-build.log>)，最终全量清理后构建退出码 0 |

> **侧载提示：未签名 HAP 不能直接安装。** 需在 DevEco Studio 自动/手动签名（或使用小白调试助手自动签名）生成已签名 HAP 后再安装。详见第 10 节。

### v1.4.0 阅读进度、有效计时、统计图表、BGM 与手册版本同步（当前版本）

版本升至 **1.4.0（versionCode 1000400）**，已 clean build 并通过 HAP verify **32/32**，产物为**未签名** HAP。

1. **阅读进度与分页**：新增 `ReadingPosition` / `ReadingCharIndex` 与 `ReaderPagination` 的 `ReadingPage`/`PageFragment` 模型。Reader 按全书可读字数记录 `lastCharOffset`、`lastBlockCharOffset`、`totalCharCount`；翻页、跳转、旋转/分屏/排版变化后按同一逻辑字符锚点恢复；650ms 防抖保存，离开页面、切后台和退出时强制 `flushReadingProgress()`。分页按字符片段填充，长段落可跨页续排，首行缩进/列表符号只在首个片段显示；批注/选区偏移换算回原字段落。
2. **有效阅读时间与速度**：新增 `ReadingActivityTracker`，只在应用前台、阅读页可见且未超过空闲阈值时累计，跨午夜按本地日期切段。Reader 每秒 tick，前后台/onPageShow/onPageHide/aboutToDisappear 生命周期结算；AppService 将有效秒数按天、按书写入 `dailyStats`/`dailyBookStats`，BookStat 维护 `lastSession*`，`StatsService` 提供平均/最近速度（0 分母显示 —）。
3. **滑动、点击与工具栏**：启用 `swipePageEnabled` 后左右滑翻页，灵敏度低/中/高阈值 96/64/36vp；单击阅读区中央切换上下工具栏显隐，交互后 450ms 与面板/选区/图片/链接点击不误触，重进默认显示。触摸、滑动、翻页刷新空闲计时。
4. **图片尺寸与布局**：`ImageDimensions.ets` 解析 PNG/JPEG/GIF/BMP/WebP/SVG；`ResourceHelper` 对 data URI/本地图读取头部，Reader 加载后 `hydrateImageDimensions()` 补齐。分页传入真实图片高度；`ImageLayoutRule.chooseImageLayout` 决定小图尺寸/大图等比适配。**限制：小图当前是缩小后块内显示，不是文字流内联；`trimImageBorders` 只有设置，像素裁剪尚未接通。**
5. **统计与导出**：新增 `pages/ReadingStats`（已在 main_pages 注册）——Canvas ArkTS 绘制日字数/日秒数，支持堆叠柱状/折线、直线/平滑、按书稳定配色、图例开关、7/30/全部/自定义日期、空/单日。`ReadingHistoryExportService` 提供当前范围 CSV（UTF-8 BOM+CRLF）和 JSON。Settings“阅读统计”新增“打开统计图表 · 导出记录”入口。
6. **BGM**：新增 `BgmService`（MediaKit AVPlayer）与 `BgmPanel`；系统文件选择器导音频、多首/删除确认/试听/播放控制/列表-单曲-顺序循环/音量/淡入淡出；离开页面、后台、TTS 原因分别登记暂停；未申请后台音频权限，`pauseInBackground=false` 不保证系统继续播放。Reader 底部新增 BGM 入口并接入生命周期；TTS 仍未实现。
7. **空行清理**：`TextCleanup` 支持 keep/all/limit(0–50)，TxtConverter 与 SplitExecutor 在排版输出后应用；转换中心/拆分页提供保留/删除所有/限制连续行数按钮。**尚未做预览确认；Reader 不应用空行清理；Markdown 围栏信息在渲染时已丢失，清理会作用于围栏内空行。**
8. **书架文件夹视图**：`bookshelfView` 新默认值为 `folder`，Index 增加文件夹图标网格：封面缩略、书本数量、最近书名；点击进入文件夹后以网格展示书籍，可用原过滤器返回/重命名/删除（确认）/移动/新建。视图按钮按文件夹→网格→列表循环；原有 grid/list 用户选择保留，旧 `book.group` 仍迁移到文件夹。
9. **《食用指北》v1.4.0**：rawfile 309,413 字节，SHA-256 `5bfa98e96a9d31e8a0d65595c6e25e905442a1882a219e3672febf574219b1ea`；实际解析 10 章、187 块、3 弹注、3 ruby、2 图片、9 TOC。手册封面/正文当前版本/生成报告 manual_version 全部 1.4.0；新 `MANUAL_SEED_KEY='manual_book_seed_v140'`，legacy 键 v110/v120/v130，旧安装原地刷新；测试仍 31/31。
10. **构建/校验**：首次 clean build 因 `ReadingHistoryExportService` 未显式声明 JSON 包装接口失败；补 `ReadingHistoryDateRange`/`ReadingHistoryJsonExport` 后，clean build exit 0、`BUILD SUCCESSFUL in 34 s 123 ms`、0 ArkTS error、254 条 ArkTS warning；HAP 2,855,736 字节，SHA-256 `b9605353264e8469c3fc43d2a331ed8b0f0b5fef5609eed6b6356524628c2659`，verify 32/32。现有 Node 测试均 exit 0（232 项计数断言 + EPUB 图片 PASS）。
11. **未完成/真机待测**：新纯函数没有全部新增独立单测；无真机安装，滑动/点击/Canvas/AVPlayer/系统选择器均未设备验证；图片裁剪、空行预览、Reader 空行清理仍未完成。完整说明见 [RELEASE_NOTES.md](<RELEASE_NOTES.md>)。
12. **2026-12-26 用户反馈修订**：阅读进度保存稳定字符锚点与精确块内原始偏移；旋转/分屏多次尺寸回调使用同一 `layoutAnchor`，不再逐次回漂；分页首行扣除缩进/列表前缀的 2 字符宽度；滑动仅左 1/3 向右（上一页）/右 1/3 向左（下一页），中间 1/3 单击仅切换全屏；设置页新增 BGM 导入卡片。定向回归与全部 Node 测试通过后重新 clean build，交付哈希更新为 `b9605353...2659`。
13. **2026-12-26 第二次修订**：修复书架进度只有在完全退出重启后才刷新——Grid/List ForEach 的 key 从 `book.id` 改为包含 progress/最近打开时间/更新时间/书名/作者/文件夹的 `bookRenderKey(book)`；同一 Book 对象原地更新后返回书架即重建卡片。修复中间单击全屏：Scroll 上增加并行 TapGesture（与 onClick 共用 220ms 防抖），中间 1/3 可单击切换工具栏，并增加中心下滑隐藏/上滑显示；左右 1/3 边缘滑动翻页保留。另修复翻页/重排后文本选区状态残留导致全屏手势一直被拦截，统一清空选区。
14. **2026-12-26 第三次修订**：翻页与工具栏显隐互斥（350ms 交叉时间戳，防同一次滑动同时触发两者）；通过 window system bar API 将上下状态栏/导航栏背景同步为阅读底色、离开恢复书架底色，消除深色阅读界面的上下白边；上下工具栏隐藏时在页面最下方叠加全屏阅读进度条（不占正文高度、不拦手势）；分页移除 keep-with-next / 页底单行整段下移 / 孤行减行三处提前换页规则，始终填满当前栏可显示的所有行，页末停于最后一行最后一个字符。最终 HAP `b9605353...2659`。
15. **2026-12-26 第四次修订（手势规则）**：下一页 = 起始位置在右 3/8 内向左滑，上一页 = 起始位置在左 3/8 内向右滑；只看起始位置，不限制终点。横竖合并为一个 PanGesture，横向位移占优时优先翻页；其余仅中间 1/3 点击/下滑/上滑切换工具栏。灵敏度阈值改为高 24vp / 中 48vp / 低 80vp，默认 `high`；设置切换顺序 高→中→低。最终 HAP `b9605353...2659`。

### v1.3.0 图片保存到相册、系统分享与手册版本同步（上一版归档）

版本升至 **1.3.0（versionCode 1000300）**，内置《食用指北》**同步为手册 1.3.0**。应用版本、手册版本、手册正文/更新日志版本、手册生成报告和设置页关于文字都由测试强制对齐。

1. **保存到相册（可行并已实现）**：新增 [common/ImageOutputUtil.ets](<entry/src/main/ets/common/ImageOutputUtil.ets>)（纯函数：扩展名识别、相册白名单、按扩展名选 UTD）与 [services/ImageOutputService.ets](<entry/src/main/ets/services/ImageOutputService.ets>)。`saveImageToAlbum(context, sourcePath, fileName)` 校验源文件/扩展名后，调用 `photoAccessHelper.getPhotoAccessHelper(context).showAssetsCreationDialog([uriForPath(sourcePath)], [config])`（本机 SDK API 12+，无 `@permission`）。确认后把返回的目标 URI 以 `WRITE_ONLY` 打开，按 1MB 分块复制原图字节、`await sleep(0)` 让出 UI；成功返回 true，用户取消（空列表）返回 false，不写任何字节。相册白名单：jpg/jpeg/png/gif/webp/bmp/heic/heif；未知/不支持格式给出“当前图片格式不支持保存到相册，请使用‘保存图片到文件’”。不使用需要 `WRITE_IMAGEVIDEO` / `SHORT_TERM_WRITE_IMAGEVIDEO` 的 createAsset 路径，**module.json5 仍无任何 requestPermissions/权限声明**。
2. **系统分享图片（可行并已实现）**：`shareImageWithSystem(context, sourcePath, fileName, description)` 用 `@kit.ShareKit` 的 `systemShare.SharedData` + `ShareController`，记录为沙箱 `file://` URI（由现有 `uriForPath` 生成）、`title` 为安全文件名、`description` 为图片 alt（截断 180 字）；UTD 映射 jpg/jpeg→general.jpeg、png→general.png、gif→general.gif、bmp→com.microsoft.bmp、tif/tiff→general.tiff、ico→com.microsoft.ico，其他→general.image；以 `SelectionMode.SINGLE`、`SharePreviewMode.DETAIL` 调起 `show(context, options)`。无额外声明权限。`show()` 成功仅代表系统分享面板已打开，实际接收应用/发送结果由系统面板决定，不虚构成功提示。
3. **图片菜单接入**：[ImageActionSheet.ets](<entry/src/main/ets/components/ImageActionSheet.ets>) 新增 `onSaveToAlbum`、`onShare` 回调，动作 4/5 改调真实回调，菜单项由“保存到相册（不可用）/分享图片（不可用）”改为“保存到相册 / 分享图片”；OCR 仍为不可用并保留明确提示。[Reader.ets](<entry/src/main/ets/pages/Reader.ets>) 新增 `saveSelectedImageToAlbum()`、`shareSelectedImage()`，点击后先关图片菜单、用 `imageActionBusy` 防重入、finally 复位；相册结果 Toast“已保存到相册”/“已取消保存到相册”，失败分别以“无法打开相册保存确认：… / 写入相册失败：…”提示；分享失败提示“无法打开系统分享：…”。原有“保存图片到文件”、查看大图、复制路径等保持。Settings“未接入能力”文案移除“系统分享与直接保存相册”，改为说明图片可保存到相册/系统分享。
4. **《食用指北》v1.3.0**：rawfile 307,659 字节，SHA-256 `8eb5e5f78cb7a4c2e070faa551889dc9a234003cd26a3cb869c26bb2b4d429aa`；实际解析 **10 章（封面 + 9 章）、174 个内容块、9 个顶层 TOC 项**，3 弹注、3 ruby、2 图、3 条预置批注、2 书签保持。手册头部/封面/元数据/描述/报告全部写 1.3.0；第 4 章改写为相册确认保存、ShareKit 分享（含效果、取消、格式白名单、不能指定相册、每次需系统确认、分享 UTD 与一般回退、OCR 仍不可用），第 7 章同步限制说明；更新日志新增当前 `v1.3.0` 条目（v1.2.0 及更早保留）。项目版本与手册版本一致：`AppScope/app.json5` versionName=1.3.0、[ManualBook.ets](<entry/src/main/ets/manual/ManualBook.ets>) 的 `MANUAL_BOOK_VERSION='1.3.0'`、`docs/MANUAL_EPUB_REPORT.json` manual_version=1.3.0，并由测试强制校验。
5. **种子升级**：`MANUAL_SEED_KEY='manual_book_seed_v130'`，旧键改为数组 `LEGACY_MANUAL_SEED_KEYS=['manual_book_seed_v110','manual_book_seed_v120']`；AppService 只要发现任一旧键即视为老安装。若旧手册仍在，走到 v1.3.0 的原地刷新（保留 bookId/进度/文件夹/用户批注，重定位种子项）；若旧键存在但书已被用户删除，则只写新键不复原。全新安装走新哈希 bookId 创建。避免从 1.1.x/1.2.x 升级出现重复手册。
6. **测试**：新增 [tests/test-image-album-share.cjs](<tests/test-image-album-share.cjs>) **6/6 通过**——在 Node 中用 stub kit 运行真实 `ImageOutputService`：确认调用参数（context、沙箱 file URI、`{title:'封面', fileNameExtension:'jpg', photoType:IMAGE}`）、按分块复制全部字节到授权 URI、空列表取消不写、扩展名不支持/源缺失/弹窗失败/目标写入失败分别报错、分享 record 的 UTD/URI/title/description 与 SINGLE/DETAIL 选项、webp 回退 general.image、无 restricted permission 声明。`test-image-actions` 维持 **9/9**（改为断言相册/分享真实回调、OCR 仍不可用，Reader 传递全部回调）；`test-manual-book` 扩到 **31/31**，新增版本一致性断言：`MANUAL_BOOK_VERSION === AppScope.versionName`、`report.manual_version` 同版、正文含“当前手册版本：1.3.0。”与 `v1.3.0 — …（当前版本）`、Settings 版本文字一致、旧种子键包含 v110/v120。其余套件保持通过；HAP verify **32/32**；clean build 0 ArkTS error。
7. **真机待复测**：系统相册确认弹窗及实际落库、拒绝/取消/格式不支持反馈、写入授权 URI 的兼容性；ShareKit 分享面板、目标应用接收图片 URI、UTD 匹配与平台分享回退。无真机时此两项系统服务仅完成编译、调用协议/字节复制 stub 测试与权限/API 审查。

### v1.2.0 文件夹分组、导出书本与手册更新（上一版）

版本升至 **1.2.0（versionCode 1000200）**。新增书架文件夹分组和导出书本，内置《食用指北》同步更新到手册 v1.2.0。

1. **文件夹数据模型**：`AppData` 新增 `folders: string[]`（空文件夹也持久化）；原有 `Book.group` 继续表示所属文件夹；`settings.groupFilter` 新增未分类哨兵 `@__unfiled__`。`normalizeAppData` 会收集旧数据里的 `book.group` 并迁移为文件夹、统一空白/大小写、纠正失效的筛选。`common/FolderUtil.ets` 提供 `normalizeFolderName`（整理空白、最长 36 字）、`folderNameExists` 与 `canonicalFolderName`。
2. **AppService 文件夹 API**：`getFolders()`、`createFolder(name)`（空名称/同名拒绝）、`renameFolder(old,new)`（同步改所有成员书与当前筛选）、`deleteFolder(name)`（仅移回未分类，不删书/文件）、`moveBooksToFolder(ids,folder)`（批量，空名称=未分类，未知文件夹拒绝，空改动不写盘）、`updateBookMeta`（详情页手动输入新名自动建文件夹）；`setGroupFilter` 支持未分类哨兵。JSON 备份 `UserDataExport` 新增 `folders` 与 `BookRef.group`，导入时恢复文件夹和书本归属，旧备份无这些字段仍可导入。
3. **书架 UI（Index.ets）**：筛选行有 `全部 / 未分类 / 各文件夹 / ＋新建文件夹 / 管理`；新建与重命名用弹层输入，重命名/删除在“文件夹管理”中逐项操作（显示每夹书本数）；删除文件夹弹确认并说明书本归回未分类。多选底栏把原来的 Row 改为自动换行 Flex，新增 `移动到文件夹` 和 `导出`。移动弹层可选已有文件夹或 `移到未分类`，也可输入新名点 `新建文件夹并移动`。新建、重命名、删除、移动后都 `reload()` 并提示。
4. **单本加入文件夹**：`BookDetailSheet` 的“分组”改为“文件夹”，显示 `未分类 + 所有文件夹` 的 chip，选中后点“保存文件夹与标签”；保留文本框，可直接输入新文件夹名（保存时由 updateBookMeta 自动创建）。保存后同时刷新文件夹列表和 `Book.group`。`导出书本` 按钮位于详情页动作区。
5. **导出书本到设备**：`AppService.exportBookToDevice(bookId)` 校验书籍与原文件存在，用 `saveExistingFileWithPicker` 按字节把沙箱里的原书复制到用户通过系统选择器选定的 URI；建议文件名 `书名 + 原扩展名`（如 第一本.epub），取消返回空 URI、不报错，源文件缺失抛出明确错误。单本从详情页导出；多选底栏“导出”逐本打开保存选择器（显示“正在导出第 i/N 本”），中途取消即停止剩余书本，失败项在结束时汇总。导出不影响书籍记录、进度、批注和分类。CBZ 也可导出原文件；若需纯文本，请用转 TXT/拆分。
6. **内置《食用指北》v1.2.0**：rawfile 307,659 字节，SHA-256 `8eb5e5f78cb7a4c2e070faa551889dc9a234003cd26a3cb869c26bb2b4d429aa`；实际解析为 **10 章（封面 + 9 章）、169 块、9 个顶层 TOC 项**，仍含 3 条弹注、3 个 ruby、2 张图片、3 条预置批注与 2 个书签。新增第 8 章“文件夹分组与导出书本”（新建/浏览/重命名/删除、详情加入、多选移动、未分类、单本/批量导出、原始文件与 JSON 备份的区别）；第 9 章为更新日志，含 v1.2.0 当前版本及 v1.1.1/v1.1.0/…/v1.0.0。旧章节补入批注六色和弹注“上一条/下一条”刷新说明，封面/版本文字同步到 1.2.0。
7. **手册原地升级**：`MANUAL_SEED_KEY` 现为 `manual_book_seed_v120`，并保留 `LEGACY_MANUAL_SEED_KEY = manual_book_seed_v110`。若已存在旧内置手册：不改 bookId，覆盖沙箱 source.epub、清缓存重解析、更新 title/author/counts/cover/contentHash 等元数据，**保留进度、文件夹、用户自己的批注/书签**；3 条种子批注按 ID 重定位并补示例色（用户颜色保留），2 个种子书签重定位。若旧 seed 键为 1 但用户已删手册，本次直接标记新 seed 完成、不再补回；全新安装正常创建新 bookId。这样升级后不会出现两本《食用指北》。
8. **测试**：新增 [tests/test-folders-export.cjs](<tests/test-folders-export.cjs>) **10/10 通过**——直接加载转译后的 AppService（stub 文件选择器/文件服务）测试文件夹新建/规范化/重名、批量移动/未分类/未知文件夹、详情自动建夹、重命名联动成员书与筛选、删除不删书、未分类筛选哨兵；导出使用源路径和 `书名.ext`；UserData 导出含 folders/group 且旧备份结构仍通过校验；Index/详情页 UI 接线源码断言。`test-manual-book` 扩到 **27/27**（新章节/总数/新主题词/种子颜色/原地刷新源码）。其余套件保持通过，HAP **32/32**，clean build 0 ArkTS error。
9. **真机待复测**：新建/重命名弹层的键盘与输入、文件夹管理列表滚动、多选移动弹层、系统保存选择器逐本导出及取消/失败流程、升级安装后手册原地刷新与旧批注保留。

### v1.1.1 弹注下一条修复与批注颜色（上一版）

用户反馈点击弹注/批注的“下一条”时只有 1/3 序号变化、内容不换；同时希望批注可以选颜色和改色。版本升至 **1.1.1（versionCode 1000101）**。

1. **“下一条只变序号”的根因**：`NotePopup.panel(note)` 是带 `NoteItem` 参数的 @Builder；`NotePopup` 收到父组件更新的 `@Prop index` 后，`if (this.visible && notes.length > 0)` 分支编号不变，ArkUI 不重新执行分支生成函数，`panel(note)` 的 `note.title`/`note.body` 仍是第一张注释的快照。只有分支内直接读取 `this.index` 的 `1/3` 序号文字会刷新——与反馈完全一致。v1.1.1 将 `panel()` 改为无参，在 Text 组件自己的 observer 中调用 `currentNote()`（内部读 `this.index`、`this.notes`，并做上下界钳制）：上一条/下一条现在会同时刷新标题、来源、序号和正文。编译产物已确认 `Text.create(this.currentNote().title)` / `.body` 位于 `NotePopup` 的观察回调中。
2. **批注颜色**：`Annotation` 新增可选 `color?: string`（#RRGGBB），新模块 [AnnotationStyle.ets](<entry/src/main/ets/common/AnnotationStyle.ets>) 提供六种颜色：玫红 #A96068、杏橙 #E9A15C、明黄 #DDBD4A、草绿 #6DBB87、湖蓝 #6CAEDB、淡紫 #AD8BD8；`annotationColor()` 对没有颜色的旧批注返回默认玫红 #A96068，不破坏旧数据/旧备份。
3. **新建批注选色**：批注编辑层在“高亮/下划线/笔记”下方增加六色色点+名称，点击选中（粗描边），保存时写入 `color`。新批注的高亮背景由该颜色生成（`#44` alpha 的 ARGB，如 #446CAEDB），下划线直接用该颜色；同段多个批注的不同颜色在分段渲染中独立生效。为精确刷新，Span 的 ForEach key 已加入高亮/下划线颜色；旧数据颜色兜底已实现。
4. **随时改色**：批注面板每条卡片显示颜色圆点、带同色淡背景的摘录，以及“颜色”后的六色色点；点任意色点调用 `onRecolor` → `AppService.updateAnnotationColor`，更新并持久化当前批注的 `color`，随后重新读取批注列表。卡片 ForEach key 加入颜色确保色点描边/背景立即重绘。备份 JSON 仍原样包含批注对象，因此颜色会随导出/导入保留。
5. **预置批注示例色**：新安装/新种子时，`ManualBook.ets` 的高亮、下划线、笔记样例分别带明黄、湖蓝、淡紫；老安装已经存在的预置批注保持无 color 字段并按默认玫红显示（可在批注卡片色点中改色）。
6. **手册版本说明**：v1.1.1 当时未重新生成手册；v1.2.0 已把随包《食用指北》更新到 1.2.0，并补记 v1.1.1 的弹注修复与批注颜色。
7. **测试**：新增 [tests/test-annotation-colors.cjs](<tests/test-annotation-colors.cjs>) **7/7 通过**：NotePopup 不得按值传 note、必须由 `currentNote()` 读 live title/body；`Annotation.color` 字段、颜色 helper 纯函数断言（6 色合法唯一、旧数据 fallback、ARGB 背景生成）；Reader 编辑选色与保存、渲染 background/decoration 颜色、key 含颜色；AnnotationPanel 色点/改色回调和 key 含颜色；AppService 持久化；预置批注示例色。其余 9 套测试均保持通过。清理后全量构建 exit 0、0 ArkTS error。

### v1.1.0 内置《食用指北》使用手册（上一版）

应用初始书架现在默认带一本 **《食用指北》** EPUB。它不是外链或在线内容，而是随 HAP 打包、首次启动自动导入的本地书。版本号升至 **1.1.0（versionCode 1000100）**。

1. **内置文件**：[manual_shizhi_zhibei.epub](<entry/src/main/resources/rawfile/manual_shizhi_zhibei.epub>)，307,659 字节，SHA-256 `8eb5e5f78cb7a4c2e070faa551889dc9a234003cd26a3cb869c26bb2b4d429aa`。由 [tools/make_manual_epub.py](<tools/make_manual_epub.py>) 可重复生成（含 Pillow 生成的 900×1280 封面与 512×512 图标演示图），报告见 [docs/MANUAL_EPUB_REPORT.json](<docs/MANUAL_EPUB_REPORT.json>)。
2. **首次自动入架**：`AppService.init` 在设置/preferences 初始化并创建沙箱目录后调用 `seedManualBook()`。它用一次性偏好键 `manual_book_seed_v110` 防重复：读取 rawfile → 写临时文件 → SHA-256 → `bookId = b + 前20位哈希` → 复制到 `filesDir/books/<bookId>/source.epub` → 用真实 `EpubParser` 解析 → 保存封面 → 写入 `Book`（标题、作者、language、chapterCount、wordCount、imageCount、coverPath 等来自解析结果）并持久化 → 标记种子完成。升级自旧版本的安装也会补入一次；删除手册后不会再次自动添加；若书架已有相同内容哈希（相同 bookId），不会重复。失败只在初始化警告中记录，不阻塞应用启动。内置书带标签“内置”“使用指南”，不设置分组。
3. **实际可玩的阅读器展示**：全书 9 章（封面 + 8 章，146 个内容块）：
   - 第 1 章“开始之前”：命名、离线说明、书架/导入/多选、阅读页顶部/底部全部按钮含义、阅读设置（字号/行距/边距/字体/对齐/翻页动画/主题/双栏/首行缩进）。
   - 第 2 章“阅读与导航”：目录树/列表、书签、搜索（500 条上限）、异步取消；翻页与章节切换；统计、导出/导入 JSON 备份。
   - 第 3 章“注音、弹注与批注”：三个真实 ruby（幻想杀手=Imagine Breaker、妹妹=Soror、読書=どくしょ，实际显示为上方小字）；三个可点击注号 `<sup><a epub:type="noteref" href="#fn1">[1]</a></sup>`（fn1–fn3）各对应同一 XHTML 的 `<aside epub:type="footnote">`，点击会弹出真实弹注弹层，可切换上一条/下一条；三段文字分别预置高亮、下划线与笔记批注，并说明如何长按选字新建批注、批注面板和导出导入。
   - 第 4 章“图片、长按与查看”：内嵌 512×512 图标演示图（img），解释保存到文件、查看大图、复制信息/地址，以及相册/分享/OCR 不可用提示；说明支持图片格式与限制。
   - 第 5 章“转 TXT 与选项说明”：真实选项解释——输出编码六种、源编码覆盖、输出 BOM 的生效范围、LF/CRLF、不可编码三策略、元数据/目录/注释/图片占位开关、注释括号三种预设与自定义、章节分隔符、ruby 全角括号输出、批量队列、取消/重试、输出样例、PDF/漫画限制。
   - 第 6 章“按节点拆分与选项说明”：所有节点生成方式（阅读位置、关键词、正则、页码约600字符、字符偏移、段落序号、书签、批注、手动选择、每N段/每N块）、节点编辑/合并/启用即时保存、拆分模式、命名模板、冲突策略、预览与执行报告。
   - 第 7 章“格式支持、数据管理与限制”：格式等级、缓存/删除边界、备份、SVG/长段/ruby 限制；第 8 章“更新日志”为最后一章，含 v1.1.0 当前更新与 v1.0.0–v1.0.7 历史。
4. **预置批注与书签**：解析后由 [ManualBook.ets](<entry/src/main/ets/manual/ManualBook.ets>) 的纯函数按原文锚点生成：3 条 `Annotation`（HIGHLIGHT：`高亮由《食用指北》预置`；UNDERLINE：`下划线由《食用指北》预置`；NOTE：`笔记由《食用指北》预置` 并附备注），偏移由真实 `plainBlockText` 搜索得出并验证 `slice(start,end) === selectedText`；2 个书签指向“转 TXT 与选项说明”和“更新日志”章节标题。只在对应 ID 不存在时补入，不覆盖用户自己的批注/书签。
5. **验证**：新增 [tests/test-manual-book.cjs](<tests/test-manual-book.cjs>) **25/25 通过**，用实际 ArkTS `EpubParser`（Node 预解压 rawfile）验证：书名《食用指北》、作者“みゃー姉电子书阅读器项目”、中文语言、9 章标题、最后章节为更新日志且含 v1.1.0/全部历史版本、3 条弹注链接均 resolve 到 3 个 note、3 个 ruby span 的读音与基础文字分离、2 张图片（cover.jpg JPEG 与 icon-demo.png PNG）真实存在且有 2 个图片块、metadata.coverPath 存在、TOC 至少 8 项、36 个要求提及的功能/选项主题全部覆盖、预置 3 条批注范围精确、2 个书签定位正确、AppService 的 seed 调用/一次性键/持久化/标签源码断言。`tools/verify_hap.py` 新增 3 项 HAP 核验：内含 `manual_shizhi_zhibei.epub` rawfile、与源文件及报告哈希一致、manifest 版本=1.1.0/1000100，现 **32/32 通过**。
6. 真机首次启动的种子写入耗时、书架排序位置（默认按最近阅读，`lastOpenedAt=0` 时按 addedAt）、弹注/批注的真实视觉仍需安装 **1.1.0** 复测。

### v1.0.7 节点启用即时生效与主题行间距（上一版）

用户反馈拆分节点编辑区点击“启用节点”后无实际效果、节点列表没有变化；设置页“主题与背景”按钮换行后上下行间距过小。

1. **启用节点未生效的原因**：原 `Toggle.onChange` 只执行 `this.editEnabled = value`，它仅是编辑表单里的临时显示值；真正写入节点 `enabled` 字段只发生在点击“保存修改”时（`saveNodeEdits` 内调用 `SplitNodeManager.updateNode` 再 `commit`）。因此截图里出现“开关已变蓝，但上方节点仍显示 ○/已禁用、启用计数不变”，实际为**未提交**。
2. **修复**：新增 `toggleEditEnabled(value)`，用户切换开关时立即用当前 `editTitle/editNote/value` 调 `SplitNodeManager.updateNode`，再 `await commit(next)`：`applyConfig` 刷新 `this.nodes`（列表 ForEach 的 key 含 `node.enabled`，会重建对应节点行）、`enabledCount()` 头部计数和列表状态同时更新，并写入拆分节点配置由 AppService 持久保存；若保存失败则回退开关并 Toast 报错。切换后 Toast 明确“已启用/已禁用该节点，立即生效”；程序化同步 `isOn`（例如选择另一个节点）通过 `selected.enabled === value` 守卫不会误触发保存。标题与备注仍点击“保存修改”保存；编辑区新增说明“切换开关会立即保存并刷新上方节点列表；标题/备注修改请点击‘保存修改’”。
3. **主题与背景行间距**：上一版把按钮行改为 wrap Flex 后，预设主题按钮只保留 `margin({ right: 8 })`，换到第二行时上下紧贴。现为 Settings 与阅读设置面板的全部预设主题按钮增加 `bottom: 10` 外边距（`margin({ right: 8, bottom: 10 })`），阅读设置面板“自定义颜色”按钮也加 bottom 10，行间距恢复舒适；换行排版与选中态实时刷新均保留。
4. **测试**：`tests/test-ui-options.cjs` 增至 **11/11 通过**，新增检查：Toggle onChange 必须调用立即保存方法、`toggleEditEnabled` 必须调 `SplitNodeManager.updateNode` 并 `await this.commit(next)`、Toast 包含“立即生效”、编辑区说明存在、Settings 和 ReaderSettingsPanel 的主题按钮存在 bottom 10 间距。实际 clean build 0 ArkTS 错误。版本升至 **1.0.7（versionCode 1000007）**。
5. 本机仍无真机，节点开关点击后列表/计数/持久化行为与主题视觉间距需安装 **1.0.7** 后复测。

### v1.0.6 选项 UI 响应式/出界修复与 TXT 注音输出（上一版）

用户反馈转换/拆分页点击其他选项时“实际效果已变但选中态颜色没变”，编码/注释样式等处按钮和自定义括号按钮被截断，并要求 TXT 转换包含 ruby 注音。修复如下：

1. **选中态 UI 不变的根因**：与阅读器 `pageColumn(blocks)` 同样的 ArkUI 局部更新规则。`ConversionCenter.choiceButton(label, selected, action)`、`switchRow(label,isOn,onChange)` 把 **已求值的选中布尔值、状态标签字符串、回调闭包**按值传给 @Builder；SplitDocument 的 `smallChoice` / `switchRow` 也一样，Settings/ReaderSettingsPanel 的 `字体：…/对齐：…/翻页动画：…` 按钮标签由调用处算出后传入。ArkUI 不会因为只改变选中态而重新执行不变的 ForEach/If 生成函数，于是真实状态（输出编码、注释样式、策略、拆分模式等）已更新并用于转换，但旧按钮颜色/开关/标签仍留在屏幕。现在全部改为：Builder 只接收**稳定的 group/value/kind 标识**，在 Button/Toggle/Text 自己的 observer 回调内部读实时状态并计算标签（`this.choiceSelected(group,value)`、`this.switchValue(group)`、`this.switchHint(group)`、`this.splitChoiceSelected`、`this.readerCycleLabel`、`this.cycleLabel` 等）。
2. **排查并修复的页面/控件**：
   - `ConversionCenter`：输出编码、源编码、换行 LF/CRLF、不可编码策略、注释括号样式、拆分模式、文件名冲突策略的选中态；输出 BOM（`UTF-8 with BOM` 自动打开）、元数据/目录/注释/图片标记、拆分保留章节标题的 Toggle；注释括号提示与内联示例同步读取状态。
   - `SplitDocument`：同一组拆分输出选项（编码/换行/策略/注释括号/模式/冲突）与保留标题开关；章节生成层级（一级/二级/三级/全部层级）选中态改为 group 7 内部读 `this.chapterLevel`。节点编辑器与报告列表的状态原本已在 builder 内直接读，可随 @State 更新。
   - `Settings` 与 `ReaderSettingsPanel`：字体、对齐、翻页动画按钮文字改为在 Button observer 内读 `this.reader/this.settings`；主题预设原本直接在 Button 内读 theme，已验证编译产物确认依赖正确。
3. **横向出界/截断修复**：原来这些按钮行使用 `Row` 或横向 `Scroll`（还在 360vp 宽时把 `GB18030`、`自定义括号` 等截出屏幕）。现全部改为 `Flex({ wrap: FlexWrap.Wrap })`，按钮按可用宽度自动换行、全部可见。范围：ConversionCenter 所有编码/策略/注释样式/拆分模式/冲突策略行；SplitDocument 的拆分输出选项、章节层级、11 个自由节点创建方式与节点编辑操作按钮；Settings/ReaderSettingsPanel 的字号行距、边距字体、主题预设；Index 分组筛选 chips；BookDetailSheet 三个操作按钮。源码中已无 `ScrollDirection.Horizontal`。
4. **TXT 转换加入 ruby 注音（全角括号）**：`TextRenderer.renderBlockText` 对每个非 NOTE span 在输出 `span.text` 后追加 `（ruby）`（去首尾空白，空则不写）。例：`幻想杀手（Imagine Breaker）`、`妹妹（Soror）`。注音紧跟基础文字原位置，不另起行、不进入图标/注释标记；TXT 转换和按节点拆分输出共用 `renderUnits`，两种输出都会包含。目录仍用章节标题基础文字；注释内联替换规则不变。新增 TextRenderer 单元测试（`test-core.cjs`）：`这是幻想杀手（Imagine Breaker）的力量。世界（World）。` 且 `Imagine Breaker` 只出现一次，核心测试 **13/13 通过**。
5. **新测试**：[tests/test-ui-options.cjs](<tests/test-ui-options.cjs>) 做 UI 反应式/溢出源码守卫，**9/9 通过**：ConversionCenter/SplitDocument 的选中色与 Toggle 必须在 observer 内读 live state、不得把 `===`/闭包结果传给选择 Builder；Settings/ReaderSettingsPanel 动态标签必须通过 cycle builder 读取 state；5 个页面不得再使用横向 Scroll、必须使用 wrap Flex。结合实际编译产物检查：`Button.fontColor(this.choiceSelected(group, value) ? …)` 已在 `observeComponentCreation2` 回调内。真机最终 UI 效果仍需安装 **1.0.6（versionCode 1000006）** 复测。

### v1.0.5 图片长按与操作菜单修复（上一版）

用户反馈“图片长按后操作仍未实现”，并提供 [读前必看 EPUB](<D:/e-book/Wei Zhi/[(S0_00)] Du Qian Bi Kan (55)/[(S0_00)] Du Qian Bi Kan - Wei Zhi.epub>) 作为新测试书。核查后发现图片本身能解析，阻塞在**长按触发**和**菜单回调转发**两处：

1. **用新 EPUB 验证图片提取**：实际 `EpubParser`+`ResourceHelper` 在 Node 中（预解压）解析该书，得到 3 章、3 张图片资产（`S0_00-Cover.jpg`、`S0_00-01.png`、`S0_00-02.jpg`，均为文件存在且 mime 正确）、3 个 `BlockKind.IMAGE` 块均能按 `imageId` 找到图片；同时确认两处 ruby（`幻想杀手=Imagine Breaker`、`妹妹=Soror`）。测试见 [tests/test-epub-images.cjs](<tests/test-epub-images.cjs>)（`EPUB_IMAGE_PARSE_PASS`）。该书验证夹具仅放 `.toolchain/fixtures/duqian*`，不进交付归档。
2. **长按被 Image 内置手势抢占**：原代码在 Image 上使用 `.gesture(LongPressGesture())`，编译为 `GesturePriority.Low`；Image 自带长按/拖拽类系统手势，且外层 `Scroll` 还有 Pan 手势，优先级低的普通绑定无法稳定收到长按回调，所以长按无反应。现对图片设置 `.draggable(false)`，并用 `.parallelGesture(LongPressGesture({ repeat: false, duration: 450 }).onAction(...))` 并行绑定，长按必开图片菜单。同时把图片下方的说明文字也做成点击入口（“长按图片…（也可点此）”），作为手势平台差异的备用入口。
3. **菜单动作显式分发**：`ImageActionSheet.menuRow` 不再通过参数化的 @Builder 传递 `action` 闭包，而是 `menuRow(label, hint, actionId)` + `handleAction(actionId)` 显式分发 0–6：保存到文件、查看大图、复制信息/路径、复制地址/文件名、相册不可用提示、分享未接入提示、OCR 未接入提示。菜单外层改为 `Scroll` 且 `constraintSize({ maxHeight: '92%' })`，适应矮窗口/折叠屏，不会再让后半菜单超出屏幕而看似无操作。
4. **各可用操作走真实服务**：保存到文件 → `saveExistingFileWithPicker`（系统 DocumentViewPicker `save` 后按 fd 分块复制，避免覆盖截断）；查看大图 → `ImageViewer`（全屏 Image，缩放按钮、PanGesture 拖动、关闭）；复制信息/地址 → `copyTextToClipboard` 写系统文本剪贴板。FileService 测试新增真实 `saveExistingFileWithPicker` 路径：**22/22 通过**（包括保存目标字节与原图一致、Suggested filename 传递正确）。新增 [tests/test-image-actions.cjs](<tests/test-image-actions.cjs>) 做 9 项源码接线守卫（draggable(false)、parallelGesture、说明文字入口、7 个动作编号、无闭包参数转发、Scroll 限高、回调构造、Viewer 缩放/拖动/关闭等），**9/9 通过**。
5. **未接入能力仍明确提示**：保存到相册、系统分享、OCR 仍因当前构建未接入相应系统能力而在菜单中标注“不可用”并在点击后给明确 Toast（相册：“当前系统不支持直接保存到相册，可保存到文件”）；没有伪造成功。设备侧长按手势/系统保存选择器/剪贴板仍无真机可实测，需安装 **1.0.5（versionCode 1000005）** 复测。

### v1.0.4 ArkUI 分支渲染修复与 ruby 注音（上一版）

v1.0.3 安装后你反馈三种动画下翻页仍异常，并附注音测试截图。这次找到了**真正的 ArkUI 渲染根因**，同时修正了 `<ruby>` 注音显示：

1. **真正的翻页根因：@Builder 按值传参，ArkUI 未重跑不变的 `If` 分支**：`readingContent` 的 `if/else if/else` 分支里调用 `this.pageColumn(this.currentColumns()[0])`；`pageColumn(blocks)` 是一个按值接收 `blocks` 数组的 @Builder。翻页后 `pageIndex / visibleBlocks / pageRenderKey` 已更新，外层 `If` 也重新求值，但分支编号通常不变（仍是单栏正文），ArkUI 的局部更新**不会重新执行该分支生成函数**，于是内部的 `ForEach` 一直持有旧页的 `blocks` 数组快照——页码/进度可能已变，但正文永远不刷新，退出重进重建整棵树后才显示目标页。检查编译中间产物 `Reader.ts` 证实：原 `forEachUpdateFunction(elmtId, blocks, …)` 的 `blocks` 是创建时参数，不是响应式状态。
2. **修复**：`pageColumn(columnIndex: number)` 不再接收数组；其 `ForEach` 的第一个参数直接在自身更新回调里读取 `this.currentColumns()[columnIndex]`，编译后为 `forEachUpdateFunction(elmtId, this.currentColumns()[columnIndex], …)`。这样 `ForEach` 自己依赖 `visibleBlocks` / `pageIndex` / 设置 / 视口状态，页状态改变时必须重新求值并拿到新页数组；同时保留 v1.0.3 的同步提交、`visibleBlocks`、`pageRenderKey`、去 `turning` 门控。三种动画只是提交后的可选装饰，不再影响正文换页。
3. **ruby 解析**：`InlineSpan` 新增可选 `ruby?: string`。`HtmlExtractor` 新增 `<ruby>` 专门收集：`<rt>/<rtc>` 的注音不再进入正文，`<rp>` 括号被忽略，`<rb>/<rt>` 多个组合按顺序配对；`tidyInlineSpans` 复制时保留 ruby。HTML/EPUB(XHTML) 共用该解析器，所以 EPUB 的 `<ruby>幻想杀手<rt>Imagine Breaker</rt></ruby>` 现在得到 `text=幻想杀手, ruby=Imagine Breaker`，普通纯文本/搜索/选区偏移只包含基础文字。
4. **ruby 渲染**：ArkUI 的 `Text/Span` 当前 SDK 没有原生 ruby 属性（已在 SDK component d.ts 中确认无 ruby API），因此为含 ruby 的块新增专用 `rubyTextBlock`：按 token 用 `Flex(wrap)` 排流，ruby 项是一个 `Column`——上方 `Text(ruby)` 用 `max(10, 字号×0.56)` 的小字，下方是基础文字；以 `ItemAlign.End` 让同排普通字与基础文字底边对齐；保留标题字号、`textAlign` 对齐、首行缩进、列表符号、多行文本、链接/脚注点击。ruby 注音小字颜色为当前主题的 `secondaryText`。
5. **验证**：HTML 解析测试新增实际 `<ruby>` 用例（`9/9 通过`），确认“幻想杀手”span 带 `ruby='Imagine Breaker'`，纯文本为“这是幻想杀手的力量。”且不含注音/括号、不把 `rp` 当正文；`<rb>漢</rb><rb>字</rb><rt>かん</rt><rt>じ</rt>` 合并为 `漢字` + `かん じ`。Reader 回归现为 **16/16 通过**（新增“ForEach 必须在自身更新闭包读取 currentColumns()[columnIndex]”“pageColumn 不得接收 blocks 参数”“ruby 专用渲染分支存在”等断言）。编译中间产物已确认实际 `forEachUpdateFunction` 的动态读取。版本升至 **1.0.4（versionCode 1000004）**。
6. **ruby 限制**：ruby 块改用 Flex token 排版，因此这些块的 Text 长按选区/高亮下划线批注暂不可用（普通正文块不受影响）；ruby 注音不进入搜索/选区文本。自 v1.0.6 起 TXT 转换会在基础文字后以全角括号插入注音。Flex token 换行对中文/日文按字、拉丁文按词；极复杂 ruby（多组混排/嵌套样式）可能比原排版简单，但不再把注音横排进正文。

### v1.0.3 翻页提交路径重写（上一版）

v1.0.2 安装后你反馈“异常问题同前”。复核发现 v1.0.2 虽已修复留白与滚动偏移，但**翻页提交本身**仍沿用旧结构：`turnToPage` 先检查 `@State turning`，动画分支把 `pageIndex = safe` 放到 `animateTo` / `setTimeout`（145ms）之后，`animateTo` 一旦抛错或回调未按预期执行，页面不会切换且 `turning` 可能永远为 true，后续点击全部被拦截；即使没有动画，页面内容也只依赖 `currentPage()` 方法间接读取 pageIndex 与 ForEach 旧键复用。本次彻底移除这些门控：

1. 删除 `@State turning` 及 `nextPage`/`prevPage` 的 `turning` 早退；每次点击直达 `turnToPage`。
2. `turnToPage` **同步提交**：`pageIndex = safe` → `syncVisibleBlocks()` → `pageRenderKey++` → `resetScrollToTop()` → `persistProgress()` → 阅读时间统计。之后才尝试可选的淡入/滑动 `animateTo`，整段包在 try/catch 中；动画抛错时把透明度/位移还原。任何动画失败、未执行回调或定时器被挂起都**不影响已经完成的翻页**。
3. 新增 `@State visibleBlocks: PagedBlock[]`：每次 pageIndex 变化由 `syncVisibleBlocks()` 赋值为 `this.pages[this.pageIndex]`，`currentPage()` 直接返回该响应式数组，不再靠方法间接读 pageIndex。
4. 页面 `ForEach` 键改为 `${pageRenderKey}_${chapterIndex}_${blockIndex}`：每次翻页、重建分页都更换整套页面子节点身份，强制 ArkUI 创建新页视图，避免复用上一页节点。
5. 保留 v1.0.2 的 `.align(Alignment.TopStart)`、`Scroller.scrollEdge(Edge.Top)` 页首重置、`Scroll.onAreaChange` 真实阅读区与高度模型分页、底部菜单换行。
6. 回归测试增至 **16/16 通过**：新增断言检查 `turnToPage` 中 `pageIndex = safe` 必须早于 `animateTo`、每页函数体不含 `setTimeout`、不存在 `turning` 门控、存在 `visibleBlocks` 响应式状态、ForEach 键包含 `pageRenderKey`。版本升至 **1.0.3（versionCode 1000003）**，已重新 clean build（0 ArkTS error）。

### v1.0.2 阅读页显示范围修复（上一版）

用户反馈阅读页文字挤在中间、留白很大，点“下一页”无反应、退出重进后才显示目标页。修复了三处相互叠加的根因：

1. **ArkUI `Scroll` 默认居中**：`Scroll` 的子内容高度不足一屏时默认垂直居中，短页因此上下出现大块空白，看起来“显示范围过小”。阅读内容 `Scroll` 现在显式设置 `.align(Alignment.TopStart)`，所有页面从阅读区顶部开始排版。
2. **翻页时沿用旧滚动偏移**：页码状态已更新并落盘，但复用同一个 `Scroll` 节点时旧偏移未重置，新页内容可能不在当前视口，所以“页码变了却像没翻页，退出重进才看到目标页”。新增 `pageScroller: Scroller`，在 `rebuildPages`、`setPageImmediate`、`turnToPage` 提交/动画回调、阅读区尺寸变化时调用 `resetScrollToTop()`（`scrollEdge(Edge.Top)`，布局后再补一次重置）。无动画/淡入/滑动翻页路径都覆盖。
3. **分页容量偏小**：旧实现用“整窗高度 − 300vp”估算阅读区且每段额外多算一整行。现由阅读 `Scroll.onAreaChange` 回传**实际可用视口**（自动适配不同屏幕比例、系统栏、顶部/底部工具栏、横竖屏、底部按钮换行导致的高度变化），按实际行高、段落内边距/外边距、标题字号、图片估算块高度。仍以完整内容块分页，只有单个超长段落会在本页内滚动。
4. **底部菜单被截断**：原来的横向 `Scroll` 只显示到“转 TX…”一半，没有可发现的滚动提示。现改为 `Flex` 自适应换行：手机宽度每行 4 项、两行显示全部 8 个入口；宽度 ≥600vp 时 8 项一行显示。阅读区高度变化会触发重新分页。
5. **验证**：用用户提供的 EPUB 实际执行 ArkTS `EpubParser` 解析（18 章、4,414 块），再执行新的实际 `ReaderPagination.ets`：其第一章（index 5，400 块、14,130 字）在 **360×610 阅读视口**下由旧算法 **113 页 → 78 页**（约 31% 页面减少，短页/空白显著减少）；阅读区变矮为 360×470 时为 106 页，变大到 393×680 时为 63 页，所有块按原顺序恰好覆盖一次；78 页中仅 4 页低于估算高度 65%（因此将长块开始前留白压到很少）。测试见 [tests/test-reader-pagination.cjs](<tests/test-reader-pagination.cjs>)（**16/16 通过**）与验证夹具 [tests/repro-epub.cjs](<tests/repro-epub.cjs>)。版本升至 **1.0.2（versionCode 1000002）**，最终 HAP 已重新清理构建。

### v1.0.1 导入失败修复（重要）

用户反馈“导入书本总是失败，显示 No such file or directory”。根因与修复：

1. **根因一（直接原因）**：`@ohos.file.fs.accessSync(path)` 的真实返回类型是 `boolean`，文件/目录不存在时返回 `false`；旧 `pathExists()` 忽略了返回值、只看有没有抛异常，于是把不存在的 `books/` 等目录误判为存在，`ensureDir()` 直接 return，随后复制临时文件时报 `No such file or directory`。现改为 `return fs.accessSync(path)`（并保留异常兜底）。该单点 bug 会让**所有格式**的首次导入都失败。
2. **根因二（ZIP 系格式的下一处阻塞）**：HarmonyOS `zlib.decompressFile` 要求输入路径以 `.zip` 结尾。书籍实际保存为 `source.epub/.cbz/.fbz/.docx/.odt`；现 `ArchiveService.extractTo` 先复制出临时 `*.source.zip` 再交给 zlib，解压后清理临时 zip。
3. **复制逻辑加固**：`copyUriToSandbox`/`copyFileToSandbox` 改为显式按 fd 读写分块并自动创建目标父目录，不依赖 `copyFileSync(fd, dest)` 对 Picker URI 的实现细节。导入失败消息现在带上失败阶段（“复制到应用沙箱/计算文件哈希/保存书籍副本/保存附属图片/解析书籍内容/保存封面/保存书架记录”），便于定位。
4. **回归测试**：新增 [tests/test-fileservice.cjs](<tests/test-fileservice.cjs>)，用文件不存在时返回 `false` 的 HarmonyOS 语义 mock 执行**实际** `FileService.ets` 与 `ArchiveService.ets`，覆盖“缺失目录→ensureDir→复制→哈希→读回→zlib 接收 `.zip` 文件”的 19 项检查，全部通过。版本升级至 **1.0.1（versionCode 1000001）**，最终 HAP 已重新真实构建。

## 2. 已实现功能

### 书架与数据

- DocumentViewPicker 多选导入（最多 50 个/批），复制到应用沙箱 `filesDir/books/<bookId>/source.<ext>`；按 SHA-256 内容哈希去重，同一内容再次导入会被识别为重复文件。
- 初始默认书架内置 **《食用指北》** EPUB 使用手册（v1.2.0 更新）：随包 rawfile 首次启动导入、升级时原地刷新，含弹注、ruby、批注六色、预置批注/书签、图片演示、转换/拆分选项、文件夹与导出说明、更新日志；详见第 1 节 v1.2.0 说明。
- **文件夹分组**：新建/重命名/删除文件夹，空文件夹持久保留；按文件夹或未分类筛选；详情页点选文件夹或输入新名称单本加入；多选“移动到文件夹”批量移入已有文件夹、未分类，或“新建文件夹并移动”；管理面板显示每夹书本数，删除文件夹只把书归回未分类（不删书/文件）；旧 `Book.group` 自动迁移，文件夹与归属随 JSON 备份。
- 书架网格/列表两种视图；封面（无封面时用书名首字占位，不冒充图标）、书名、作者、格式、进度、文件夹、标签；按最近阅读/书名/作者/导入时间/进度排序；按书名或作者搜索。
- 点“多选”进入批量模式：全选/取消、批量转 TXT、批量拆分、移动到文件夹、批量导出、多选删除；长按书籍打开详情面板，编辑文件夹、标签或导出单本。
- 解析缓存清理不删除书架、设置、书签、批注、统计与持久封面；删除书籍同时清理源文件、附属图片、缓存、书签、批注、统计与拆分配置。
- preferences 持久化：书架数据、阅读设置、书架视图/排序/分组、书签、批注、阅读进度、统计、TXT 章节正则、拆分节点/选项、最近转换选项。

### 阅读器

- 按字号、行距、页边距与**实际阅读区尺寸**估算的**分页阅读**，每页以完整内容块为分页单位，超长段落页内可滚动；每次翻页重置滚动到页首并顶部对齐；页码、章节、进度百分比、上一页/下一页、章节切换。
- 目录（树形可折叠/列表两种显示）、书签增删与跳转、批注列表与跳转。
- 阅读设置：字号、行距、页边距、字体、左/中/右对齐、首行缩进、双栏（视口宽 ≥640vp 时生效）、横屏/平板自适应、翻页动画（无/淡入/滑动）；主题包括羊皮纸、纯白、护眼绿、夜间和自定义背景/文字色（`#RRGGBB`）。顶部可快捷切换夜间/护眼。
- **正文选区批注**：在正文 Text 上使用 `onTextSelectionChange` + `bindSelectionMenu`，长按并拖动选择文字后出现“高亮 / 下划线 / 笔记”菜单；打开批注编辑层后可调整摘录（必须是原段落连续文字）并填写笔记。保存后按精确字符区间用 Span 的 `textBackgroundStyle` 做高亮、`decoration` 做下划线，并保留批注列表中的笔记。
- **弹注优先**：点击 `NOTE` 类型 Span（EPUB2/EPUB3、FB2、Markdown、HTML、ODT、DOCX 脚注等解析出的注号）优先弹出底部注释层；显示注释标题、来源、正文、`当前/总数`，可滚动、可关闭、上一条/下一条切换；关闭后仍在原阅读位置。
- 注释或内部链接目标无法解析时：若存在 `targetChapter`，跳转到目标并显示“返回原位置”条；点击后精确恢复原章节与原页。无目标时给出明确 Toast“注释定位失败…”，不会静默失败。
- 全文搜索：阅读器内底部面板与独立 [Search 页面](<entry/src/main/ets/pages/Search.ets>) 两种入口；逐章/逐块异步搜索、最多 500 条结果、可取消；结果列表点击跳到对应章节/内容块。
- 阅读统计：本地累计阅读秒数、翻页数/字数（按页面文本长度估算）、当日、连续阅读天数、有记录天数、分本书统计。
- 解析/搜索/转换/拆分均有取消令牌路径；阅读器首次加载提供“取消加载”按钮，转换/拆分队列提供取消按钮与失败项重试。

### 导出与导入

- 设置页与批注面板的“导出 JSON 备份”通过系统保存选择器保存 JSON；内容包括书籍引用、设置、进度、书签、批注、统计、拆分节点配置；“导入 JSON 恢复”由系统文件选择器读取并校验 schema/version 后合并恢复。
- 备份不包含书籍原文件。书籍 ID 由内容哈希生成，重新导入同一文件（得到相同 bookId）后可恢复进度、书签、批注和拆分节点。
- **导出书本到设备**：详情页“导出书本”或选中的“导出”，通过系统保存选择器把沙箱原书按字节写到设备所选位置，建议名称为 `书名.原扩展名`；单本或逐本批量，支持取消，导出不改变书架记录/进度。需要纯文本仍用转 TXT/拆分。

### 格式解析（解析器插件化）

统一接口位于 [FormatParser.ets](<entry/src/main/ets/parser/FormatParser.ets>)：

```
probe(file) → parseMetadata(file) → parseToc(file) → parseContent(file, chapter/position)
→ resolveLink(file, href) → extractCover(file) → extractPlainText(file, options)
```

实际实现为 `ParserContext` 承载文件/编码/取消选项，接口方法为 `probe(ctx)`、`parseMetadata(ctx)`、`parseToc(ctx)`、`parseContent(ctx, chapterIndex)`、`resolveLink(ctx, href, fromChapter?)`、`extractCover(ctx)`、`extractPlainText(ctx)`；`ParserRegistry` 是注册表。所有解析器均基于纯 ArkTS 轻量 XML DOM 与系统 `@ohos.zlib` 解压，不引入 npm 包。

| 格式 | 支持等级 | 范围与限制 |
|---|---|---|
| EPUB2 | 核心完整（文本） | `META-INF/container.xml`、OPF、manifest、spine、`toc.ncx`/NCX、EPUB2 脚注/尾注链接、封面、内嵌图片；检测 `encryption.xml`/`rights.xml` 的 DRM 并拒绝 |
| EPUB3 | 核心完整（文本） | `nav.xhtml` 目录、spine、manifest、`epub:type=noteref`、脚注/尾注 aside、封面、内嵌图片；不执行脚本/音视频 |
| TXT | 核心完整 | UTF-8、UTF-16LE/BE（BOM/探测/手动），GBK/GB18030 自动检测与手动覆盖；章节标题正则生成目录（默认规则+可在设置中自定义）；分块异步读取 |
| HTML | 核心完整（文本） | h1–h6 生成目录/章节、段落、链接、图片（data URI、多选同批导入的本地附件）；不执行 JS、不联网 |
| Markdown | 核心完整（文本） | ATX/Setext 标题生成目录、段落、列表/引用/代码块、内部链接、`[^x]` 脚注定义、`^[...]` 行内脚注、图片（data URI/同批附件） |
| FB2 | 核心完整 | FictionBook XML、嵌套 section、TOC、notes body、`type="note"` 链接、Base64 内嵌图片、coverpage |
| FBZ | 核心完整 | ZIP 解压后取最大的 `.fb2` 并复用 FB2 解析 |
| CBZ | 核心完整（图片） | 自然文件名排序、每页一章、目录/页码、点击进入全屏缩放查看、长按菜单；**不转 TXT、不拆分文本**（明确提示“图片漫画不支持文本转换/拆分”） |
| MOBI | 基础尽力 | BOOKMOBI PalmDB/MOBI 头、EXTH 元数据、PalmDOC 未压缩/标准压缩文本、基础章节正则、基础图片提取、基础 `filepos` 注释链接（根据注号形状/位置启发式） |
| AZW3/KF8 | 基础尽力 | 仅非 DRM 的 PalmDOC 基础文本/元数据/图片；不解析复杂 KF8 排版。HUFF/CDIC、DRM、读不到文本时明确报错 |
| RTF | 基础尽力 | 段落、`\outlinelevel` 标题、简单页/段控制、`\uN`、`\'hh`（支持代码页 936/54936/65001/1252；其他单字节按 Latin-1 近似并警告）、基本 PNG/JPEG `\pict` 十六进制图片 |
| DOCX | 基础尽力 | ZIP+XML 正文、heading 样式/outlineLvl 目录、段落、简单表格文本、内嵌图片、基础超链接、脚注/尾注文本；不保证复杂样式、文本框、批注、修订 |
| ODT | 基础尽力 | ZIP+XML 正文、`text:h` 标题/outline-level、段落、列表/表格文本、内嵌图片、基础链接、`text:note`/`note-ref` 脚注尾注 |
| PDF | **明确不支持** | 未集成 PDF Kit；导入/转换/拆分提示“PDF 未实现/需系统能力”。扫描版 PDF 不提供 OCR |
| CBR / DJVU | **明确不支持** | 无 RAR 解压/漫画渲染或 DjVu 解码器，明确报错 |
| 加密/DRM、损坏、超大、未知 | 明确报错 | 各解析器抛出 `DrmProtectedError`/`CorruptFileError`/`FileTooLargeError`/`UnsupportedFormatError` 等明确错误；导入失败列表展示，不生成空书 |

## 3. 格式转换（首期目标：TXT）

转换器与解析器解耦：[Converter.ets](<entry/src/main/ets/convert/Converter.ets>) / [ConverterRegistry.ets](<entry/src/main/ets/convert/ConverterRegistry.ets>) / [TxtConverter.ets](<entry/src/main/ets/convert/TxtConverter.ets>)。转换只消费解析器 `extractPlainText(ctx)` 返回的 `PlainDocument`，**绝不从 UI 抓取文本**。`ConverterRegistry` 的目标格式扩展点是 `Converter` 接口；目前仅实现 TXT，不虚构其他目标格式。

- ruby 注音：TXT 转换（含按节点拆分 TXT）会把每个带 `ruby` 的基础文字 span 输出为 `基础文字（注音）`，例：`幻想杀手（Imagine Breaker）`、`妹妹（Soror）`。不写 ruby 的 span 不受影响；转换/拆分共用同一 `TextRenderer.renderUnits`。
- 入口：书架多选“转 TXT”、阅读器底部“转 TXT”、首页底部“转换”、设置/转换中心；[ConversionCenter 页面](<entry/src/main/ets/pages/ConversionCenter.ets>) 中可选择书籍、单文件/批量转 TXT。
- 来源支持：EPUB2/3、TXT、HTML、Markdown、FB2/FBZ、非 DRM MOBI/AZW3（基础）、RTF、DOCX、ODT。PDF 报“PDF 未实现/需系统能力”；CBZ/CBR/DJVU 报“图片漫画不支持文本转换（图片内容不支持转 TXT）”。
- 输出编码：UTF-8、UTF-8 with BOM、GBK、GB18030、UTF-16LE、UTF-16BE。
- 源编码：自动检测、UTF-8、GBK、GB18030、UTF-16LE、UTF-16BE；TXT/HTML 等文本源可手动覆盖。自动检测依据 BOM、UTF-8 严格校验、带 NUL 的 UTF-16 启发式、GB18030/GBK 严格校验；无 BOM 的少见 UTF-16 文本可能需手动选编码。
- 换行：LF / CRLF。
- 可选：书名/作者/格式/语言/出版元数据头；目录；注释；图片文本标记 `【图片：…】`；章节分隔符（前后补空行，可清空为空行）。
- 注释开关：默认包含，**将注释正文内联替换到原注号所在位置**，默认格式 `（注：注释正文）`，可选 `[注：…]`、`【注：…】` 或自定义前缀/后缀；长注释换行后缩进 4 空格；没有注释开关时**移除注号、保留正文**（UI 明示）。
- 注释定位失败：保留原注号，在该章末尾追加 `【注释】` 区块，每项标记 `（注释定位失败）`；转换报告统计 `unresolvedNotes`。仅当注号无法定位/没有正文时降级，默认不会把有效注释堆到文末。
- 不可编码字符策略：替换为 `?`、跳过、报错中止。GB18030 可编码全部 Unicode 标量；GBK 不能编码的 emoji/扩展汉字等按策略执行；选择 UTF-8 with BOM 时强制写 BOM；普通 UTF-8 可选 BOM；UTF-16LE/BE 可选写 `FF FE`/`FE FF`；GBK/GB18030 无 BOM（UI 中明确说明）。
- 输出：应用沙箱 `filesDir/converted/<安全书名>_<时间戳>_<任务序号>.txt`，通过系统保存选择器可另存到用户选择位置；批量结果卡片显示输出路径、大小、编码、注释定位失败数、替换/跳过字符数。
- 批量队列（[ConversionQueue.ets](<entry/src/main/ets/convert/ConversionQueue.ets>)、[ConversionService.ets](<entry/src/main/ets/services/ConversionService.ets>)）：顺序异步、进度/当前任务、取消、失败项重试、逐项错误报告；成功结果保留。

### 编码实现说明

[EncodingCodec.ets](<entry/src/main/ets/encoding/EncodingCodec.ets>) 是纯 ArkTS 编解码器，不依赖平台 TextEncoder 对 GBK/GB18030 的可用性：

- 自带 UTF-8、UTF-16LE/BE 校验/编解码与 BOM 处理。
- 自带 GBK(CP936 兼容) 与 GB18030 映射表，资源位于 `entry/src/main/resources/rawfile/`：`unicode_to_gbk.bin`、`gbk_to_unicode.bin`、`unicode_to_gb18030_2.bin`、`gb18030_2_to_unicode.bin`、`gb18030_ranges.json`；由 [make_encoding_tables.py](<tools/make_encoding_tables.py>) 从 Python 标准库生成并补入 CP936 欧元符号 `0x80` 单字节别名。
- 28 组解码向量 + 往返/自动检测/BOM/策略/非法字节测试共 98 项断言通过（见第 11 节）。非法字节在严格模式抛出 `EncodingError`，不会静默替换成乱码；只有显式选择替换/跳过策略时才按策略处理输出不可编码字符。

## 4. 拆分文档

核心位于 `entry/src/main/ets/split/`：

- 节点模型 `SplitNode` 字段：`id/type/title/startOffset/endOffset/level/source/enabled/sortOrder/note/unitIndex/side`。类型为 `chapter` 或 `free`。
- 章节节点：从目录/标题/章节正则/分页规则生成。UI 的“从目录/标题重建章节节点”按一级/二级/三级/全部层级启用对应章节节点，保留自由节点。
- 自由节点：阅读位置（来自阅读器菜单带入的当前章节/内容块）、关键词（所有含关键词的块）、正则（所有匹配块，最多 300 个）、页码（按约 600 字符/页估算）、字符偏移、段落序号（正文段落块从 1 计数）、书签、批注、手动选择段落（预览上下文后选“前/后”）、每 N 段规则、每 N 块分页规则。UI 支持“在匹配位置之前/之后拆分”。
- **边界模型**：规范化内容块序列中每个块带全局字符 `startOffset/endOffset` 与执行缓存 `unitIndex`；所有节点边界最终吸附到块边界。正文、标题、图片占位都计入规范化文本；不会在段落内部切断。`startOffset/endOffset` 对应规范化纯文本偏移，不是屏幕上 SVG/HTML 的 DOM 偏移。
- 拆分模式：仅章节节点、仅自由节点、混合节点；执行时始终按文档位置排序，忽略模式外的节点；节点列表的“上移/下移”只改变显示顺序/同位置节点命名优先级，不会重排正文。
- 节点编辑：点击列表节点后重命名、编辑备注、启用/禁用、上移/下移、删除、与后一段合并（禁用下一个有效边界，相邻区间合并）、禁用全部节点（取消拆分）、在阅读器中预览位置；列表每项显示来源、单元、偏移与上下文片段。
- 选项（与转换器共用编码/注释/换行逻辑，但拆分选项独立保存）：模式、元数据、目录、注释内联及括号样式、章节分隔符、是否保留章节标题（关闭会移除标题块，仅移除标题，不重排正文）、输出编码/BOM/源编码/换行/不可编码策略、命名模板、冲突策略。空区间跳过并计数。
- 命名默认 `{title}_{index}_{node}.txt`；支持 `{title}`、`{author}`、`{index}`（从 1 开始）、`{node}`、`{date}`；最终经过安全文件名校验（移除 `<>:"/\|?*` 和控制字符、尾部点/空格，限长 110），无 `.txt` 自动补上。冲突策略：自动追加 `_2`、`_3`… / 覆盖同名文件 / 跳过同名文件；均不覆盖未明确允许覆盖的文件。
- 预演（[SplitExecutor.preview](<entry/src/main/ets/split/SplitExecutor.ets>)）：显示将生成文件数量、每个文件名、起止偏移、内容块数、空区间标记、上下文摘要与警告。预演弹窗确认后才执行。
- 执行（异步 `execute`，逐节检查取消令牌）：输出多个 TXT 至 `filesDir/split/<bookId>/<时间戳>/`；执行报告（[SplitReport.ets](<entry/src/main/ets/split/SplitReport.ets>)）包含成功/失败/跳过数、空区间数、注释定位失败数、替换/跳过字符数、编码、总字节、输出目录、逐文件路径/大小/偏移/注释定位失败数、逐项失败原因、取消标志与耗时。UI 为每个输出提供“保存到文件”，调用 DocumentViewPicker 保存到用户位置。
- 连续不重叠：各区间单元按 `[boundaries[i], boundaries[i+1])` 覆盖 `[0, units.length)`，不重不漏；空文档或没有启用节点的计划给出明确警告/单个全文输出。
- 节点配置按 bookId 存入 preferences（`split_config_v1_<bookId>` 及索引），重新进入可继续编辑和复用；同书内容哈希决定 bookId 稳定。

## 5. 图片长按能力

统一组件：[ImageActionSheet.ets](<entry/src/main/ets/components/ImageActionSheet.ets>)；大图组件：[ImageViewer.ets](<entry/src/main/ets/components/ImageViewer.ets>)。所有图片在解析阶段异步提取到缓存；EPUB、CBZ、FB2/FBZ、HTML/Markdown（提取到的图片）、DOCX/ODT、RTF、MOBI/AZW3（基础提取成功时）的图片块都复用同一长按菜单。CBZ 漫画同时支持点击进入大图查看。

| 能力 | 支持/降级 |
|---|---|
| 保存图片到文件 | 支持。系统 `DocumentViewPicker.save` 让用户选位置，应用按字节复制到所选 URI；失败 Toast 明确原因 |
| 保存到相册 | 支持。`showAssetsCreationDialog`（API 12+）每次弹系统确认；确认后把沙箱原图分块写入返回的授权 URI，取消明确提示。无需相册权限；不能指定目标相册。jpg/jpeg/png/gif/webp/bmp/heic/heif 进白名单，其余（含 SVG）建议保存到文件 |
| 复制图片 | 不声称复制位图。菜单“复制图片信息/路径”写入文本剪贴板：文件名、原始地址、本地路径、说明；通过 `pasteboard.MIMETYPE_TEXT_PLAIN` |
| 复制图片地址/文件名 | 支持文本复制；`data:` 内嵌图地址会改为复制文件名，避免复制超长 data URI |
| 查看大图 | 支持全屏黑底查看，按钮缩放 50%–400%、重置/适应、PanGesture 拖动、关闭；未接入手势库的捏合缩放 |
| 分享图片 | 支持。Share Kit `systemShare.SharedData` + `ShareController.show` 打开系统分享面板，传沙箱 file URI/按扩展名映射的 UTD（jpg/png/gif/bmp/tiff/ico 精确，其余 general.image），SINGLE + DETAIL；实际发送由系统面板决定 |
| OCR 识别文字 | 未接入系统 OCR。菜单项点击提示“当前版本未接入系统 OCR 文字识别。” |
| 图片异步/错误 | 长按只记录图片信息并弹菜单，不读全图阻塞 UI；图片文件缺失、保存/复制失败均 Toast；析出图不存在时显示占位说明，不伪造图片 |

## 6. 图标与命名

- **来源**：已读取提示词末尾附件对象，并复制为 [source/icon-attachment.jpg](<source/icon-attachment.jpg>)：608×608 JPEG、24,532 字节、SHA-256 `b364aa87b37e446b2d13cb33499fbfc99362789ba81a04b81e61a1d81e9e1430`，与提示词一致。工作区自带的 `icon.jpg` 是另一份 18,696 字节的预览规范化副本（哈希 `5c82b94e…`），保留在 `source/icon-workspace-original.jpg`，没有用于图标。
- **处理**：保持比例、不拉伸、不裁剪（源本身 608×608 正方形），用 Pillow 转 RGBA、Lanczos 等比缩放到 **1024×1024**，保存 PNG。由 [tools/make_icon.py](<tools/make_icon.py>) 生成，报告见 [docs/ICON_REPORT.json](<docs/ICON_REPORT.json>)。
- **资源**：`entry/src/main/resources/base/media/app_icon.png`（1024×1024 RGBA PNG，568,521 字节，SHA-256 `8396b6e7a5c930e687d17a3e7675e156239f674599085fd5d51160ba83fc109c`）；同字节副本在 `AppScope/resources/base/media/app_icon.png`；`entry/.../media/startIcon.png` 亦为同源 1024 PNG。
- **引用**：`AppScope/app.json5` 的 `icon: "$media:app_icon"`；`entry/src/main/module.json5` 的能力 `icon: "$media:app_icon"`、`startWindowIcon: "$media:startIcon"`。使用**单层 icon**，没有 `layered_image.json`。
- **HAP 内**：`resources/base/media/app_icon.png` 存在。SDK 的 restool 自动把启动图标优化为 512×512 RGBA PNG（SHA-256 `5e5b9d15…`），与独立按 1024 源图 bicubic 缩到 512 的像素平均绝对差为 0.8648/255，确认是附件图标的派生优化而非替换；`startIcon.png` 在 HAP 中保留 1024×1024 原图字节。`tools/verify_hap.py` 的 32 项核验覆盖这些事实。
- **命名**：所有显示入口（AppScope string、entry string `app_name`、module label、ability label）为 みゃー姉；bundleName `com.example.ebookreader`；工程名 `ebookreader`；模块 `entry`；HAP 文件名包含 `ebookreader`。构建后原始名 `entry-default-unsigned.hap`，最终文件 `ebookreader-entry-default-unsigned.hap` 是**字节相同**的复制件。

## 7. 工程结构

完整实际目录树见 [docs/DIRECTORY_TREE.md](<docs/DIRECTORY_TREE.md>)。摘要：

```
ebookreader/
├── AppScope/ (app.json5, resources/base/{string.json, media/app_icon.png})
├── entry/
│   ├── build-profile.json5, hvigorfile.ts, oh-package.json5
│   └── src/main/
│       ├── module.json5
│       ├── ets/{entryability,pages,components,parser,convert,split,services,model,common,encoding,reader}
│       │   ├── pages: Index, Reader, Search, Settings, ConversionCenter, SplitDocument
│       │   ├── parser: FormatParser, ParserRegistry, XmlDom, DocumentBuilder, TxtParser, HtmlParser, HtmlExtractor, MarkdownParser, EpubParser, Fb2Parser, CbzParser, MobiParser, RtfParser, DocxParser, OdtParser, ResourceHelper
│       │   ├── convert: Converter, ConverterRegistry, TxtConverter, TextRenderer, NoteInlineProcessor, ConversionQueue
│       │   ├── reader: ReaderPagination（分屏高度/字号/间距估算分页）
│       │   ├── split: SplitModels, SplitDocumentModel, SplitNodeGenerator, SplitNodeManager, SplitPlanner, SplitExecutor, SplitReport
│       │   └── services: AppService, FileService, ArchiveService, SearchService, StatsService, UserDataService, ConversionService, ClipboardService
│       └── resources/{base,rawfile}
├── build-profile.json5, hvigorfile.ts, hvigor/, oh-package.json5
├── docs/, tests/, tools/, dist/, source/
├── README.md
└── .toolchain/（仅本机构建用，.gitignore 已忽略，不是应用依赖）
```

图片提取/长按能力由 `parser/ResourceHelper.ets`、`components/ImageActionSheet.ets`、`components/ImageViewer.ets`、`services/FileService.ets` 与 Reader 中的图片块逻辑实现；实际完整列表以 [docs/DIRECTORY_TREE.md](<docs/DIRECTORY_TREE.md>) 为准。

## 8. 测试与验证

所有测试均直接执行工作区中的真实源码模块（用 hvigor 自带的 TypeScript 转译纯 ArkTS 模块；仅对系统 Kit 做必要的运行桩）：

```powershell
& 'D:\nodejs\node.exe' tests\test-encoding.cjs
& 'D:\nodejs\node.exe' tests\test-core.cjs
& 'D:\nodejs\node.exe' tests\test-parsers.cjs
& '<bundled Python>' tools\verify_hap.py
```

> 测试脚本顶部从 `.toolchain/command-line-tools/hvigor/hvigor/node_modules/typescript` 加载 TypeScript。该 `.toolchain` 是本机构建环境（已 `.gitignore`，源码归档不包含）；在另一台机器上运行这些单测前，请先按第 9 节获取 CLI，或把脚本中的 `tsPath` 改到本机 TypeScript 安装位置（并保留 SDK Node 兼容版本）。

- [tests/test-encoding.cjs](<tests/test-encoding.cjs>)：实际 `EncodingCodec.ets`，**98/98 通过**（6 种编码的往返/解码、BOM、自动检测、GBK 替换/跳过/报错、非法字节严格报错）。
- [tests/test-fileservice.cjs](<tests/test-fileservice.cjs>)：实际 `FileService.ets`/`ArchiveService.ets` + HarmonyOS `accessSync` 返回 boolean 的 mock，**22/22 通过**（缺失目录创建、URI 复制、SHA-256、分块读取与读回、递归清理、zlib 临时 `.zip` 命名与清理、**`saveExistingFileWithPicker` 保存图片字节/建议文件名**）。
- [tests/test-reader-pagination.cjs](<tests/test-reader-pagination.cjs>)：实际 `ReaderPagination.ets`，**16/16 通过**（视口高度/双栏/字号影响、块索引恰好覆盖一次、Reader 顶部对齐与 Scroller 重置接线、底部菜单响应式换行、v1.0.3 同步提交 `pageIndex` 早于动画、无 `turning` 门控、无 `setTimeout` 依赖、`visibleBlocks` 响应式状态、`pageRenderKey` 页面键、**v1.0.4 `pageColumn(columnIndex)` 的 `ForEach` 动态读取 `this.currentColumns()[columnIndex]`、不按值接收 blocks 数组、ruby 专用渲染分支存在**；用户 EPUB 章节 78 页/旧 113 页、更矮视口 106 页、393×680 为 63 页、非末尾页低填充 ≤4/78）。
- [tests/test-core.cjs](<tests/test-core.cjs>)：实际 TextRenderer/TxtConverter/Split 模型/生成器/管理器/规划器，**13/13 通过**（注释内联位置、括号与长注释换行缩进、不含注释移除注号、未定位注释降级与计数、分隔符/元数据/目录、图片占位、TXT 转换、**ruby 在基础文字后以全角括号插入且不重复**、章节/自由/混合模式、仅章节/仅自由、连续不重叠、节点编辑/排序/合并、周期规则、空文档计划）。
- [tests/test-parsers.cjs](<tests/test-parsers.cjs>)：实际 XmlDom/TXT/Markdown/HTML/FB2 解析，**9/9 通过**（章节和目录、脚注定位与内联、未知脚注、内部链接目标、FB2 嵌套 section/notes/cover/二进制图片、**HTML `<ruby>/<rt>/<rp>/<rb>` 基础文字与注音分离**）。
- [tests/test-image-actions.cjs](<tests/test-image-actions.cjs>)：图片长按/操作链源码守卫，**9/9 通过**（Image `.draggable(false)` + `parallelGesture(LongPressGesture)`、说明文字点击入口、7 个动作编号显式分发、不向 @Builder 传回调参数、菜单可滚动限高、保存到相册/分享回调、OCR 仍不可用、ImageViewer 缩放/适应/拖动/关闭）。
- [tests/test-image-album-share.cjs](<tests/test-image-album-share.cjs>)：**6/6 通过**——stub 系统 kit 后运行真实 `ImageOutputService`，验证相册确认参数/授权 URI 分块字节复制/取消不写/不支持格式与错误分支，分享 record 的 URI/UTD/title/description 与 SINGLE/DETAIL，以及未申请受限权限。
- [tests/test-epub-images.cjs](<tests/test-epub-images.cjs>)：用用户新提供的“读前必看”EPUB 在 Node 中预解压并执行**实际 `EpubParser`+`ResourceHelper`**，断言 3 章、3 张图片资产（封面 + 2 张内文图）文件存在且 mime/资产 ID 匹配、3 个图片块可被 Reader 查找、ruby 两处保留。输出 `EPUB_IMAGE_PARSE_PASS`。
- [tests/test-ui-options.cjs](<tests/test-ui-options.cjs>)：选项响应式/溢出源码守卫，**11/11 通过**（ConversionCenter/SplitDocument 的 Button/Toggle 必须在 observer 内读实时 state、不得向选择 Builder 传 `===` 结果或回调；Settings/ReaderSettingsPanel 字体/对齐/动画按钮必须用 cycle builder 重算标签；ConversionCenter、SplitDocument、Settings、ReaderSettingsPanel、Index 不再使用横向 Scroll，全部 wrap Flex；**SplitDocument 节点启用开关 on-change 即时 `updateNode` + `commit` 并立即 Toast；主题按钮 bottom 10 间距**）。
- [tests/test-manual-book.cjs](<tests/test-manual-book.cjs>)：内置《食用指北》实际 `EpubParser` 解析 + `ManualBook` 种子函数，**31/31 通过**（10 章、174 块、3 弹注、3 ruby、2 图片、文件夹/导出章节、更新日志到 v1.3.0、相册/分享主题、版本一致性断言、旧键数组与 seed 原地刷新源码）。需要 `.toolchain/fixtures/manual-cache/extracted` 预解压夹具。
- [tests/test-annotation-colors.cjs](<tests/test-annotation-colors.cjs>)：弹注下一条与批注颜色回归，**7/7 通过**（NotePopup 必须从 live index 取 title/body；6 色合法/兜底/ARGB 背景纯函数断言；Reader 保存颜色/渲染颜色/key 含颜色；AnnotationPanel 色点与改色回调；AppService 持久化；预置批注示例色）。
- [tests/test-folders-export.cjs](<tests/test-folders-export.cjs>)：**10/10 通过**——实际加载转译后的 AppService（stub 文件服务/picker）验证文件夹规范化/重名拒绝、新建/重命名/删除、批量移动/未分类、详情自动建夹、筛选哨兵、导出命名与缺失源文件报错、备份含 folders/group、UI 接线源码。
- [tools/verify_hap.py](<tools/verify_hap.py>)：**32/32 通过**，核验 HAP zip 完整性、原/终哈希一致、manifest 身份/API/无权限、版本 1.3.0、应用名在 resources.index 的 UTF-8 编码、图标来源与包内图标派生关系、编码 rawfile、内置手册 rawfile 及哈希、六页面注册、未签名等；结果见 [docs/HAP_VERIFY.json](<docs/HAP_VERIFY.json>)。
- [tools/package_source.py](<tools/package_source.py>)：把源码/文档/测试/工具/最终 HAP 打包成 `dist/ebookreader-project-source-and-hap.zip`（不包含 `.toolchain`、编译中间物和未签名原始 HAP 之外的构建目录）；`dist/SHA256SUMS.txt` 同时列出 HAP、工程归档和原始 HAP 的 SHA-256。
- 最终 clean-build：**BUILD SUCCESSFUL**，退出码 0，ArkTS 编译 0 error，239 条编译器 warning（主要是 `showToast`/`router.pushUrl`/`router.getParams`/`animateTo` 的 deprecated 提示，以及“函数可能抛异常”的语法建议）；打包日志 `No signingConfig found for product default`，因此 SignHap 被跳过，产物为未签名。

更详细记录、未执行项与限制见 [docs/VERIFICATION.md](<docs/VERIFICATION.md>)、构建细节见 [docs/BUILD_REPORT.md](<docs/BUILD_REPORT.md>)。

**未在本机执行**：没有真机/模拟器，因此未实际点击验证 DocumentViewPicker、zlib 解压、系统剪贴板、preferences、Text 选区菜单等设备侧行为；这些代码已通过 ArkTS 编译，但不应把编译通过当作设备实测通过。真实导入/转换/拆分的端到端 UI 验证需在 DevEco Studio 模拟器/真机上有签名安装后进行。

## 9. 构建（本机实测）

### 9.1 环境探测结果

- 初始工作区仅有 `icon.jpg`；PATH 中没有 `hvigorw`/`hvigor`/`ohpm`/`hdc`/`java`，常见 DevEco/SDK 安装目录均不存在。
- 从 Hugging Face 社区镜像下载了官方 **HarmonyOS Command Line Tools 6.0.1.251 for Windows x64**（[镜像地址](https://huggingface.co/csukuangfj/harmonyos-commandline-tools)）；归档 SHA-256 核对为 `fced75a65e23d0fdbb76123a854f83232c361971b027f69befdafd243c2dec32`，解压于 `.toolchain/command-line-tools`。内含：
  - HarmonyOS SDK 6.0.1 Release（`OpenHarmony 6.0.1.112`，API 21），hvigor `6.21.1`，hvigor-ohos-plugin `6.21.1`，ohpm `6.0.1`，Node `v18.20.1`；
  - 命令：`bin\hvigorw.bat`、`bin\ohpm.bat`（SDK 工具链路径 `sdk/default/...`）。
- Command Line Tools 不带 JBR；使用本机已有 OpenJDK 11（`D:\Mathematica\SystemFiles\Java\Windows-x86-64`，`JAVA_HOME` 可换成本机任意 JDK 11）。纯 ArkTS 编译/打包主要使用内置 Node；Java 仅作为 hvigor 环境配置存在。
- 未下载/生成任何签名材料；`build-profile.json5` 的 `signingConfigs: []`。

### 9.2 实际最终构建命令

在工程根目录（本机实际环境）：

```powershell
$env:DEVECO_SDK_HOME = (Resolve-Path '.toolchain\command-line-tools\sdk').Path
$env:HVIGOR_USER_HOME = (Join-Path (Get-Location) '.toolchain\hvigor-user-home')
$env:NPM_CONFIG_CACHE = (Join-Path (Get-Location) '.toolchain\npm-cache')
$env:JAVA_HOME = 'D:\Mathematica\SystemFiles\Java\Windows-x86-64'
$env:PATH = "$env:JAVA_HOME\bin;$env:PATH"
& '.toolchain\command-line-tools\bin\hvigorw.bat' assembleHap --mode module `
  -p product=default -p module=entry@default -p buildMode=release --no-daemon
```

曾遇到的工具链环境问题（均已解决、非工程代码问题）：默认 `HVIGOR_USER_HOME` 在 `C:\Users\...\.hvigor` 时沙箱权限失败；将缓存放到工作区并设置 `HVIGOR_USER_HOME` 后，pnpm/依赖缓存生效；将 CLI 的 hvigor/hvigor-ohos-plugin 从 junction 改为实际副本后，`hvigorw.bat` 标准入口成功完成最终构建（先前一度直接用 `.toolchain/.../hvigor/bin` 下的引擎入口，也成功）。完整经过保存在 [docs/BUILD_REPORT.md](<docs/BUILD_REPORT.md>) 与 `docs/build-attempt-*.log`。

工作区另提供 [tools/run-hvigor.ps1](<tools/run-hvigor.ps1>)（辅助调用 bundled hvigor 引擎）：

```powershell
powershell.exe -NoProfile -ExecutionPolicy Bypass -File tools\run-hvigor.ps1 -Task assembleHap -BuildMode release -LogFile docs\local-build.log
```

### 9.3 在 DevEco Studio 中打开、同步、构建

1. 安装可用的 DevEco Studio（版本以支持 HarmonyOS NEXT API 12 及以上为准；本机实际用 Command Line Tools 6.0.1 / API 21 验证）。启动后确认已安装 HarmonyOS SDK；本工程 `compatibleSdkVersion: "5.0.0(12)"`，没有 API 21 SDK 时可在 Project Structure/SDK Manager 使用已安装的更高 SDK 并由 DevEco 重新同步 `compileSdkVersion`。
2. `File > Open...` 选择 `D:\work\ebookreader`（不要打开 `entry` 子目录）；等待 `Sync Now`/同步完成。无第三方 ohpm 依赖；如 IDE 要求可执行 `ohpm install`。不要复制 `.toolchain`/`entry/build`/`dist` 到新工程。
3. 选择 `entry` 模块、`default` 产品；菜单名称随 DevEco 版本略有差异，通常为 `Build > Build Hap(s)/APP(s) > Build Hap(s)`。未配置签名时得到 `entry/build/default/outputs/default/entry-default-unsigned.hap`。
4. 如用命令行：把 `command-line-tools\bin`（或 DevEco 自带 hvigor 工具）加入 PATH，设置 `DEVECO_SDK_HOME`，然后执行与 9.2 相同的 `hvigorw.bat assembleHap --mode module -p product=default -p module=entry@default -p buildMode=release --no-daemon`。命令以实际工具版本的 `hvigorw --help` 为准。

### 9.4 签名、侧载、小白调试助手

- **自动签名**：DevEco Studio 登录华为开发者账号；`File > Project Structure > Project > Signing Configs`（不同版本菜单可能是 `Build > Generate Key and CSR`/`Signing Configs`），勾选自动签名（Automatically generate signature），让 DevEco 本地生成/管理密钥与证书，然后按 9.3 重新构建。签名产物通常为 `entry-default-signed.hap`。
- **手动签名**：由用户在本地生成/提供 `.p12`、`.cer`、`.p7b`（Profile）以及密钥别名/口令，在 Signing Configs 中添加，或配置 `signingConfigs` 指向本地材料。**不要**把私钥/口令提交到仓库；**本交付未包含、也未伪造任何签名材料**。`build-profile.json5` 中签名配置为空，所以最终 HAP 一定是未签名。
- **hdc 安装（仅适用于已签名 HAP）**：

```powershell
hdc list targets
hdc install "D:\work\ebookreader\entry\build\default\outputs\default\entry-default-signed.hap"
```

  若 `hdc` 不在 PATH，使用 SDK `toolchains` 目录中的 `hdc.exe`。未签名 HAP 直接 `hdc install` 不会成功，本交付没有声称其可直接侧载。
- **小白调试助手（非本机安装、未实测）**：登录华为账号 → 设备开启开发者选项/USB 或无线调试并连接 → 在工具中选择/拖入未签名 HAP → 使用工具提供的“自动签名”步骤 → 签名成功后安装。不同版本界面文字不同，以其当前版本菜单为准；签名材料仍由华为账号/本地工具生成，我未提供或伪造证书。

## 10. 已知限制与风险（务必阅读）

1. **未签名/未真机验证**：最终 HAP 为未签名构建结果；未在模拟器/真机上安装验证。设备侧交互需用户签名后验收。
2. **PDF、OCR、TTS、系统分享、直接保存相册未接入**：全部在 UI/README 中显式提示，不声称支持；`PDF 未实现/需系统能力`。扫描版 PDF 不支持 OCR。CBR/DJVU 不支持。
3. **TTS 按钮为禁用能力提示**：点击“朗读”只提示“TTS 未接入…已禁用”，没有调用 Core Speech Kit。
4. **弹注数据是解析时异步预取**，点击时即时从内存显示，不再发网络/磁盘请求；没有做解析失败后的异步重试队列，但定位失败降级与返回原位置路径存在。MOBI/AZW3 的 `filepos` 弹注是启发式基础支持，不保证所有文件。
5. **MOBI/AZW3**：仅非 DRM、PalmDOC 未压缩/标准压缩；HUFF/CDIC、加密、KF8 双格式复杂排版不支持；基本章节由 HTML 标题或正则识别；图片与注释链接是基础尽力。纯 PalmDOC（无 MOBI 头）也被拒绝。
6. **RTF/DOCX/ODT**：基础文本/标题/部分表格/图片/脚注；复杂样式、嵌套表格、文本框、批注、修订、公式、SmartArt/图表等不保证或忽略；RTF 非覆盖单字节代码页为近似。 
7. **分页/分栏是估算版式**：按字号/行距/视口/页边距估算每页容量，以完整块为分页单位，超长段落在页内滚动；不是逐字形排版引擎。双栏只在 `twoColumn` 且视口宽 ≥640vp 生效。翻页动画使用 `animateTo` 做透明度/位移过渡；系统 API 标记为 deprecated 但可编译工作。
8. **TXT 自动检测限制**：无 BOM 的 UTF-16 中文/日文或短文本可能被误判，请在转换/导入界面选择手动源编码；PDF 之外的 HTML 外链/远程图片不会联网加载。HTML/Markdown 相对图片需和附件在同一批多选导入，或使用 data URI；不支持目录级递归导入。
9. **注释/链接解析是静态字节/XML 级**：不执行 EPUB/HTML JS、CSS；复杂固定版式、音频、视频、加密字体不支持。epub `encryption.xml` 只放行字体混淆算法，其他加密按 DRM 拒绝。
10. **批注渲染**：选区范围精确到原文纯文本字符区间；高亮/下划线通过 Span 分段样式显示。若通过导入备份得到越界/不匹配的区间会被忽略或按文本截断，不保证显示任意外部备份的异常区间。批注导出的是整书用户备份 JSON，不是单独批注 schema。
11. **拆分边界**：所有节点吸附到规范化内容块边界；不能在段落内部按任意字符精确切分。页码按 600 字符/页估算并吸附；书签/批注/阅读位置按块映射。节点列表“上移/下移”只影响显示顺序及同位置节点命名优先级，执行仍按文档位置；关闭“保留章节标题”会移除标题块。空区间/没有启用节点时产生明确报告。
12. **图像**：未实现捏合缩放（提供按钮缩放与拖动）；保存相册/分享/OCR 未接入；复制图片只提供文本信息/路径；不承诺对 SVG/WMF/EMF/DIB 图片进行光栅渲染或保存；EPUB 的 SVG 图片有可能无法在设备 Image 中显示（未实测）。
13. **存储/性能**：文本文件上限 64 MB；归档输入上限约 512 MB、解压后总量/文件数有安全检查；大文件读取分块并让出 UI，但复杂 DOM/编码转换仍可能在内存中占用较多；超出安全上限会明确报 `File too large`/`Too many files`。归档解压在系统 zlib 调用期间不可立即中断，只在调用前后检查取消令牌。
14. **API deprecation**：构建出现 239 条警告（主要 `router`/`promptAction`/`animateTo` 等）并不影响此次 API 21 编译成功；未来 SDK 升级可能需要迁移到 Navigation/UIContext 等新 API。
15. **无 CSP/权限**：应用未申请任何权限；调用系统 Picker 的保存/选择无需额外权限。用户必须通过 Picker 授权的路径才能写入用户目录。
16. **ruby 注音渲染限制**：含 `<ruby>` 的块用 Flex token（ruby 小字在上、基础文字在下）渲染，以保证注音显示在基础文字上方；这些块不支持 Text 长按选区/高亮下划线批注（其他无 ruby 的正文块不受影响）。ruby 注音不进入全文搜索/选区文本；TXT 转换自 v1.0.6 起以全角括号插入（如 `幻想杀手（Imagine Breaker）`）。复杂/嵌套 ruby 样式和多组注音会做简化合并。

## 11. 构建证据与可复现材料

- [docs/final-build.log](<docs/final-build.log>) — 最终清理后全量构建日志（实际命令、SDK 6.0.1、hvigor 6.21.1、exit 0、`BUILD SUCCESSFUL`）。
- [docs/BUILD_REPORT.md](<docs/BUILD_REPORT.md>) — 构建环境探测、障碍、实际命令、原始/最终产物路径、大小、哈希、签名状态与日志摘要。
- [docs/VERIFICATION.md](<docs/VERIFICATION.md>) — 自动化测试、HAP 核验、未验证项/已知风险。
- [docs/HAP_VERIFY.json](<docs/HAP_VERIFY.json>) — 机器可读核验详情（32/32 通过）。
- [docs/ICON_REPORT.json](<docs/ICON_REPORT.json>)、[docs/ENCODING_TABLES_REPORT.json](<docs/ENCODING_TABLES_REPORT.json>) — 图标与编码表来源/哈希。

最终可侧载文件的工作区路径：

```
D:\work\ebookreader\dist\ebookreader-entry-default-unsigned.hap
```

原始产物保留在：

```
D:\work\ebookreader\entry\build\default\outputs\default\entry-default-unsigned.hap
```

两个文件字节一致，SHA-256 均为 `b9605353264e8469c3fc43d2a331ed8b0f0b5fef5609eed6b6356524628c2659`。
