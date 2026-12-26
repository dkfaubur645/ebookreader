# 验证报告 — みゃー姉电子书阅读器

验证日期：2026-12-19 ～ 2026-12-20；最终 HAP SHA-256：`92d46266dcb7ee65bef55dc6a5703326a32a7e7ce9a264d156a58737e199d65c`。

## 1. 自动化测试总表

| 测试 | 对象 | 结果 |
|---|---|---|
| `node tests\test-encoding.cjs` | **实际** `EncodingCodec.ets`，转译后加载生成的 rawfile 映射表 | **98/98 通过** |
| `node tests\test-core.cjs` | **实际** `TextRenderer.ets`、`TxtConverter.ets`、`SplitDocumentModel/Planner/NodeGenerator/NodeManager.ets` | **13/13 通过** |
| `node tests\test-parsers.cjs` | **实际** `XmlDom.ets`、`buildTxtDocument`、`buildMarkdownDocument`、`buildHtmlDocument`、`buildFb2Document` | **9/9 通过** |
| `node tests\test-fileservice.cjs` | **实际** `FileService.ets`、`ArchiveService.ets` + HarmonyOS `accessSync`/`zlib` 语义 mock | **22/22 通过** |
| `node tests\test-reader-pagination.cjs` | **实际** `ReaderPagination.ets` + 用户 EPUB 的真实 ArkTS 解析结果 + Reader 修复接线检查 | **16/16 通过** |
| `node tests\test-image-actions.cjs` | Reader/ImageActionSheet/ImageViewer 长按与动作接线源码守卫（相册/分享真实回调、OCR 仍不可用） | **9/9 通过** |
| `node tests\test-epub-images.cjs` | 用户“读前必看”EPUB + 实际 `EpubParser`/`ResourceHelper` 图片、ruby 提取 | **EPUB_IMAGE_PARSE_PASS** |
| `node tests\test-ui-options.cjs` | ConversionCenter/SplitDocument 选项、Settings/ReaderSettingsPanel 动态按钮、节点启用即时保存与间距源码守卫 | **11/11 通过** |
| `node tests\test-manual-book.cjs` | 内置《食用指北》rawfile + 实际 `EpubParser`/`ManualBook` 种子函数 + 版本一致性/seed 源码断言 | **31/31 通过** |
| `node tests\test-annotation-colors.cjs` | NotePopup live-index 刷新 + AnnotationStyle 纯函数 + 批注颜色保存/渲染/改色接线守卫 | **7/7 通过** |
| `node tests\test-folders-export.cjs` | AppService 文件夹数据操作 + FolderUtil + 导出命名/来源 + UserData folders/group + UI 接线 | **10/10 通过** |
| `node tests\test-image-album-share.cjs` | 实际 `ImageOutputService` + `ImageOutputUtil`（stub 相册/分享/file kit）：确认弹窗参数、授权 URI 复制、取消/错误、ShareKit 记录 | **6/6 通过** |
| `python tools\verify_hap.py` | 最终 HAP、原始构建产物、源 manifest/字符串/图标/页面资源 | **32/32 通过** |
| 最终 hvigor 干净全量构建 | ArkTS 编译→资源→打包 | `BUILD SUCCESSFUL`，exit 0，0 个 ArkTS error，239 条 warning |

说明：测试不是伪造的静态正则断言。测试脚本为纯 ArkTS `.ets` 模块注册 Node 的 require hook，使用下载的 hvigor 内置 TypeScript 编译器把真实源文件转译为 CommonJS 后执行；仅对 `@kit.*` 与文件 I/O 等设备侧依赖做最小桩。`tests/encoding-vectors.json` 的期望编码字节独立由 Python 标准库 codecs 生成（欧元单字节别名按项目 CP936 规则单列）。

### 1.1 编码断言覆盖

- 6 组代表性文本 × UTF-8 / GBK / GB18030 / UTF-16LE / UTF-16BE 的严格解码与编码往返，包括中文、日文假名、CJK 扩展字符、2,149 个 GB18030 额外双字节字符示例 `ǹ`、emoji `😀`、极罕用字 `𠀀` 等。
- 自动检测：UTF-8、GBK、GB18030（含四字节）、BOM UTF-16LE/BE、UTF-16 ASCII 的 NUL 启发式（本测试发现并修复了“UTF-16 ASCII 被误判为 UTF-8”）。
- BOM：UTF-8 with BOM 强制前缀、UTF-16LE/BE BOM 可选、LE 无 BOM。
- GBK 不可编码字符策略：`A😀B𠀀C€D` 的替换 `?`、跳过、报错中止（`EncodingError`）；CP936 欧元 `0x80` 单字节（本测试发现并修复了它被写成 `00 80` 的问题）。
- 严格模式非法 UTF-8/GBK/GB18030（不完整或非法序列）必须抛出 `EncodingError`。
- 结果：`{"passed":98,"failed":0}`。

### 1.2 渲染/转换/拆分断言覆盖

- 默认 `（注：正文）` 在原文注号位置**原位替换**；`不包含注释` 移除注号并保留 `这是正文继续正文。`；自定义 `[[注：…]]`；长注释换行缩进 4 空格。
- 未定位注释：保留注号，在该章末尾生成 `【注释】\n[1]（注释定位失败）` 并计数 1。
- 元数据、目录、章节分隔符、图片占位 `【图片：封面】`、无注释时的图片标记保留。
- TXT ruby（v1.0.6）：`renderDocumentText` 在带 ruby 的 span 基础文字后追加全角括号注音，`这是幻想杀手（Imagine Breaker）的力量。世界（World）。`；注音只出现一次，空白被 trim，原生注音/选区文本不含注音。按节点拆分共用 `renderUnits`，同样包含。
- `TxtConverter.convert` 消费结构化 `PlainDocument`，未从 UI 取文。
- 规范化模型偏移连续；章节节点索引与边界正确；混合/仅章节/仅自由三种模式的切分区间连续覆盖且不重叠；所有区间单元总数等于文档单元数。
- 关键词/正则生成边界；节点重命名、备注、启用/禁用、上移/下移、与后一段合并；周期段落规则；按层级禁用章节节点；零节点计划与空文档计划输出显式警告/空区间计数。
- 结果：`{"passed":13}`。

### 1.3 解析器断言覆盖

- 轻量 XML DOM：混合文本/内嵌元素顺序、命名实体/数字实体、属性、void 标签。
- TXT：默认章节正则、序言生成“开篇”、章节标题/段落/目录/字数。
- Markdown：ATX/Setext 标题与嵌套目录、`[^a]` 脚注定义与注号解析、`^[...]` 行内脚注、未定义脚注保留为未解析 NOTE 并产生诊断、`[小节](#小节)` 内部链接解析到目标章节/块。
- HTML：h1 章节、标题元数据、`<aside id="fn1" epub:type="footnote">` 被收为注释且未混入正文、`<a href="#fn1">[1]</a>` 解析成 `NOTE` Span、普通内部锚点链接目标保持。
- HTML ruby（v1.0.4）：`<ruby>幻想杀手<rp>（</rp><rt>Imagine Breaker</rt><rp>）</rp></ruby>` → span `text='幻想杀手'`, `ruby='Imagine Breaker'`；纯文本为“这是幻想杀手的力量。”，不含注音小字/`rp` 括号；`<rb>漢</rb><rb>字</rb><rt>かん</rt><rt>じ</rt>` → `text='漢字'`, `ruby='かん じ'`。`InlineSpan.ruby` 经 `tidyInlineSpans` 保留。
- FB2：书名/作者/lang、嵌套 section 目录、`type="note"` 链接解析为 NOTE、notes body 注释正文、`<binary>` Base64 图片解码到缓存、coverpage 元数据。
- 结果：`{"passed":9}`。

