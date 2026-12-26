# 构建报告 — みゃー姉电子书阅读器

构建/核验日期：2026-12-19 ～ 2026-12-20（Asia/Shanghai）

## 1. 最终结果

| 项目 | 值 |
|---|---|
| 结果 | **真实 hvigor 构建成功** |
| 最终全量构建命令 | `hvigorw.bat assembleHap --mode module -p product=default -p module=entry@default -p buildMode=release --no-daemon`（环境变量见下） |
| 退出码 | `0` |
| hvigor 总结 | `BUILD SUCCESSFUL in 25 s 282 ms`（v1.3.0 清理后全量，实际墙钟约 28.2 s） |
| ArkTS 编译 | `Finished :entry:default@CompileArkTS... after 13 s 30 ms`；0 error，239 条 warning |
| 打包 | `Finished :entry:default@PackageHap... after 637 ms`；`PackingCheck` 完成 |
| SignHap | `WARN: No signingConfig found for product default`，随后跳过，产物为未签名 |
| 原始构建产物 | `entry\build\default\outputs\default\entry-default-unsigned.hap` |
| 原始产物大小 | `2,650,869` 字节 |
| 原始产物 SHA-256 | `92d46266dcb7ee65bef55dc6a5703326a32a7e7ce9a264d156a58737e199d65c` |
| 最终交付文件 | `dist\ebookreader-entry-default-unsigned.hap` |
| 最终文件大小 | `2,650,869` 字节 |
| 最终 SHA-256 | `92d46266dcb7ee65bef55dc6a5703326a32a7e7ce9a264d156a58737e199d65c` |
| 原/终字节一致 | 是（`Get-FileHash` 与 `tools/verify_hap.py` 双重确认） |
| 签名状态 | **unsigned / 未签名** |
| 最终日志 | `docs\final-build.log` |