### 1.4 导入文件系统回归（22/22，v1.0.1 修复）

用户反馈在设备上导入总是 `No such file or directory`。真实源码级根因与修正：

1. `@ohos.file.fs.accessSync()` 返回 `boolean`（缺失时返回 `false`，不是 Node 的 throw 语义）。旧 `pathExists` 丢掉了返回值，导致缺失目录被当作存在，`ensureDir` 不创建 `books/`、`assets/`、`cache/books/` 等目录，复制临时文件时即报 ENOENT。现在 `pathExists` 返回 `fs.accessSync(path)` 的实际结果。
2. `zlib.decompressFile` 要求输入文件路径以 `.zip` 结尾。新增 `ArchiveService.extractTo` 的临时 `*.source.zip` 副本并在解压后清理，覆盖 EPUB/FBZ/CBZ/DOCX/ODT 全部 ZIP 系输入。
3. `copyUriToSandbox`/`copyFileToSandbox` 改为显式 fd 分块读写且自动建父目录；导入失败消息加入阶段前缀，便于用户后续反馈定位。

`tests/test-fileservice.cjs` 的 mock 按 HarmonyOS 语义实现 `accessSync`（缺失返回 `false`），执行真实 `FileService.ets` 与 `ArchiveService.ets`，覆盖 19 项：缺失路径判断、多层 ensureDir、Picker URI 复制、2MB 数据原样复制、SHA-256、最终副本、普通读/分块读、嵌套写文件、zlib 收到 `.zip` 名称、临时 zip 清理、递归删除与重复 ensureDir 安全。该测试在修复前会在“缺失路径 pathExists=false/ensureDir creates books dir”即失败。

### 1.5 阅读页显示范围/翻页回归（16/16，v1.0.2 布局 + v1.0.3 提交 + v1.0.4 分支渲染修复）

v1.0.2 安装了布局/滚动重置修改后，用户反馈“翻页功能依旧异常，问题同前”。进一步检查发现 v1.0.2 仍有**翻页提交路径的旧设计缺陷**：`@State turning` 门控未移除；`turnToPage` 的动画分支把 `pageIndex = safe` 放到 `animateTo` + `setTimeout(145)` 之后。若 `animateTo` 抛错或动画回调未执行，页面不会切换，且 `turning` 可能一直为 true，让后续所有点击直接早退；即使无动画，页面内容也只是经 `currentPage()` 方法间接依赖 pageIndex、ForEach 复用旧键。现已彻底重写：

1. 删除 `turning` 状态与 `nextPage/prevPage` 的早退判断；`turnToPage` 同步提交：`pageIndex = safe` → `syncVisibleBlocks()` → `pageRenderKey++` → `resetScrollToTop()` → `persistProgress()`，之后才尝试淡入/滑动 `animateTo` 并以 try/catch 兜底，动画失败不影响翻页。
2. 新增 `@State visibleBlocks: PagedBlock[]`，每次 pageIndex 变化赋值为 `this.pages[this.pageIndex]`，`currentPage()` 直接返回该状态数组；页面 `ForEach` 键改为 `${pageRenderKey}_${chapterIndex}_${blockIndex}`，每次翻页/重排都重建整套子节点，避免 ArkUI 复用旧页视图。
3. `tests/test-reader-pagination.cjs` 当次新增检查：`turnToPage` 中 `pageIndex = safe` 必须出现在首个 `animateTo` 前、函数体内不含 `setTimeout`、Reader 不含 `turning`、存在 `visibleBlocks` 赋值与 `pageRenderKey` 键。

**v1.0.4 关键修复（本次，真正的 ArkUI 渲染根因）**：v1.0.3 后用户反馈三种动画下仍异常，并给出一张含 ruby 的测试页截图。检查编译中间产物 `entry/build/.../pages/Reader.ts` 发现：`readingContent` 的 `If` 分支内 `this.pageColumn(this.currentColumns()[0])` 把数组**按值传给 @Builder**；`pageColumn(blocks)` 的 `ForEach` 更新回调捕获的是 `blocks` 参数。状态 `pageIndex/visibleBlocks` 变化会使外层 `If` 重新求值，但分支编号（单栏/双栏/空页）通常不变，ArkUI **不会重新执行不变的 If 分支生成函数**，因此 `forEachUpdateFunction` 一直使用旧页数组快照（编译产物证实原代码为 `forEachUpdateFunction(elmtId, blocks, …)`）。这解释“页码/进度与保存可能已变、正文却像没翻页，退出重进重建后才正常”和三种动画均无效。

v1.0.4 把 `pageColumn` 签名改为 `pageColumn(columnIndex: number)`，在它的 `ForEach` 参数中直接写 `this.currentColumns()[columnIndex]`；再次检查编译产物，已变为 `forEachUpdateFunction(elmtId, this.currentColumns()[columnIndex], …)`，即 `ForEach` 自身在更新闭包里读取响应式页数组，能够依赖 `visibleBlocks/pageIndex/settings/viewWidth` 并在翻页时获取新数组。`visibleBlocks`、`pageRenderKey`、同步提交与去 `turning` 门控保留。Reader 回归现为 **16/16 通过**（新增：`pageColumn` 不接收数组、ForEach 必须读取 `currentColumns()[columnIndex]`、ruby 分支存在）。这是源码/编译产物级验证，真机最终效果仍需复装 **v1.0.4** 复测。

以下是 v1.0.2 已做的布局/滚动/分页修复（保留在 v1.0.3 中）。原先观察到的阅读页大片留白另有三处确定原因：

1. **`Scroll` 默认居中**：ArkUI `Scroll` 的子内容高度小于视口时默认垂直居中（官方社区文档/常见问题也描述此行为）。短页因此显示在屏幕中间。阅读 `Scroll` 现在 `.align(Alignment.TopStart)`。
2. **翻页未重置 Scroll 偏移**：复用同一 Scroll 节点时旧滚动偏移会保留，新页若从旧偏移开始显示，就会出现“页码已变但看不到新页/像没翻页”的现象。现在 `PageScroller` 绑定 `Scroll(this.pageScroller)`，在 `rebuildPages`、`setPageImmediate`、`turnToPage` 提交、阅读区尺寸变化时执行 `scrollEdge(Edge.Top)`（含布局后两次重试，未绑定 Scroller 时 try/catch）。
3. **分页容量估算过小**：旧 `paginateChapter` 用 `viewHeight - 300`（把完整窗口高度减去固定 300vp），并按每段 `ceil(len/charsPerLine)+1` 行计算；实际 `readingContent` Scroll 高度比它多约 100vp、段落附加高度不到一行。现在 `readingContent` Scroll 的 `onAreaChange` 把**实际阅读区宽高**回传 `onReadingAreaChange`，重新分页并保留当前块锚点；`ReaderPagination.blockEstimateHeight` 按字号/行高/页边距/标题字号/段落 padding+margin/图片高度估算，双栏按列宽计算并在宽屏减半页数。新纯模块为 `entry/src/main/ets/reader/ReaderPagination.ets`（便于 Node 测试直接执行）。
4. **底部菜单横向截断**：原横向 Scroll 在 360vp 宽度下只能看到“转 TX…”的一部分。现改用自适应换行 Flex：手机每行 4 项共两行、≥600vp 时每行 8 项；因此阅读区域高度变小也会通过 `onAreaChange` 自动重新分页。

**用户 EPUB 真实验证**（`tests/repro-epub.cjs`）：读取用户提供的 `[(S2_01)] Xin Yue Mou Mo Fa De - Lian Chi He Ma.epub`（在 `.toolchain/fixtures/` 的只读验证副本，SHA-256 `b64618b6…`；不进交付归档），使用**实际** `EpubParser.ets` 在 Node 中预解压后解析（图片提取 ResourceHelper 用桩，所以 imageCount=0；不执行设备 zlib）。结果 18 章、4,414 块、11 条注释；第一章（index 5，400 块、14,130 字）用**实际** `ReaderPagination.ets`、默认设置 19 字号/1.7 行距/22 边距计算：

- 阅读区 360×610（约 360×800 手机）：**78 页**（旧算法同条件 **113 页**，页面数减少 31%），所有 0–399 块按顺序恰好覆盖一次；
- 阅读区 360×470（更矮屏/按钮换行）：106 页；393×680：63 页；437×720：56 页；
- 78 页中仅 4 个非末尾页低于估算容量 65%（旧算法同章节约 113 页且短页远多于此）；这是完整块分页下长段落开始前留白的上限约束。块整体不会被拆到两页，单个超长段落可在本页 Scroll 内阅读，此时翻页会回到新页顶部。

`tests/test-reader-pagination.cjs` 还断言：大视口页数更少、索引完整覆盖、双栏、字号增大高度增加，以及 Reader.ets 的 `.align(Alignment.TopStart)`、`Scroll(this.pageScroller)`、`scrollEdge(Edge.Top)`、`onReadingAreaChange`、Flex 换行、同步提交 visibleBlocks/pageRenderKey、ForEach 动态读取 currentColumns、ruby 分支等接线存在。这些是纯逻辑/源码级断言；真机上的实际点击翻页、动画回调、Scroll.onAreaChange、ruby 视觉与菜单换行仍需复装 v1.0.4 验证。

### 1.6 Ruby 注音解析与渲染（v1.0.4）

- 用户截图“测试内容：注音”中“幻想杀手”后的“Imagine Breaker”应为小字注音显示在基础文字上方；旧 `HtmlExtractor` 把 `<rt>` 当普通内联文本收集，所以横排成“幻想杀手Imagine Breaker”。
- `InlineSpan` 新增可选 `ruby?: string`（不加入可选文本 `text`，因此选区/搜索/默认纯文本只包含基础文字）。`HtmlExtractor.collectRuby` 处理 `<ruby>`：`<rt>/<rtc>` 作为注音，`<rp>` 忽略，`<rb>`/其他子节点文本作为基础文字；连续 `<rt>` 无新 base 时合并到上一个 ruby；`tidyInlineSpans` 保留 ruby。HTML/EPUB XHTML 共用 `HtmlExtractor`，故 EPUB 同样生效。
- ArkUI 当前 SDK `Text/Span` 不含 ruby API（在 SDK component d.ts 搜索确认）。Reader 新增 `@Builder rubyTextBlock`：对含 ruby 的 block，用 `Flex(wrap)` token 流排版；ruby token 为 `Column(Text(ruby, fontSize=max(10,round(fontSize*0.56))), Text(base))`，`ItemAlign.End` 使同排普通文字与基础文字底对齐。保留标题字号、文本对齐/首行缩进/列表符号、分段换行、链接/脚注点击；`blockEstimateHeight` 对含 ruby 块额外加一行小字高度，避免分页溢出。
- 测试：`tests/test-parsers.cjs` 新增 HTML ruby 用例（现 **9/9 通过**），验证注音/括号不混入正文，并验证多 rt 合并（`漢字` / `かん じ`）；`tests/test-reader-pagination.cjs` 新增 Reader 源码接线断言（现 **16/16 通过**）。真机上的 ruby Flex 排版、行高/断行视觉有待用户复测；当前无真机。
- 已知 ruby 限制：含 ruby 的块改用 Flex token 流，不支持 Text 原生选区菜单/高亮下划线批注；ruby 注音不参与全文搜索/选区文本；**v1.0.6 起 TXT 转换会在基础文字后以全角括号插入注音**（见 1.9）；非常复杂的 ruby 嵌套/多组混排会做简化配对。

### 1.7 HAP 断言覆盖（32/32）

详见 `docs/HAP_VERIFY.json`。摘要：

- 原/终字节一致、大小 > 0、zip 完整、存在非空 `ets/modules.abc`；
- manifest 的 bundleName=`com.example.ebookreader`、module=`entry`、label/icon 引用、minAPI=12、targetAPI≥12、release 非 debug、无请求权限；
- 源 `AppScope/app.json5`、AppScope/entry string.json、module.json5 身份一致且 `app_name=みゃー姉`；
- `resources.index` 含 UTF-8 应用名与 `app_name`；
- HAP 内 app_icon 为正方形 PNG（SDK 优化到 512×512，来自 1024 附件的像素派生验证），startIcon 为源 1024 图；
- 5 个编码 rawfile 均在 HAP 中、六个页面均在 `main_pages.json`、无签名条目。

### 1.8 图片长按与图片操作（v1.0.5）

用户反馈“图片长按后操作仍未实现”，并给出新书 [读前必看 EPUB](<D:/e-book/Wei Zhi/[(S0_00)] Du Qian Bi Kan (55)/[(S0_00)] Du Qian Bi Kan - Wei Zhi.epub>)，其 SHA-256 `dffb5c65afbcc4b7eeefd2262d8e0b8e8c0f469c876e1b6afd18f76acd97b638`、420,117 字节。检查结果：

1. **图片解析本身可用**：用 Python 预解压到 `.toolchain/fixtures/duqian-cache/extracted`，由 Node 执行**实际** `EpubParser.ets` 和实际 `ResourceHelper.ets`（FileService 用 Node 文件系统模拟，Base64Helper/fileIo 桩）。结果：3 章（封面章、信息章、译注章）、`doc.images` 共 **3** 个（`S0_00-Cover.jpg` image/jpeg、`S0_00-01.png` image/png、`S0_00-02.jpg` image/jpeg）；3 个文件在提取缓存中实际存在；3 个 `BlockKind.IMAGE` 块的 `imageId` 均能在 `doc.images` 中查到（因此 `findImagePath`/`openImageSheetForBlock` 可按 id 找到）；同时验证 `幻想杀手=Imagine Breaker`、`妹妹=Soror` 两处 ruby 保留。测试 [tests/test-epub-images.cjs](<tests/test-epub-images.cjs>) 输出 `EPUB_IMAGE_PARSE_PASS`。此前 repro 脚本的 Windows 假路径 `/D:/...` 导致的失败已在测试 mock 中规范化，不是设备代码问题。
2. **长按触发根因**：`Reader.imageBlock` 原用 `.gesture(LongPressGesture().onAction(...))`，编译产物为 `Gesture.create(GesturePriority.Low)`。Image 有内置的长按/拖拽系统手势，且在 Scroll 内还面临 Scroll 的 Pan 手势竞争，低优先级自定义长按不能稳定触发。v1.0.5 改为 `.draggable(false)` + `.parallelGesture(LongPressGesture({ repeat: false, duration: 450 }).onAction(...))`，让自定义长按与系统手势并行识别；同时把图片下方说明文字（或 alt + “长按图片操作”）作为点击备用入口，点击也打开同一菜单。
3. **菜单动作分发**：`ImageActionSheet` 不再把 `() => void` 回调作为 `menuRow` @Builder 的参数转发，改为显式 `actionId` 0–6 + `handleAction(actionId)` switch 调用 `this.onSave/onView/onCopyInfo/onCopyName/onUnavailable`。菜单改为 Scroll + `constraintSize({ maxHeight: '92%' })`，避免矮窗口时部分操作落到屏幕外。截图中的可用操作保持：保存到文件、查看大图、复制图片信息/路径、复制图片地址/文件名；并保留相册/分享/OCR 不可用的明确提示。
4. **保存链测试**：`FileService.saveExistingFileWithPicker` 用 mock 的 `DocumentViewPicker.save` 返回目标 URI，验证实际按 fd 分块复制；原图 2MB+37 字节的随机负载在目标文件字节一致，`DocumentSaveOptions.newFileNames` 收到建议文件名。`tests/test-fileservice.cjs` 现 **22/22 通过**（原先 19 项 + 3 项保存动作断言）。
5. **源码接线守卫**：新增 [tests/test-image-actions.cjs](<tests/test-image-actions.cjs>) **9/9 通过**：Image `.draggable(false)`、长按使用 `parallelGesture` 且回调 `openImageSheetForBlock`、说明文字 onClick 入口、菜单 7 个动作编号及全部 on* 调用、无 action 闭包参数、Scroll 限高、Reader 构造 ImageActionSheet 时传全部回调、保存/查看/复制 handler 调用真实服务、ImageViewer 缩放/适应/Pan/关闭按钮存在。`tests/test-image-actions.cjs` 是源码/编译级；真机手势是否被系统保留、系统保存选择器/剪贴板/Viewer 的实际交互仍无真机验证。
6. **仍不可用的能力**：相册保存（提示“当前系统不支持直接保存到相册，可保存到文件”）、系统分享（“当前版本未接入系统分享。”）、OCR（“当前版本未接入系统 OCR 文字识别。”）未接入，未伪造成功；本轮不声称这些系统能力已实现。