> **v1.3.0 功能构建**：新增 `common/ImageOutputUtil.ets`、`services/ImageOutputService.ets` 与 `tests/test-image-album-share.cjs`。图片菜单接入保存到相册（`photoAccessHelper.showAssetsCreationDialog` 系统确认 → 授权 URI 分块写字节；不声明受限相册权限）与系统分享（ShareKit `SharedData`/`ShareController.show`，按扩展名 UTD）；Reader 防重入并处理取消/错误；Settings 能力说明同步。内置《食用指北》改为 1.3.0（10 章/174 块；ch04 相册/分享、ch09 当前更新日志），seed 改 v130、旧键数组兼容 v110/v120；新增版本一致性测试确保手册版本始终等于项目版本。版本升至 `1.3.0`（`versionCode=1000300`）。本报告上表为构建后的最终 clean build。
>
> **历史 v1.2.0 功能构建**：新增文件夹分组（AppData.folders、FolderUtil、AppService 新建/重命名/删除/批量移动、Index 管理/新建/移动弹层与筛选行、BookDetailSheet 文件夹 chips）、导出书本（AppService.exportBookToDevice→系统保存选择器；详情单本、多选逐本进度/取消/失败汇总）；内置《食用指北》更新为 v1.2.0（10 章/169 块/新增文件夹与导出章节/批注颜色补记/v1.1.1–v1.2.0 更新日志），seed 改为 v120 并原地刷新旧手册。日志见 `docs/final-build-1.2.0.log`。
>
> **历史 v1.1.1 修复构建**：`NotePopup.panel(note)` 按值传 NoteItem 导致“下一条”只变序号、标题/正文不刷新；改为无参 `panel()` 在 Text observer 中读 `currentNote()`。`Annotation` 新增可选 `color` 与 `common/AnnotationStyle.ets` 六色调色板，Reader 编辑层选色并保存、卡片色点即时改色、AppService.updateAnnotationColor 持久化、按颜色精确渲染高亮/下划线。日志见 `docs/final-build-1.1.1.log`。
>
> **历史 v1.1.0 功能构建**：新增随包内置 EPUB《食用指北》（`resources/rawfile/manual_shizhi_zhibei.epub`，303,582 字节，SHA-256 `42683139…`）；`AppService.init` 通过 `seedManualBook()` 首次启动/升级后自动导入并加入 3 条预置批注、2 个预置书签。日志见 `docs/final-build-1.1.0.log`。
>
> **历史 v1.0.7 修复构建**：节点编辑区“启用节点”开关原来仅修改 `editEnabled` 临时值，实际写入 `node.enabled` 发生在保存修改；v1.0.7 新增 `toggleEditEnabled`，OnChange 立即 `SplitNodeManager.updateNode(...)` + `commit(next)`；Settings/ReaderSettingsPanel 主题按钮加 bottom 10 外边距。日志见 `docs/final-build-1.0.7.log`。
>
> **历史 v1.0.6 修复构建**：选项选择 Builder 改为稳定 group/value，Button/Toggle observer 内读实时状态；修复 Settings/ReaderSettingsPanel 动态标签；全应用横向 Scroll 改 wrap Flex；TextRenderer 在 ruby span 后追加全角括号注音。日志见 `docs/final-build-1.0.6.log`。
>
> **历史 v1.0.5 修复构建**：Image 图片长按改用 draggable(false)+parallelGesture、说明文字点击备用入口、ImageActionSheet 显式 actionId 分发与可滚动限高；新 EPUB 实际解析出 3 图/3 图片块；保存 helper 纳入 FileService 测试（22/22）。日志见 `docs/final-build-1.0.5.log`。
>
> **历史 v1.0.4 修复构建**：`pageColumn(blocks)` 的 @Builder 数组参数在不变 If 分支保持旧页快照；改为 `pageColumn(columnIndex)` + `ForEach(this.currentColumns()[columnIndex])`，并新增 `InlineSpan.ruby`、HTML ruby 解析与 Flex token 注音渲染。日志保留为 `docs/final-build-1.0.4.log`。
>
> **历史 v1.0.3 修复构建**：移除 `turning` 门控与动画/定时器前置依赖，`turnToPage` 同步提交 `pageIndex`；新增 `@State visibleBlocks` 与 `pageRenderKey`；保留顶部对齐、滚动重置、真实视口分页与菜单换行。日志保留为 `docs/final-build-1.0.3.log`。
>
> **历史 v1.0.2 修复构建**：修复 `Scroll` 默认居中、翻页未重置滚动偏移与保守分页容量；新增 `ReaderPagination` 纯模块、显式 `Scroller` 页首重置、底部菜单换行。日志保留为 `docs/final-build-1.0.2.log`。
>
> **历史 v1.0.1 修复构建**：修复导入总是报 `No such file or directory`（`FileService.pathExists` 忽略 `accessSync` 返回的 boolean、zlib 要求 `.zip` 后缀、显式 fd 分块复制、失败阶段标注）；旧构建日志保留为 `docs/final-build-1.0.1.log`。

## 2. 环境探测与工具链获取

初始探测（2026-12-19）：

- 工作区 `D:\work\ebookreader` 最初只有 `icon.jpg`，另可读取提示词指定的只读附件对象。
- PATH 中无 `hvigorw`、`hvigor`、`ohpm`、`hdc`、`java`；常见 DevEco Studio/HarmonyOS SDK 安装目录均不存在；注册表未发现 DevEco/HarmonyOS 安装。
- 系统无预置签名材料；`build-profile.json5` 保持 `signingConfigs: []`。

获取的命令行工具（社区镜像，不是伪造的构建器）：