### 1.9 选项 UI 响应式、溢出与 TXT 注音（v1.0.6）

用户截图显示转换中心与拆分页里，点击编码/注释括号等选项后实际选项值已变化，但选中按钮颜色未变；同时若干按钮（如 `GB18030`、`自定义括号`）横向出界。根因与 Reader 类似，属于 **ArkUI @Builder 参数按值快照 + 不变 ForEach/If 生成函数不重跑**：

- `ConversionCenter.choiceButton(label, selected, action)`、`switchRow(label, isOn, onChange)` 接收已求值的 `selected`/`isOn`/标签/闭包；`SplitDocument.smallChoice`、`switchRow` 相同；`Settings.smallButton` 与 `ReaderSettingsPanel.compactButton` 的动态标签（字体/对齐/翻页动画）同样被快照。
- v1.0.6 的改法：选择 Builder 只接收稳定标识 `group/value`（或 `kind`），`choiceSelected/switchValue/switchHint`、`splitChoiceSelected/splitSwitchValue/splitSwitchHint` 在 Button/Toggle/Text 自己的 `observeComponentCreation2` 回调内部读 live @State；`readerCycleLabel/readerCycleButton`、`cycleLabel/cycleCompactButton` 在 Button observer 内计算字体/对齐/动画标签。这样状态改变时组件 observer 会重新执行并更新颜色/文字/prop，不再依赖外层 ForEach 生成器是否重跑。编译中间产物已验证 `Button.fontColor(this.choiceSelected(group, value) ? ...)` 位于 observer 回调内。
- 覆盖范围：ConversionCenter 输出/源编码、换行、不可编码策略、注释括号、拆分模式、冲突策略、所有 Toggle 与 BOM 提示；SplitDocument 同组拆分选项、保留标题开关、章节层级选择（group 7）；Settings 与 ReaderSettingsPanel 动态 cycle 标签。主题预设原本直接在 Button 内读 state，检查编译产物确认依赖正确；Index 选择勾选、节点选择等原本直接读 state，未发现同类错误。
- 溢出：移除所有 `ScrollDirection.Horizontal`。ConversionCenter 的编码/策略/注释样式/模式/冲突按钮行，SplitDocument 的选项/11 个自由节点创建方式/节点编辑操作，Settings 与 ReaderSettingsPanel 的按钮行，Index 分组筛选，BookDetailSheet 操作行都改为 `Flex({ wrap: FlexWrap.Wrap })`。按可用宽度自动换行，不再把最右选项截出屏幕。索引相关按钮也加了下边距。
- 新增 [tests/test-ui-options.cjs](<tests/test-ui-options.cjs>)（v1.0.6 时 9 项，v1.0.7 增至 11 项）：断言 Builder 定义/调用不再传 `selected`/`isOn`/闭包结果、状态读取在 builder 内、动态按钮使用 cycle builder、5 个页面不得再出现横向 Scroll 且必须使用 wrap Flex；v1.0.7 新增节点启用即时保存与主题底部间距断言。
- TXT 注音：`TextRenderer.renderBlockText` 在非 NOTE span 的 `span.text` 后追加 ``（${span.ruby.trim()}）``；例如 `幻想杀手（Imagine Breaker）`。`test-core.cjs` 新增对应断言，现 **13/13 通过**；TXT 转换与按节点拆分 TXT 共用 `renderUnits` 均生效。目录仍用基础标题，注音不参与全文搜索/选区。 
- 本机无真机，选项 UI 实际点击后的颜色变化、换行布局和 TXT 输出实际文件仍需安装 **v1.0.6** 后复测。

### 1.10 节点启用即时生效与主题行间距（v1.0.7）

- 用户截图显示节点编辑区“启用节点”开关已变蓝，但上方列表仍是 ○/已禁用、启用计数未变。检查源码确认：`Toggle.onChange` 原来只改 `this.editEnabled`（编辑表单临时值），实际节点 `enabled` 仅在 `saveNodeEdits()` 点击“保存修改”时写入，因此改开关本身并不修改节点配置（无实际效果）。
- v1.0.7 新增 `toggleEditEnabled(value)`：OnChange 时立即 `SplitNodeManager.updateNode(this.config, selectedNodeId, editTitle, editNote, value)` 并 `await this.commit(next)`。`commit → applyConfig → this.nodes = this.config.nodes`，ForEach key 含 `node.enabled` 会更换节点行 key、`enabledCount()`/节点状态文字/启用点数立即刷新，并由 `AppService.saveSplitConfig` 持久化；成功 Toast“已启用/已禁用该节点，立即生效”。程序化同步（选择其他节点）有 `selected.enabled === value` 守卫避免误保存；保存失败时回退 `editEnabled` 并 Toast 报错。标题/备注仍需“保存修改”，编辑区加了明确说明。
- “主题与背景”行间距：Settings 与 ReaderSettingsPanel 的两组预设主题按钮、阅读设置面板“自定义颜色”按钮增加 bottom 10 外边距；保留 v1.0.6 的 wrap Flex 与实时选中态。
- 测试更新：[tests/test-ui-options.cjs](<tests/test-ui-options.cjs>) 现 **11/11 通过**，新增断言：Toggle onChange 调 `toggleEditEnabled`、方法内部调用 `SplitNodeManager.updateNode(...enabled)` 并 `await this.commit(next)`、Toast 含“立即生效”、编辑区说明存在、主题按钮 margin 含 bottom 10。其余测试（core 13、parser 9、fileservice 22、reader 16、image-actions 9、encoding 98、verify_hap 32/32）均保持通过，详见上表。
- 无真机，节点开关点击后的列表实时刷新、保存结果和行间距视觉仍需安装 v1.0.7 复测。

### 1.11 内置《食用指北》手册（v1.1.0 引入；当前 v1.2.0 更新见 1.13）

- 生成文件：`entry/src/main/resources/rawfile/manual_shizhi_zhibei.epub`，307,659 字节，SHA-256 `8eb5e5f78cb7a4c2e070faa551889dc9a234003cd26a3cb869c26bb2b4d429aa`；生成器 `tools/make_manual_epub.py`，报告 `docs/MANUAL_EPUB_REPORT.json`。EPUB 自包含：17 个 zip 条目（mimetype、container、OPF、nav.xhtml、toc.ncx、CSS、封面 JPEG、图标演示 PNG、cover.xhtml + ch01–ch08）。
- **实际 EpubParser 验证**（`tests/test-manual-book.cjs`，25/25 通过）：书名“食用指北”，作者“みゃー姉电子书阅读器项目”，语言 zh-CN；9 章 = 封面 + 8 个内容章，章标题依次为 开始之前 / 阅读与导航 / 注音、弹注与批注 / 图片、长按与查看 / 转 TXT 与选项说明 / 按节点拆分与选项说明 / 格式支持、数据管理与限制 / 更新日志；146 个内容块；最后章为更新日志并含 v1.1.0、v1.0.7、v1.0.6、v1.0.5、v1.0.4、v1.0.3、v1.0.2、v1.0.1、v1.0.0。
- **弹注**：3 个 note 及 3 个 NOTE span 全部解析，noteId 均匹配；note 正文分别以“1. 这是第一条弹注… / 2. 第二条弹注… / 3. 第三条弹注…”开头。**ruby**：3 个 span 含 `幻想杀手=Imagine Breaker`、`妹妹=Soror`、`読書=どくしょ`，ruby 读音不在基础文本中。**图片**：cover.jpg (image/jpeg) 与 icon-demo.png (image/png) 均存在，2 个图片块按 imageId 可查找，metadata.coverPath 存在。**TOC**：8 个顶层章节项（含嵌套 h2 导航）。**主题覆盖**：36 个手册关键词全部出现（包括输出编码/源编码/输出 BOM/换行符/不可编码处理/元数据/目录/注释/图片标记/注释括号/章节分隔符/拆分模式/命名模板/冲突策略/各类节点生成方式/ruby/图片操作/相册/OCR/TTS）。
- **预置批注与书签**：`ManualBook.ets` 按纯文本锚点定位 `高亮由《食用指北》预置`（HIGHLIGHT）、`下划线由《食用指北》预置`（UNDERLINE）、`笔记由《食用指北》预置`（NOTE，附备注），偏移分别用 `plainBlockText(...).slice(start,end) === selectedText` 验证（本次实测起点 6、终点 17/18/17）；2 个书签指向“转 TXT 与选项说明”“更新日志”章节标题（blockIndex 0）。三类批注与两类书签全通过。
- **种子逻辑**：AppService.init 在 `ready=true` 后 `await seedManualBook()`；第一次检查 `prefs.getSync('manual_book_seed_v110','')==='1'`，否则读 rawfile → 写 staging → 哈希得到 bookId → 复制 finalPath → EpubParser → copyCoverToPersistent → 构造 Book（tags ['内置','使用指南']）→ 加入 data.books → 仅当对应 annotation/bookmark ID 不存在时补入 → persist → putSync flag + flush。若相同 bookId 已存在则复用并跳过复制，不重复入架；删除后因 flag 保持为 1 不再自动补。失败 catch 写入 initWarning（“内置《食用指北》加载失败：…”），不阻塞启动。
- **HAP**：`tools/verify_hap.py` 新增 `has_manual_epub_rawfile`、`manual_epub_matches_source_and_report`、版本检查三项（v1.1.0 时名为 `version_is_1_1_0`；v1.1.1 起更新为 `version_is_1_1_1` 并断言 1.1.1/1000101）；HAP 内 14 条目（新增手册 rawfile），最终核验 **32/32 通过**。
- 真机首次启动的种子耗时、入架后封面显示、点击弹注、预置批注高亮/下划线/笔记、2 个书签和图片长按仍需安装 v1.1.0 复测。若在设备上执行失败，可查看设置页的 initWarning。

### 1.12 弹注“下一条”刷新与批注颜色（v1.1.1）

- **弹注下一条根因**：`NotePopup.panel(note)` 接收按值的 `NoteItem` 参数，`index` 改变不重跑不变的 `If` 分支生成函数，标题/正文仍为旧 note；只有直读 `this.index` 的 `1/3` 行会刷新。v1.1.1 改为无参 `panel()`，在 Text observer 中调用 `currentNote()`（读取 `this.index`、`this.notes` 并钳制边界）；编译产物确认 `Text.create(this.currentNote().title)` 和 `.body`。测试断言禁止 `private panel(note: NoteItem)` 与 `this.panel(this.noteAt(`，要求 `this.currentNote().title/.body` 与 `this.panel()` 存在。上一条/下一条按钮与 `notePopupIndex` 的 min/max 更新原有逻辑保留。
- **颜色模型与调色板**：`Annotation.color?: string` 新增；`common/AnnotationStyle.ets` 定义 6 色（玫红 #A96068、杏橙 #E9A15C、明黄 #DDBD4A、草绿 #6DBB87、湖蓝 #6CAEDB、淡紫 #AD8BD8）及 `isAnnotationColor`、`annotationColor`、`annotationBackground`。纯函数测试确认 6 色均合法唯一、小写规范为大写、旧批注无 color 回退 #A96068、非法颜色回退、背景为 #44AARRGGBB、示例 `#6CAEDB`→`#446CAEDB`。
- **编辑层**：`Reader` 增加 `@State annColor`，批注编辑层在类型按钮下展示六色色点+名称，点击设置 annColor；保存 `Annotation` 时写入 color；新默认 #A96068。颜色按钮在 `annotationEditor` 的 ForEach 中直接读 state（已编译通过）。
- **精确渲染**：`RenderSpanPiece` 增加 highlightColor/underlineColor；`buildRenderPieces` 对相交批注读取 `annotationColor`，下划线用原色、高亮用 `annotationBackground`；Span `.textBackgroundStyle` 用 highlightColor，TEXT 分支 `.decoration.color` 用 underlineColor；ForEach key 加入两色确保改色后组件重建。图片块的 annotationBg 也采用首个非下划线批注的颜色透明度背景。
- **改色 UI 与持久化**：`AnnotationPanel` 增加 `onRecolor` 回调、每条卡片颜色圆点/淡色摘录、六色色点（选中的色点用粗边框）；点击调用 `AppService.updateAnnotationColor(annotationId, color)` 统一大写校验后改内存并 persist；Reader 的 `recolorAnnotation` 重新拉取列表并 Toast“已更改批注颜色”。`AnnotationPanel` ForEach key 加入 annotation.color，保证色点/背景刷新。颜色随备份 JSON 的 annotations 原样导出导入，旧备份无 color 仍可读。
- **预置样例**：`ManualBook` 的 3 条种子批注增加明黄/湖蓝/淡紫，仅影响新安装/未 seed 的安装；已 seed 过的旧预置批注保持无颜色（默认玫红），可在批注卡片色点改色。v1.1.1 当时未改手册 rawfile；v1.2.0 已更新手册并补记，见 1.13。
- **测试**：[tests/test-annotation-colors.cjs](<tests/test-annotation-colors.cjs>) **7/7 通过**；全量 10 套自动化测试均通过，HAP verify **32/32**；clean build 0 ArkTS error。无真机，弹注切换后的正文实际显示与颜色视觉效果待安装 v1.1.1 复测。

### 1.13 文件夹分组、导出书本与手册 v1.2.0