- 来源：[csukuangfj/harmonyos-commandline-tools — Hugging Face](https://huggingface.co/csukuangfj/harmonyos-commandline-tools)，文件 `commandline-tools-windows-x64-6.0.1.251.zip`。
- 归档大小 `2,478,534,869` 字节；下载后实际 SHA-256 为 `fced75a65e23d0fdbb76123a854f83232c361971b027f69befdafd243c2dec32`，与镜像 LFS 元数据一致（`TOOLCHAIN_DOWNLOAD_OK`）。下载脚本在 `tools/download-toolchain.mjs`，解压目录 `.toolchain/command-line-tools/`（被 `.gitignore` 忽略）。
- CLI 版本文件：Command Line Tools(windows-x64) `6.0.1.251`；hvigor `6.21.1`，hvigor-ohos-plugin `6.21.1`，ohpm `6.0.1`，hstack `5.1.0`，codelinter `6.0.240`。
- SDK：`HarmonyOS 6.0.1 Release`，`Ohos_sdk_public 6.0.1.112`（API Version 21 Release）。`sdk/default/sdk-pkg.json` 的 `apiVersion: 21`、`platformVersion: 6.0.1`。
- Command Line Tools 不自带 JBR；使用本机已有的 OpenJDK 11（`D:\Mathematica\SystemFiles\Java\Windows-x86-64\bin\java.exe`）并设置 `JAVA_HOME`。本机最终编译/打包由 CLI 自带 Node `v18.20.1` 执行。换机器时使用任意可用的 JDK 11 即可；Java 不是本应用运行时依赖。

环境问题与处理（均是工具/沙箱环境，不是应用代码）：

1. 工作区 Windows 文件权限最初使 DSH 无法授权写入；运行官方诊断脚本只补当前用户完全控制权并验证，原问题恢复；回滚记录在 `D:\work\ebookreader-acl-repair\`。
2. hvigor 默认写 `C:\Users\...\.hvigor` 被沙箱拒绝；设置 `HVIGOR_USER_HOME` 到工作区 `.toolchain\hvigor-user-home`，并设置工作区 `NPM_CONFIG_CACHE`/`NPM_CONFIG_PREFIX`；pnpm 安装及 hvigor 缓存均落在 `.toolchain`。
3. 沙箱内 hvigor 启动 SDK 资源编译器时 `spawn EPERM`；只对构建命令申请了完全访问以允许 SDK 子进程；实际构建随后可运行。
4. hvigor 的 workspace 中 `@ohos/hvigor`/`@ohos/hvigor-ohos-plugin` 是指向 CLI 目录的 junction（目录联接），标准 wrapper 的 fork 报 ENOENT；将这两项在 `.toolchain\hvigor-user-home\project_caches\<hash>\workspace\node_modules\@ohos` 下替换为真实副本后，官方 `bin\hvigorw.bat` 入口直接执行成功，最终全量构建即通过该官方入口完成。
5. 首次构建暴露项目配置/代码错误并逐项修复：`entry/build-profile.json5` 的 `apiType` 必须为 `stageMode`；首批 11 个 ArkTS 编译错误（闭包窄化、throw 限制、内联对象类型、fileSize 引入路径、ImageViewer 的保留属性名、Search 与内置组件重名）修正后为 0 error。之后 `FileService` 的 `readSync` 偏移语义改为按当前 filePtr 顺序读取，`EncodingCodec` 的 CP936 欧元单字节、NUL 的 UTF-16 检测启发式也在实际模块测试中发现并修正。
6. v1.0.0 首次交付后，设备侧反馈导入失败（`No such file or directory`）：`fileIo.accessSync` 在 HarmonyOS 上返回 boolean，旧 `pathExists` 忽略了 `false`，导致 `ensureDir` 未创建任何目录；修复后进一步发现 `zlib.decompressFile` 要求 `.zip` 后缀，改为临时 `.zip` 副本。两项均有新增的 `tests/test-fileservice.cjs` 回归测试；重新编译和 clean build 后 HAP 变为 v1.0.1。
7. v1.0.1 之后设备侧反馈阅读页显示范围过小、点击下一页无反应、退出重进才跳转：`Scroll` 在子内容不足一屏时默认居中；复用 `Scroll` 时旧滚动偏移未重置；分页容量用“整窗高度−300vp”且每段多算一整行。修复为 `.align(Alignment.TopStart)`、`Scroller.scrollEdge(Edge.Top)` 多处重置、`Scroll.onAreaChange` 实测阅读区 + 高度模型分页。读取用户提供 EPUB 用真实 `EpubParser` 解析并用真实 `ReaderPagination` 计算：其第一章在 360×610 阅读视口下 113→78 页，块覆盖完整。clean build 后 HAP 变为 v1.0.2。
8. v1.0.2 安装后用户反馈翻页仍异常（同前）：其 `turnToPage` 仍受 `turning` 门控，动画分支的 `pageIndex` 赋值位于 `animateTo`/`setTimeout` 之后；若动画抛错或回调未执行，翻页不提交且 `turning` 可能保持 true，后续点击均被拦截。v1.0.3 改为同步提交页码、专用 `@State visibleBlocks`、每次翻页递增 `pageRenderKey` 作为 ForEach 键，动画只在提交后作为可选装饰并 try/catch 兜底。clean build 后 HAP 变为 v1.0.3。
9. v1.0.3 安装后三种动画下翻页仍异常，并反馈 ruby 注音显示为横排。检查编译产物发现按值传入 @Builder 的 `blocks` 数组在 If 分支未重新生成时保持旧页快照，ForEach 自身不依赖 pageIndex/visibleBlocks；v1.0.4 在 ForEach 更新闭包内直接读取 `this.currentColumns()[columnIndex]`，编译产物确认改为动态读取。另为 `InlineSpan` 增加 `ruby`，HtmlExtractor 分离 `<rt>/<rp>/<rb>`，Reader 用 ruby 小字在上、基础文字在下的 Flex token 渲染。clean build 后 HAP 变为 v1.0.4。
10. v1.0.4 之后反馈图片长按操作未实现。用新 EPUB 实际解析成功得到 3 张图片和 3 个图片块；真正问题在 Image 内置长按/拖拽手势抢占 Low 优先级 `.gesture(LongPressGesture)` 以及菜单动作经参数闭包转发/小窗口布局可能溢出。v1.0.5 用 `.draggable(false)` + `.parallelGesture(LongPressGesture)`、说明文字点击入口、动作编号分发、可滚动限高菜单；新增 `tests/test-image-actions.cjs`（9/9）与 `tests/test-epub-images.cjs`（EPUB_IMAGE_PARSE_PASS），并把保存 helper 纳入 `test-fileservice.cjs`（22/22）。clean build 后 HAP 变为 v1.0.5。
11. v1.0.5 之后反馈转换/拆分页选项点击后选中态不变、按钮横向出界、TXT 无 ruby 注音。v1.0.6：ConversionCenter 与 SplitDocument 的选择 Builder 改为稳定 group/value，选中色/Toggle/提示在组件 observer 内读取实时状态；Settings 与 ReaderSettingsPanel 的字体/对齐/动画按钮标签改为 cycle builder 实时计算；编码、注释样式、策略、拆分模式等行改为 wrap Flex，移除所有 ScrollDirection.Horizontal；TextRenderer 在非 NOTE 的 ruby span 后追加全角括号注音（`幻想杀手（Imagine Breaker）`），转换与拆分 TXT 共用。新增 `tests/test-ui-options.cjs`（9/9），`test-core.cjs` 增至 13/13，均通过。clean build 后 HAP 变为 v1.0.6。
12. v1.0.6 之后反馈拆分节点编辑区“启用节点”开关点击后无实际效果/列表不变，主题与背景选项换行后行间距过小。v1.0.7：`Toggle.onChange` 改调 `toggleEditEnabled(value)`，立即用 `SplitNodeManager.updateNode(...editEnabled)` + `commit(next)` 写入节点配置并刷新列表/启用计数；程序化同步有守卫、失败回退。Settings/ReaderSettingsPanel 主题与自定义颜色按钮加 bottom 10 外边距。`tests/test-ui-options.cjs` 扩到 11/11。clean build 后 HAP 变为 v1.0.7。
13. v1.0.7 之后新增内置《食用指北》使用手册（v1.1.0）：新增 `tools/make_manual_epub.py` 生成 307,659 字节的自包含 EPUB（9 章含封面、146 块、3 跳转弹注、3 ruby、2 图、36 个主题词、8 个顶层 TOC 项、最后为更新日志），打包到 rawfile。`AppService.seedManualBook()` 在 init 后以一次性键 seed（读取 rawfile、哈希 bookId、解析、封面、入架、3 条批注+2 个书签、持久化），复用于旧版本升级。新增 `manual/ManualBook.ets` 种子纯函数和 `tests/test-manual-book.cjs`（25/25）；`verify_hap.py` 新增 3 项手册 rawfile/哈希/版本检查（32/32）。版本号 1.1.0 / versionCode 1000100。clean build 后 HAP 变为 v1.1.0。
14. v1.1.0 之后反馈弹注/批注“下一条”只有序号变化、内容不换，并需批注颜色更改。v1.1.1：修复 NotePopup 按值传 NoteItem 的旧快照，在 Text observer 内读 `currentNote()`；`Annotation.color?` + `common/AnnotationStyle.ets` 六色调色板；Reader 编辑层六色选择保存、`buildRenderPieces` 使用 annotationBackground/color、ForEach key 含两色；AnnotationPanel 色点与 onRecolor；AppService.updateAnnotationColor 持久化；ManualBook 预置批注颜色仅新 seed 生效。新增 `tests/test-annotation-colors.cjs` 7/7。clean build 后 HAP 变为 v1.1.1。
15. v1.1.1 之后增加文件夹分组与导出书本，并更新内置手册。v1.2.0：AppData.folders + FolderUtil + AppService 文件夹 API（创建/重命名/删除/移动/未分类筛选/旧 group 迁移）；Index 文件夹筛选行、管理/新建/重命名/移动弹层、多选导出；BookDetailSheet 文件夹 chip 与新名自动建夹、单本导出；AppService.exportBookToDevice 原文件系统保存；UserData 备份包含 folders/group；手册 rawfile 更新到 v1.2.0（307,659 字节，10 章/169 块，新增文件夹与导出章节和 v1.1.1/v1.2.0 更新日志），seed 改 v120 并原地刷新旧手册、保留旧书 id 与其用户数据。新增 tests/test-folders-export.cjs 10/10，test-manual-book 27/27。clean build 后 HAP 变为 v1.2.0。
16. v1.2.0 之后实现图片保存到相册与系统分享并同步手册。v1.3.0：ImageOutputUtil/ImageOutputService（showAssetsCreationDialog→授权 URI 分块写入、ShareKit SharedData/ShareController、扩展名白名单/UTD 映射、错误分支）；ImageActionSheet action 4/5 汇入真实回调和 Reader async 方法（防重入/关闭菜单/Toast）；Settings 未接入清单更新；手册 rawfile 更新到 v1.3.0（307,659 字节，10 章/174 块，ch04 相册/分享、ch09 更新日志），seed v130+旧键数组；test-image-album-share 6/6、test-manual-book 31/31，版本一致性断言纳入测试。clean build 后 HAP 变为 v1.3.0。

## 3. 最终构建实际命令与环境

最终全量构建前已删除 `D:\work\ebookreader\entry\build`，然后执行：

```powershell
$env:DEVECO_SDK_HOME = 'D:\work\ebookreader\.toolchain\command-line-tools\sdk'
$env:HVIGOR_USER_HOME = 'D:\work\ebookreader\.toolchain\hvigor-user-home'
$env:NPM_CONFIG_CACHE = 'D:\work\ebookreader\.toolchain\npm-cache'
$env:npm_config_cache = $env:NPM_CONFIG_CACHE
$env:JAVA_HOME = 'D:\Mathematica\SystemFiles\Java\Windows-x86-64'
$env:PATH = "$env:JAVA_HOME\bin;$env:PATH"
Set-Location 'D:\work\ebookreader'

& '.toolchain\command-line-tools\bin\hvigorw.bat' assembleHap --mode module `
  -p product=default -p module=entry@default -p buildMode=release --no-daemon
```

输出经 `Set-Content -Encoding UTF8` 保存到 `docs\final-build.log`；`$LASTEXITCODE=0`，总计约 28.2 秒。另提供 `tools/run-hvigor.ps1` 作为本地辅助脚本（直接调用同一 hvigor 6.21.1 引擎并自动设置环境）；但上表最终数字来自**官方 hvigorw.bat** 的清理后全量构建。

最终日志关键行（去除 ANSI 颜色后）：

```text
Finished :entry:default@CompileArkTS... after 13 s 30 ms
Finished :entry:default@PackageHap... after 637 ms
WARN: No signingConfig found for product default
Finished :entry:default@SignHap... after 5 ms
Finished :entry:default@assembleHap... after 1 ms
BUILD SUCCESSFUL in 25 s 282 ms
```

警告：239 条 `ArkTS:WARN`，主要是 `showToast` / `router.pushUrl` / `router.getParams` / `router.back` / `animateTo` 的 deprecated 提示，以及部分 SDK 函数的“Function may throw exceptions. Special handling is required.”语法提醒；没有 `ArkTS:ERROR`。另有 hvigor 的“未开启混淆”常规提醒与“No signingConfig”签名跳过提醒。完整文本见 `docs\final-build.log`。

## 4. HAP 核验摘要

`tools/verify_hap.py` 实际运行结果：**PASS 32/32**，详情 `docs/HAP_VERIFY.json`。

- zip 完整性通过（`ZipFile.testzip()` 返回 None）；14 个条目；SHA-256 与最终/原始文件一致；大小 2,650,869。
- 条目：`module.json`、`resources.index`、`resources/base/media/app_icon.png`、`resources/base/media/startIcon.png`、`resources/base/profile/main_pages.json`、5 个 `resources/rawfile/*` 编码表、`ets/modules.abc`、`pack.info`、`pkgContextInfo.json`。
- manifest（`module.json`）实际值：
  - `bundleName = com.example.ebookreader`，`versionName = 1.3.0`，`versionCode = 1000300`，`debug = false`，`buildMode = release`，`vendor = example`
  - `minAPIVersion = 50000012`（API 12），`targetAPIVersion = 60001021`（API 21），`compileSdkVersion = 6.0.1.112`，`apiReleaseType = Release`
  - `module.name = entry`、`type = entry`、`mainElement = EntryAbility`、`deliveryWithInstall = true`、`installationFree = false`、无 `requestPermissions`
  - app/能力 `label = $string:app_name`、`icon = $media:app_icon`，能力 `startWindowIcon = $media:startIcon`；编译后的 `resources.index` 含 UTF-8 `みゃー姉` 与 `app_name` 键
  - `pack.info` 中兼容 API 为 12、目标 API 为 21
- 图标：HAP 含 `resources/base/media/app_icon.png`（restool 优化为 512×512 RGBA PNG，243,945 字节，SHA-256 `5e5b9d15fce13759e3b360d1aff8dfc84937acffe4022b5456df05c4d3d6f8f5`）。与 1024 源图标独立 bicubic 缩到 512 的像素平均绝对差 0.8648/255；`startIcon.png` 在 HAP 内为 1024×1024 源图字节（SHA-256 `8396b6e7…`），证明 HAP 图标来自附件而非默认图或替代图。
- 编码 rawfile 全部存在；`ets/modules.abc` 非空。
- 签名：无 `META-INF/`、`.sig`、`.p7b` 等签名条目；日志明确 `No signingConfig`；状态 **unsigned**。

## 5. 签名状态与安装说明

- 本交付**不包含已签名 HAP**，没有 `.p12/.cer/.p7b` 或私钥；没有伪造签名材料。
- 需在 DevEco Studio 登录华为账号后自动签名，或使用用户本地手动签名材料重新构建后得到 `entry-default-signed.hap`。
- `hdc install` 示例只能用于已签名 HAP；本交付的未签名 HAP 不能直接安装。
- 小白调试助手可对未签名 HAP 做自动签名后安装（本机未安装该工具，未执行实际安装测试；界面以工具当前版本为准）。

## 6. 最终阻塞项

- **无未解决的构建阻塞项**：真实 HAP 已生成并核验。
- **签名/安装阻塞**：缺少用户本地签名材料，未签名包不能直接侧载；未登录华为账号、未使用小白调试助手，也未生成签名 HAP。
- **设备验证阻塞**：本机无 HarmonyOS 真机/模拟器/hdc 目标，未实测 UI 交互、Picker/zlib/preferences 等设备侧行为；见 `docs/VERIFICATION.md`。

## 7. 相关日志

- `docs/final-build.log` — 最终全量构建（官方 `hvigorw.bat`）。
- `docs/build-wrapper-test.log` — 修复缓存后 wrapper 的第一次成功构建。
- `docs/build-attempt-*.log` — 迭代过程（权限/依赖安装/配置校验/ArkTS 编译错误修正等）。早期部分日志为 PowerShell 重定向产生的文本，保留作审计；最终结果以 `final-build.log` 为准。
- `docs/HAP_VERIFY.json` — 最终 HAP 32 项核验的机器可读输出。