- **直接逻辑测试**（[tests/test-folders-export.cjs](<tests/test-folders-export.cjs>)，10/10 通过）：用 TypeScript 转译真实 `FolderUtil.ets`、`AppService.ets`、`UserDataService.ets`（FileService/picker stub），在 AppService 原型实例上运行。
  - `normalizeFolderName('  轻   小说  ') = '轻 小说'`，空白→空串，超长截到 36；`folderNameExists` 匹配大小写/空白变体；`UNFILED_FILTER='@__unfiled__'`。
  - `createFolder` 创建并返回规范化名称，`getFolders()` 返回副本（修改副本不影响数据），空名/重名抛错。
  - `moveBooksToFolder(['b1','b3','missing'], target)` 返回 2 并改两本 group，重复移入返回 0，`''` 移回未分类，未知目标抛“目标文件夹不存在”。
  - `updateBookMeta('b2','  新 分类  ', tags)` 自动建新文件夹并规范 tags；`renameFolder('文学','经典 文学')` 同时更新 folders、成员 group、当前筛选，冲突/不存在抛错；`deleteFolder` 后 folders 移除、成员 group 归空、筛选清空、books 数量不变、其他文件夹不变。
  - `setGroupFilter` 保留未分类哨兵、按大小写规范化到已有文件夹、无效值回退全部。
  - 导出：stubbed `saveExistingFileWithPicker` 收到源路径 `/sandbox/books/b1/source.epub` 和 `第一本.epub`，返回所选 URI；PDF 源建议名 `第二本.pdf`；不存在书籍/源文件分别抛出明确错误。真实保存选择器/分块 fd 复制本身已由 test-fileservice（22/22）覆盖。
  - `buildUserDataExport` 输出 `folders` 和每本 `books[i].group`，`isUserDataExport` 对无 folders/group 的旧备份对象仍为 true。
  - 源码断言 Index 含新建/重命名/删除/移动/导出调用和 overlay、BookDetailSheet 含文件夹 chip/输入/保存与导出按钮、AppService 含 folders 规范化接线。
- **手册 v1.2.0**（`tests/test-manual-book.cjs`，27/27 通过）：rawfile 307,659 字节，SHA-256 `8eb5e5f78cb7a4c2e070faa551889dc9a234003cd26a3cb869c26bb2b4d429aa`，18 个 zip 条目；实际解析 **10 章 = 封面 + 9 章，169 个内容块，9 个顶层 TOC 项**；章标题最后两个为“文件夹分组与导出书本”“更新日志”。3 个 note/3 NOTE span、3 ruby、2 图、2 书签、3 条范围精确种子批注（示例色 3 种不同）仍通过。更新日志含 v1.2.0、v1.1.1、v1.1.0 … v1.0.0；新增要求词（文件夹、新建文件夹、重命名、删除文件夹、未分类、移动到文件夹、新建文件夹并移动、导出书本、批量导出、原始书籍文件、批注颜色、湖蓝等）全部命中；新 ch08 有 nested h2 导航。
- **种子原地刷新**：`MANUAL_SEED_KEY='manual_book_seed_v120'` 未设置时，优先按 `bundle:manual_shizhi_zhibei.epub` 找旧手册；若旧 seed 键为 1 且书已不存在（用户删除）则只写新键不补书。旧手册存在则保持其 bookId/进度/文件夹，覆盖 source 文件、清 cache 重解析、更新元数据并重定位 3 个种子批注（保留有效用户颜色，否则补示例色）与 2 个种子书签，最后持久化。新安装走新 bookId `b + hash[0..20]` 原创建路径。源码断言覆盖 legacy key、legacy-deleted 分支、`book.contentHash = hash`、`existing.bookId = bookId` 等。
- **构建**：clean build exit 0，`BUILD SUCCESSFUL in 25 s 282 ms`（墙钟约 30.8s），0 ArkTS error，239 条 warning；HAP 2,650,869 字节，SHA-256 `92d46266dcb7ee65bef55dc6a5703326a32a7e7ce9a264d156a58737e199d65c`，manifest versionName=1.2.0 / versionCode=1000200；14 个条目（手册 rawfile 替换更新）；verify 32/32（version 检查更新为 `version_is_1_2_0`）。
- **真机待复测**：新建/重命名弹层输入与键盘、管理/移动弹层滚动和按钮布局、多选移动与详情 chip 的视觉即时更新、系统保存选择器逐本批量导出/取消/失败路径、旧安装升级后的手册原地刷新、旧用户批注/书签保留。

### 1.14 图片保存到相册、系统分享与手册版本同步（v1.3.0）

- **SDK/权限核对**：本机 SDK `@ohos.file.photoAccessHelper.d.ts` 的 `getPhotoAccessHelper(context)` 为 `@since 12`；`showAssetsCreationDialog(srcFileUris, photoCreationConfigs)` 为 `@since 12`，声明上无 `@permission`。`PhotoCreationConfig` 支持 `title?`、`fileNameExtension`、`photoType`、`subtype?`。相比之下 `createAsset`/`MediaAssetChangeRequest.createImageAssetRequest` 需 `WRITE_IMAGEVIDEO`，`createAssetWithShortTermPermission` 需 `SHORT_TERM_WRITE_IMAGEVIDEO`；SDK 权限表二者均为 user_grant + system_basic，普通应用不走。工程 `entry/src/main/module.json5` 仍未声明任何权限。ShareKit 的 `systemShare.SharedData`、`ShareController.show(context, options)` 在 HMS SDK `@hms.collaboration.systemShare.d.ts` 中均为 `@since 4.1.0(11)`，`selectionMode`/`previewMode` 可用，SDK 声明未要求普通应用声明额外权限。
- **相册实现**（`common/ImageOutputUtil.ets` + `services/ImageOutputService.ets` + Reader/ImageActionSheet）：
  - `saveImageToAlbum()` 先验证源文件存在、扩展名在白名单 jpg/jpeg/png/gif/webp/bmp/heic/heif；扩展名来源优先 fileName，其次本地路径；`title` 用 safeFileName+stripExtension；`photoCreationConfigs=[{title:'封面', fileNameExtension:'jpg', photoType:IMAGE}]`。
  - 调 `showAssetsCreationDialog([uriForPath(sourcePath)], configs)`（`uriForPath` 为现有 `fileUri.getUriFromPath`）。返回空数组/空首项 → false（取消），不执行任何写入；有授权 URI → `fs.openSync(dest, WRITE_ONLY)`，源以 READ_ONLY 打开，1MB 缓冲循环 read/write 并按块 `await sleep(0)`，finally 关闭文件；成功 true。
  - 错误分支：源缺失“图片文件不存在”，不支持扩展名“当前图片格式不支持保存到相册，请使用‘保存图片到文件’”，弹窗异常包裹为“无法打开相册保存确认：…”，目标写入异常“写入相册失败：…”。
  - Reader `saveSelectedImageToAlbum()`：防重入 `imageActionBusy`、点击后关闭图片菜单、按结果 Toast“已保存到相册”或“已取消保存到相册”，finally 清 busy；ImageActionSheet 的 actionId 4 已从 `onUnavailable` 改为 `onSaveToAlbum()`，菜单去掉“（不可用）”。
- **分享实现**：`shareImageWithSystem()` 用 `systemShare.SharedData({utd, uri: uriForPath(sourcePath), title: safeFileName(...), description?: alt截断180})`，再 `new systemShare.ShareController(data).show(context, {selectionMode:SINGLE, previewMode:DETAIL})`。UTD 映射见 `ImageOutputUtil.shareUtdForImage`：jpg/jpeg=general.jpeg、png=general.png、gif=general.gif、bmp=com.microsoft.bmp、tif/tiff=general.tiff、ico=com.microsoft.ico，其余 general.image（如 webp/svg）。Reader `shareSelectedImage()` 同样防重入、关菜单、finally 复位；ImageActionSheet actionId 5 改调 `onShare()`。能力说明中只有“系统面板已打开”，不把选择目标应用的结果当作成功；OCR actionId 6 仍 `onUnavailable('当前版本未接入系统 OCR 文字识别。')`。Settings 的未接入清单移除“系统分享与直接保存相册”。
- **测试（[tests/test-image-album-share.cjs](<tests/test-image-album-share.cjs>)，6/6 通过）**：用真实转译 `ImageOutputService` + stub `@kit.MediaLibraryKit/@kit.ShareKit/@kit.CoreFileKit` 与 FileService：① 扩展名/UTD helper 含精确类型与 general.image 回退；② 相册确认参数 context、file URI、config（title='封面'、ext='jpg'、photoType=1）正确；③ 授权 URI 以 WRITE_ONLY 打开，sourceBytes（含 250–255 字节）完整写入后返回 true；④ 空结果取消不 open/write；⑤ SVG/缺源/弹窗异常/目标写入异常分别报指定错误；⑥ 分享 record 的 UTD/URI/title/description 及 SINGLE=0/DETAIL=1，webp general.image 且无 description，缺源报错；⑦ 源码断言只用 showAssetsCreationDialog、不出现受限 createAsset 路径、无 requestPermissions/WRITE_IMAGEVIDEO，菜单/Reader/Settings 接线正确。
- **手册 v1.3.0 / 版本同步**：rawfile 307,659 字节，SHA-256 `8eb5e5f78cb7a4c2e070faa551889dc9a234003cd26a3cb869c26bb2b4d429aa`，仍为 18 个 zip 条目；解析 **10 章、174 块、9 个 TOC 项、3 弹注、3 ruby、2 图**。ch04 增加相册/分享实现方式与效果说明，保留 OCR 不可用；ch07 限制更新；ch09 更新日志当前 v1.3.0 条目并保留旧版本。`tests/test-manual-book.cjs` **31/31 通过**，新增 4 项：`MANUAL_BOOK_VERSION === AppScope.versionName === report.manual_version`；手册正文“当前手册版本：1.3.0。”与当前更新日志标题一致；Settings 关于文字同版；`LEGACY_MANUAL_SEED_KEYS` 含 v110/v120。版本号 1.3.0 / versionCode 1000300。
- **手册升级**：`MANUAL_SEED_KEY='manual_book_seed_v130'`，旧键数组（v110、v120）任意为 1 视为老安装；旧书存在则原地刷新（保留 bookId、进度、文件夹等，seed ID 重定位），旧键有但书被用户删除则不复活，新安装走新 bookId 创建。`tests/test-manual-book.cjs` 的源码断言检查旧键数组与刷新分支。
- **全量测试/构建**：12 套 Node 测试全部通过（环境 98、核心 13、解析 9、文件 22、分页 16、图片动作 9、UI 选项 11、EPUB 图片 PASS、手册 31、批注颜色 7、文件夹/导出 10、相册/分享 6）；HAP verify **32/32**（检查键 `version_is_1_3_0`）。clean build exit 0、`BUILD SUCCESSFUL in 25 s 282 ms`（墙钟 28.2s）、0 ArkTS error、239 条 warning；HAP 2,650,869 字节，SHA-256 `92d46266dcb7ee65bef55dc6a5703326a32a7e7ce9a264d156a58737e199d65c`，manifest 1.3.0 / versionCode 1000300。
- **未做真机实测**：系统相册确认弹窗、写入真实相册结果、取消/拒绝/格式拒绝、ShareKit 面板/目标应用、UTD 匹配与 URI 跨应用读取均需在真机安装 v1.3.0 复测；本机只验证了 SDK 合同、调用参数、stub 下字节写入与服务接线。

## 2. 构建/编译验证

- 最终干净全量命令：官方 `.toolchain\command-line-tools\bin\hvigorw.bat assembleHap --mode module -p product=default -p module=entry@default -p buildMode=release --no-daemon`，exit 0，`BUILD SUCCESSFUL`。详见 `docs/BUILD_REPORT.md` 与 `docs/final-build.log`。
- ArkTS 编译器处理了全部 `.ets` UI/服务/解析器/转换器/拆分器源码；早期 11 个编译错误已逐项修复，最终 `ArkTS:ERROR` 计数 0。239 条 warning 是 deprecated API 或 SDK throw 标注/未混淆提醒，不是失败。
- 多次迭代中实际验证了：早期配置 schema、缺少 API 参数、命名冲突、throw 类型等均被编译器检出并修复；最终 HAP 由这次 clean build 真实生成，非复制旧文件/非手工 ZIP。

## 3. 未在本机执行的项目（必须如实看待）

本机没有 HarmonyOS 真机/模拟器，`hdc` 也无目标设备；因此以下属于“**已编译、未设备侧实测**”：

1. DocumentViewPicker 多选/保存的实际选择器界面、URI 读写与回调取消行为。
2. 系统 `zlib.decompressFile` 对 EPUB/FBZ/CBZ/DOCX/ODT 的真实解压（包括 Windows 生产环境与设备路径差异）。
3. preferences 读写/flush、系统剪贴板文本写入、TTS 不可用提示、系统 Tray/软键盘行为。
4. 阅读器 Text 的 `bindSelectionMenu` / `onTextSelectionChange` 与列宽/字号变化的真实交互；Span `textBackgroundStyle`/`decoration` 的设备渲染。
5. 真实 PDF/EPUB/… 样本的端到端导入、TOC 点击、弹注打开/切换/返回原位置、图片长按、保存图片到用户目录、全屏查看缩放拖动。
6. 大数据下的实际耗时/内存、横竖屏切换、平板双栏布局、快速翻页动画、取消令牌实际响应延迟。
7. 真机上的 ArkUI 布局效果（本机只能确认编译；没有启动 Previewer/模拟器做视觉验收）。
8. 签名、`hdc install`、小白调试助手自动签名/安装流程（本机没有签名材料、没有登录华为账号）。

这些项目的代码路径均存在且通过编译，静态/纯函数逻辑有自动化用例；但不能把编译/单测通过当成真机 UI 验收通过。README 的“已知限制”与“未在本机执行”部分已同步说明。

## 4. 功能验收对照（按当前可证实的程度）

| 验收点 | 状态 | 说明 |
|---|---|---|
| 真实 HAP、文件名含 ebookreader、大小/哈希 | 已验证 | 2,650,869 字节；SHA-256 如首行；见 `HAP_VERIFY.json` |
| 未签名且未声称可直接侧载 | 已验证 | manifest 无签名条目，日志 `No signingConfig`；README 明确签名/小白步骤 |
| 显示名 みゃー姉、bundle、模块、图标引用 | 已验证 | 源 JSON + 编译 `resources.index` + manifest 均核验 |
| 使用附件图标、非占位 | 已验证 | 图标源哈希 `b364aa87…`，HAP 图标与 1024 源下采样像素差 0.8648/255；见 `ICON_REPORT.json` |
| ArkTS/资源/打包编译 | 已验证 | 最终干净构建 exit 0；0 error |
| “导入总是 No such file or directory”修复 | 根因已修并回归测试；待设备复测 | 实际 FileService/ArchiveService 22/22；自 1.0.1 起修复，当前包为 1.0.6。设备侧 Picker/zlib 调用需用户重装新包复测 |
| 书架/导入/Picker、分组标签、多选删除、缓存清理 | 已编译，未真机 | 导入目录创建/复制/哈希/zlib 后缀/复制回读有实际模块单测；内容哈希去重与 AppService 流程代码仍待设备复测 |
| “显示范围过小、点下一页无反应、退出重进才跳页”修复 | v1.0.4 找到 ArkUI 分支按值传参根因并修复；**仍待设备复测** | 实际 ReaderPagination 16/16；用户 EPUB 首章 113→78 页（360×610）；编译中间产物已证实 ForEach 读取 `this.currentColumns()[columnIndex]`；顶部对齐、Scroller 重置、真实视口 onAreaChange、菜单换行、同步提交 + visibleBlocks/pageRenderKey 保留 |
| “ruby 注音应显示在基础文字上方”修复 | 解析已测试、渲染编译通过；待设备复测 | HTML ruby 测试 9/9；`ruby` 字段与 `<ruby>/<rt>/<rp>/<rb>` 解析；专用 Flex token 渲染小字 ruby 在上、基础文字在下；含 ruby 块暂不支持选区批注（已注明） |
| 阅读器/主题/分页/目录/搜索/统计/设置持久化 | 已编译，未真机 | 纯逻辑/渲染器与解析器有单测；Preferences/UI 交互未设备实测 |
| 批注选区、高亮/下划线/笔记、导出导入 | 已编译，未真机 | Text 选区菜单代码；Span 精确分段渲染；备份 JSON 代码；无真机手势测试 |
| 弹注优先、多注释切换、失败降级返回 | 已编译；解析/内联有单测 | HTML/MD/FB2 脚注解析有实际单测；Reader 弹层 UI 未真机 |
| 转换 TXT、所有编码、注释内联、批量取消/重试 | 核心逻辑已验证；UI 未真机 | 编码 98、渲染/拆分 13 项；批量队列代码编译 |
| 转换/拆分/设置选项点击后 UI 选中态不变 | v1.0.6 按同一个 ArkUI 部分更新根因修复；待设备复测 | 选择 Builder 只接收 group/value，选中色/Toggle/动态标签在组件 observer 内读 live state；test-ui-options 11/11；编译产物已验证状态读取位置 |
| 选项按钮横向出界、被截断 | v1.0.6 改 wrap Flex；待设备复测 | 已移除全部 ScrollDirection.Horizontal；ConversionCenter/SplitDocument/Settings/ReaderSettingsPanel/Index/BookDetailSheet 的按钮组自动换行 |
| TXT 转换包含 ruby 注音括号 | 实际 TextRenderer 测试通过 | `幻想杀手（Imagine Breaker）`、`世界（World）` 注入位置正确；test-core 13/13；拆分 TXT 共用 renderUnits 同样包含 |
| 拆分节点“启用节点”开关无实际效果/UI 不变 | v1.0.7 已改 Toggle 即时保存并刷新列表；待设备复测 | `toggleEditEnabled` 立即 `updateNode` + `commit`，列表 key 含 enabled、enabledCount 同步；test-ui-options 11/11 |
| 主题与背景选项行间距过小 | v1.0.7 已加 bottom 10 间距；待设备复测 | Settings 与 ReaderSettingsPanel 主题按钮 margin right 8/bottom 10，自定义颜色按钮同 |
| 初始书架默认《食用指北》EPUB，v1.3.0 更新（相册/分享/图片章节/更新日志） | 实际解析/种子刷新逻辑/HAP 内容已核验；旧安装原地刷新和真机首次启动待复测 | 307,659 字节 rawfile；10 章/174 块、3 条真实弹注、3 个 ruby、2 张图、3 条预置批注（3 示例色）、2 个书签、最后更新日志含 1.3.0；test-manual-book 31/31、verify_hap 32/32；手册版本=应用版本=1.3.0 |
| 文件夹分组：新建/重命名/删除、单本加入、批量移动、未分类（v1.2.0） | AppService 逻辑直接测试 + UI 接线源码守卫通过；待设备确认弹层与键盘体验 | FolderUtil 规范化/重名；create/rename/delete/moveBooksToFolder 全过；Index 筛选行/管理弹层/移动弹层/新建编辑弹层；BookDetailSheet chips+新名自动建夹；test-folders-export 10/10 |
| 导出书本到设备（单本/多选批量）（v1.2.0） | 导出命名/源路径/缺失报错直接测试；真实系统保存对话框待设备复测 | AppService.exportBookToDevice→saveExistingFileWithPicker；详情页导出按钮；Index 多选导出、逐本进度层、取消/失败汇总；test-folders-export 10/10、test-fileservice 22/22 |
| 弹注“下一条”只变序号、正文不换（v1.1.1） | 根因已修 + 源码/编译产物验证；待设备复测 | NotePopup `panel()` 无参、`currentNote()` 在 Text observer 内读 live index；test-annotation-colors 7/7 |
| 批注颜色选择与随时改色（v1.1.1） | 纯函数/渲染接线/持久化测试通过；待设备复测 | 6 色 palette + `Annotation.color`；编辑层选色保存、卡片色点改色、AppService 持久化；高亮 ARGB 背景/下划线原色，旧批注 fallback 玫红 |
| 拆分节点/自由节点/预览/执行/报告 | 核心逻辑已验证；UI 未真机 | 12 项覆盖模型/生成/管理/规划；设备文件写出/预览弹窗未真机 |
| 图片长按菜单各项（v1.0.5 起；v1.3.0 相册/分享可用） | 解析/动作链已测试；**长按手势与系统弹窗/分享面板待设备复测** | 新 EPUB 实解析出 3 图/3 图片块；Image 改 draggable(false)+parallelGesture 长按、说明文字点击备用；ActionSheet 显式动作分发/可滚动；保存 helper 22/22；image-actions 9/9；album-share 6/6；OCR 仍明确提示不可用 |
| 图片保存到相册（v1.3.0） | 真实 ImageOutputService + stub 系统 kit 已测；**真实相册弹窗/落库待设备复测** | `showAssetsCreationDialog` 参数/沙箱 file URI/白名单/授权 URI 分块写入/取消/错误分支；无受限权限声明；test-image-album-share 6/6 |
| 图片系统分享（v1.3.0） | 真实 ImageOutputService + stub ShareKit 已测；**真实分享面板/目标应用/UTD 匹配待设备复测** | SharedData(uri/utd/title/description)+ShareController SINGLE/DETAIL；精确 UTD 映射与 general.image 回退；test-image-album-share 6/6 |
| 不支持能力明确标记 | 已验证于源码/README | PDF、OCR、TTS、CBR/DJVU 不虚构 |
| 真机最终验收 | **未完成** | 缺模拟器/真机、签名材料与华为账号环境；见第 3 节 |

## 5. 已知测试/实现差距

- EPUB 已用用户提供的 6,079,385 字节真实文件执行 ArkTS `EpubParser`（Node 预解压 + ResourceHelper 图片桩），验证了 18 章/4,414 块/11 注释与分页；其设备 zlib 解压/图片路径仍未真机验证。CBZ、MOBI/AZW3、RTF、DOCX、ODT 的实际解析器仅有编译验证，没有在本机用真实文件执行。HTML/Markdown/TXT/FB2 的实际构建逻辑有单测。建议拿到真机后用多样本回归，特别是 ZIP 解压路径、加密检测、RTF 控制字边界与 MOBI `filepos` 启发式。
- 解析器、转换、拆分的“端到端数据流”在 Node 测试中被分段验证（各自实际模块 + 桩），没有在 HarmonyOS 运行时整体串起来；存在设备 API 语义差异的风险。
- README 中的“核心完整”表示按本项目范围实现并编译通过的解析/渲染范围，不等于通过外部 EPUBCheck/格式一致性认证或所有现实文件兼容。
- 格式支持矩阵与转换/拆分/图片能力矩阵均已写入 README 与 `docs/DELIVERY_PLAN.md`；计划文档是开工基线，实际文件名/添加文件以 `docs/DIRECTORY_TREE.md` 为准。
