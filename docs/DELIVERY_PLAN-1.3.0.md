# みゃー姉电子书阅读器 — 交付计划与能力矩阵

> 本文件是开工前的计划基线。最终实现、真实构建结果和限制以
> `README.md`、`docs/BUILD_REPORT.md` 与 `docs/VERIFICATION.md` 为准。
> 实现完成后：实际文件树见 `docs/DIRECTORY_TREE.md`（若干计划中的小组件合并进页面/现有组件，例如拆分节点编辑与预览逻辑在 `SplitDocument.ets` 与 `SplitPreviewDialog.ets` 中）；真实构建成功，最终 HAP、哈希、签名状态与测试结果以构建报告和验证报告为准。

## 1. 工程目录树（目标形态）

```text
ebookreader/
├── AppScope/
│   ├── app.json5
│   └── resources/base/
│       ├── element/string.json
│       └── media/app_icon.png
├── entry/
│   ├── build-profile.json5
│   ├── hvigorfile.ts
│   ├── oh-package.json5
│   └── src/main/
│       ├── module.json5
│       ├── ets/
│       │   ├── entryability/EntryAbility.ets
│       │   ├── pages/
│       │   │   ├── Index.ets
│       │   │   ├── Reader.ets
│       │   │   ├── Search.ets
│       │   │   ├── Settings.ets
│       │   │   ├── ConversionCenter.ets
│       │   │   └── SplitDocument.ets
│       │   ├── components/
│       │   │   ├── BookDetailSheet.ets
│       │   │   ├── TocPanel.ets
│       │   │   ├── BookmarkPanel.ets
│       │   │   ├── AnnotationPanel.ets
│       │   │   ├── NotePopup.ets
│       │   │   ├── ReaderSettingsPanel.ets
│       │   │   ├── ImageActionSheet.ets
│       │   │   ├── ImageViewer.ets
│       │   │   └── SplitNodeEditor.ets
│       │   ├── model/
│       │   │   ├── Models.ets
│       │   │   └── Options.ets
│       │   ├── common/
│       │   │   ├── Constants.ets
│       │   │   ├── Errors.ets
│       │   │   └── Util.ets
│       │   ├── parser/
│       │   │   ├── FormatParser.ets
│       │   │   ├── XmlDom.ets
│       │   │   ├── DocumentBuilder.ets
│       │   │   ├── TxtParser.ets
│       │   │   ├── HtmlParser.ets
│       │   │   ├── MarkdownParser.ets
│       │   │   ├── EpubParser.ets
│       │   │   ├── Fb2Parser.ets
│       │   │   ├── CbzParser.ets
│       │   │   ├── MobiParser.ets
│       │   │   ├── RtfParser.ets
│       │   │   ├── DocxParser.ets
│       │   │   ├── OdtParser.ets
│       │   │   └── ParserRegistry.ets
│       │   ├── encoding/
│       │   │   ├── EncodingTypes.ets
│       │   │   └── EncodingCodec.ets
│       │   ├── convert/
│       │   │   ├── Converter.ets
│       │   │   ├── NoteInlineProcessor.ets
│       │   │   ├── TextRenderer.ets
│       │   │   ├── TxtConverter.ets
│       │   │   ├── ConverterRegistry.ets
│       │   │   └── ConversionQueue.ets
│       │   ├── split/
│       │   │   ├── SplitModels.ets
│       │   │   ├── SplitDocumentModel.ets
│       │   │   ├── SplitNodeGenerator.ets
│       │   │   ├── SplitNodeManager.ets
│       │   │   ├── SplitPlanner.ets
│       │   │   ├── SplitExecutor.ets
│       │   │   └── SplitReport.ets
│       │   ├── services/
│       │   │   ├── AppService.ets
│       │   │   ├── FileService.ets
│       │   │   ├── ArchiveService.ets
│       │   │   ├── ImportService.ets
│       │   │   ├── SearchService.ets
│       │   │   ├── UserDataService.ets
│       │   │   └── StatsService.ets
│       │   └── image/
│       │       ├── ImageTypes.ets
│       │       └── ImageService.ets
│       └── resources/
│           ├── base/element/{string.json,color.json}
│           ├── base/media/{app_icon.png,startIcon.png}
│           ├── base/profile/main_pages.json
│           └── rawfile/{unicode_to_gbk.bin,gbk_to_unicode.bin,gb18030_ranges.json}
├── hvigor/hvigor-config.json5
├── build-profile.json5
├── hvigorfile.ts
├── oh-package.json5
├── README.md
├── docs/{DELIVERY_PLAN.md,BUILD_REPORT.md,VERIFICATION.md}
├── tools/（图标转换、编码表生成、静态校验脚本）
└── build/（实际 hvigor 输出，交付时核对）
```

## 2. 分轮输出计划

| 轮次 | 内容 | 验收抓手 |
|---|---|---|
| 0 | 环境/图标探测，目录树、矩阵、风险 | 本文件、工具链探测日志 |
| 1 | Stage 工程配置、资源、附件图标转换 | `app_icon.png` 为 1024×1024 PNG；名称/包名/路由齐全 |
| 2 | 数据模型、错误、通用工具、轻量 XML DOM、编码器 | 纯 ArkTS 可复用模块，无第三方依赖 |
| 3 | 解析器接口 + 各格式解析器 + 注册表 | 统一 probe/parseMetadata/parseToc/parseContent/resolveLink/extractCover/extractPlainText |
| 4 | 沙箱导入、书架持久化、设置、统计、导出导入、全文搜索 | DocumentViewPicker 多选复制、内容哈希去重、偏好持久化 |
| 5 | 转换器接口、TXT 渲染、注释内联、编码策略、批量队列 | 所有转换均经 `extractPlainText`，非 UI 抓取 |
| 6 | 拆分节点模型、生成器、管理器、规划/执行/报告 | 章节/自由/混合拆分，连续不重叠，多 TXT 输出 |
| 7 | 书架、阅读器、设置、搜索、转换中心、拆分配置页面与组件 | 图片长按、弹注、返回原位置、选择批注、图片大图 |
| 8 | README、测试夹具/验证脚本、真实构建、HAP 核验与交付 | 原始产物/最终产物 SHA-256、签名状态、阻塞项 |

> 实际执行时每个文件先完整写入工作区并纳入最终工程，再进入下一轮；不会用省略号代替源码。

## 3. 关键风险与限制

1. **工具链与签名**：工作区最初没有 DevEco Studio、HarmonyOS SDK、hvigor、ohpm、hdc 或签名材料。已尝试获取公开的命令行工具镜像用于真实构建；若最终不可用，将如实报告构建阻塞，绝不伪造 `.hap`。未配置签名材料时只交付未签名包；未签名包不能直接侧载。
2. **无真机/模拟器**：即使编译成功，也不能把“编译通过”当作“真机逐项交互通过”。运行行为中无法在本机验证的项目会在验证报告中单列。
3. **PDF/OCR/分享/TTS**：首版不接入 PDF Kit、系统 OCR、系统分享和 Core Speech Kit 引擎；对应入口禁用或给出明确提示，不虚构 API。PDF 显示“PDF 未实现/需系统能力”；扫描 PDF 不提供 OCR。
4. **ZIP 压缩包**：依赖系统 `@ohos.zlib` 将 EPUB/FBZ/CBZ/DOCX/ODT 解压到应用缓存后读取；对超大归档设置输入与解压后总量上限。损坏、越界路径、DRM 均有明确错误。
5. **MOBI/AZW3**：只支持非 DRM、PalmDOC 未压缩/标准压缩文本记录与基础 EXTH/图片；不支持 HUFF/CDIC、DRM、KF8 双格式精确排版、复杂 CSS/表格。
6. **RTF/DOCX/ODT**：为基础提取级支持；复杂表格、域代码、修订、批注、文本框及高级样式不保证。
7. **编码**：HarmonyOS `TextEncoder/TextDecoder` 的 GBK/GB18030 能力因版本而异；本项目内置纯 ArkTS 编解码表并做逐步严格校验，输出 GBK 遇到不可编码字符严格按“替换/跳过/报错”策略。未映射字符不会被悄悄改写为乱码。
8. **分页是近似分页**：按字号、视口、行距估算每页容量，以完整段落块为分页单位，不在块内切分；超长段落允许在页内滚动。分栏仅在足够宽的横屏/平板宽度下生效。
9. **拆分边界**：所有拆分点对齐到规范化段落块边界（章节/搜索/正则/页码/字符偏移等最终都映射到块边界，支持“之前/之后”）；这样保证各区间连续且不重叠，但不会在段落内部切断。`仅按自由节点`时开篇可能形成额外区间。按字符偏移/页码创建时会吸附到最近合法边界并提示。
10. **批注选择**：由段落长按进入摘录编辑并保存偏移范围；如目标 SDK 不支持稳定的文本选择回调，则提供段落内摘录选择降级，确保高亮/下划线/笔记仍可创建，不宣称原生自由划选。

## 4. 格式支持矩阵

| 格式 | 等级 | 读取/解析范围 | 明确限制 |
|---|---|---|---|
| EPUB2 | 核心完整 | container、OPF、spine、manifest、NCX、脚注/尾注、封面、内嵌图 | DRM/加密 EPUB 拒绝；复杂固定版式 CSS 不还原 |
| EPUB3 | 核心完整 | nav.xhtml、spine、manifest、noteref、脚注/尾注、封面、内嵌图 | DRM 拒绝；脚本/音视频/复杂媒体叠层不执行 |
| TXT | 核心完整 | UTF-8/UTF-16 BOM、GBK/GB18030 自动检测与手动覆盖，章节正则，大文件分块异步读取 | 无目录 TXT 仅能按正则识别；二进制伪装文本报错 |
| HTML | 核心完整（文本） | h1–h6 目录、链接、段落、图片、编码手动覆盖 | CSS/JS/外链远程资源不执行不联网；相对图片仅能使用同批导入的资源 |
| Markdown | 核心完整（文本） | 标题目录、基础块级标记、链接、`[^x]`/`^[...]` 脚注、图片 | 不实现完整 CommonMark 扩展；外链远程图不加载 |
| FB2 | 核心完整 | XML 章节、嵌套 section、脚注 body、二进制图片、coverpage | 不执行样式/脚本 |
| FBZ | 核心完整 | ZIP 内 FB2 解包复用 FB2 解析 | 非 FB2 ZIP 报格式错误 |
| CBZ | 核心完整（图片） | 图片自然排序、目录/页码、缩放拖动、长按 | 不转 TXT/不拆分文本（“图片漫画不支持文本转换”） |
| MOBI | 基础尽力 | PalmDB/MOBI 头、EXTH、PalmDOC 文本、章节正则、基础图片、基础链接/注释 | 非 DRM；不支持 HUFF/CDIC、DRM、复杂排版 |
| AZW3/KF8 | 基础尽力 | 非 DRM 的 MOBI7 文本记录、元数据、基础目录/图片 | 不解析复杂 KF8 排版；DRM、加密、不支持压缩时报错 |
| RTF | 基础尽力 | 段落、基础标题、分页、`\uN`、基本图片组 | 复杂表格、域、批注、文本框不保证 |
| DOCX | 基础尽力 | ZIP+XML 正文、标题样式、简单表格文本、图片、基础链接/脚注 | 复杂样式、批注、修订、文本框不保证 |
| ODT | 基础尽力 | ZIP+XML 正文、标题、列表/表格文本、图片、基础链接/脚注 | 高级样式/域/批注不保证 |
| PDF | 明确不支持 | 选择即提示“PDF 未实现/需系统能力” | 未集成 PDF Kit；扫描版不提供 OCR |
| CBR | 明确不支持 | 识别后明确提示不支持 | 系统无 RAR 解压/渲染接入 |
| DJVU | 明确不支持 | 明确提示不支持 | 无 DjVu 解码器 |
| 其它/未知 | 明确不支持 | probe 抛出“格式不支持” | 不静默失败 |

## 5. 转换支持矩阵（目标格式仅 TXT）

统一输出编码：UTF-8、UTF-8 with BOM、GBK、GB18030、UTF-16LE、UTF-16BE；统一源编码：自动/UTF-8/GBK/GB18030/UTF-16LE/UTF-16BE（文本类源可手动覆盖）；换行 LF/CRLF；不可编码字符：替换 `?` / 跳过 / 报错中止；章分隔符、元数据、目录、注释内联、BOM、按章节拆分可选。

| 来源 | 转 TXT | 注释内联（默认） | 备注 |
|---|---|---|---|
| EPUB2 | 支持 | 支持：解析 NCX/脚注链接后插到原引用位置 | 解析失败才降级章末【注释】并计数 |
| EPUB3 | 支持 | 支持：noteref/footnote/rearnote 目标正文 | 同上 |
| TXT | 支持（编码转换/规范化） | 原文中的括号注释文本原样保留 | 源编码手动选择 |
| HTML | 支持 | 支持：指向注释目标的链接按引用位置内联 | 远程资源不联网 |
| Markdown | 支持 | 支持：`[^x]`、内联 `^[...]` | 未定义脚注引用降级并报告 |
| FB2 / FBZ | 支持 | 支持：notes body 与 `type="note"` 链接 | 同上 |
| MOBI（非 DRM） | 支持，基础 | 基础：可识别的 filepos 注释链接 | 仅 PalmDOC 文本 |
| AZW3/KF8（非 DRM） | 支持，基础 | 基础：同 MOBI | 仅基础文本 |
| RTF | 支持，基础 | 不保证：脚注组不主动提取，保留正文 | 仅提取到的内容 |
| DOCX | 支持，基础 | 尽力：可识别脚注引用时内联；否则保留正文 | 表格文本尽力 |
| ODT | 支持，基础 | 支持：`text:note` / `text:note-ref` | — |
| PDF | 不支持 | — | 提示“PDF 未实现/需系统能力” |
| CBZ / CBR / DJVU | 不支持 | — | 提示“图片漫画不支持文本转换 / 图片内容不支持转 TXT” |

内联格式默认 `（注：…）`，可选 `[注：…]`、`【注：…】` 或自定义开/闭括号；注释正文保留并可换行缩进；不含注释时移除注号、仅保留正文（UI 明示）。输出为普通可再次导入的纯文本，图片以 `【图片：…】` 文本标记保留信息。

## 6. 拆分支持矩阵

输出格式：首期仅多个 TXT；编码、BOM、换行、元数据、目录、注释内联、不可编码策略复用转换设置。拆分模式：仅章节节点 / 仅自由节点 / 混合节点。

| 来源 | 章节节点拆分 | 自由节点拆分 | 备注 |
|---|---|---|---|
| EPUB2/3 | 支持（NCX/nav/spine 章节） | 支持 | 目录层级保留到节点 level |
| TXT | 支持（章节正则；可自定义正则） | 支持 | 无章节时可按段落/分页规则生成 |
| HTML / Markdown | 支持（h1–h6 标题） | 支持 | 标题层级生成树形节点 |
| FB2 / FBZ | 支持（section 层级） | 支持 | 脚注 body 不入正文 |
| MOBI / AZW3 | 基础（章节正则/换行规则） | 支持 | 仅非 DRM 可解析内容 |
| RTF / DOCX / ODT | 基础（标题/章节） | 支持 | 仅提取出的块结构 |
| CBZ / PDF / CBR / DJVU | 不支持 | 不支持 | 漫画为图片内容，PDF 未实现，CBR/DJVU 不支持 |

自由节点来源：阅读位置、字符偏移、页码、段落序号、搜索关键词、正则（可添加多个）、书签、批注、手动从段落预览选择文本位置；支持“之前/之后”拆分。所有节点字段：`id/type/title/startOffset/endOffset/source/enabled/sortOrder/note`（另有 `level/unitIndex/side` 等执行字段）。节点按书籍保存在 preferences，可重命名、禁用、删除、上下调整排序（同位置命名优先级）、与后一段合并、预览、复用。命名默认 `书名_序号_节点标题.txt`，支持 `{title}/{author}/{index}/{node}/{date}` 模板；冲突策略追加序号/覆盖/跳过；空区间跳过并报告。预览先显示文件数与区间，执行后报告成功/失败、路径、大小、编码、注释定位失败数、空区间数。

## 7. 图片长按能力矩阵

| 能力 | 支持情况 | 实现/降级（均异步，不阻塞阅读） |
|---|---|---|
| 保存图片到文件 | 支持 | `DocumentViewPicker.save` 让用户选位置，复制图片字节；失败 Toast |
| 保存到相册 | 未接入 | 点击菜单项提示“当前系统不支持直接保存到相册，可保存到文件”（实际为当前版本未接入相册 API） |
| 复制图片 | 仅复制图片信息/路径 | 剪贴板文本写入文件名、相对路径、绝对路径、alt；不声称复制位图 |
| 查看大图 | 支持 | 全屏自定义 `ImageViewer`，缩放按钮+Pinch、拖动+Pan、关闭 |
| 复制图片地址/文件名 | 支持 | 复制原始资源 href/文件名/本地路径文本 |
| 分享图片 | 未接入 | 菜单隐藏或点击提示“当前版本未接入系统分享” |
| OCR | 未接入 | 菜单显示“OCR 识别（不可用）”，提示未接入系统 OCR |

可长按来源：EPUB/HTML/Markdown（解析出的图片块）、CBZ 漫画页、FB2/FBZ、DOCX/ODT（提取图片）、MOBI/AZW3/RTF（基础提取成功时）。没有解析到图片的位置不会伪造入口。

## 8. 图标与命名确认

- 已读取提示词末尾只读附件对象并逐字节复制为 `source/icon-attachment.jpg`：608×608 JPEG，24,532 字节，SHA-256 `b364aa87b37e446b2d13cb33499fbfc99362789ba81a04b81e61a1d81e9e1430`，与提示词一致。工作区自带的 `icon.jpg` 是另一份 18,696 字节的预览规范化副本（SHA-256 `5c82b94e…`），已保存在 `source/icon-workspace-original.jpg`；图标转换以附件原字节副本为准。
- 处理：Pillow 读取，保持比例，Lanczos 等比缩放到 1024×1024，居中（正方形源图无需裁剪），转 RGBA PNG；不拉伸，不使用替代图。
- 资源：`entry/src/main/resources/base/media/app_icon.png`（另在 `AppScope/resources/base/media/app_icon.png` 放同字节副本供应用级引用），单层 icon，不使用 layered_image。
- 应用显示名：`みゃー姉`；包名：`com.example.ebookreader`；工程名：ebookreader；模块：entry。
- `.hap` 文件名必须包含 `ebookreader`；未签名优先，如 `ebookreader-entry-default-unsigned.hap`。

## 9. 构建产物计划

- 首选真实构建命令（工具链就绪后按实际版本确认）：`hvigorw.bat assembleHap --mode module -p product=default -p module=entry@default -p buildMode=release --no-daemon`。
- 原始构建产物通常在 `entry/build/default/outputs/default/entry-default-unsigned.hap`；若实际文件名不同，以真实输出为准。
- 最终交付：把原始未签名 `.hap` 字节不改地复制为 `dist/ebookreader-entry-default-unsigned.hap`，保留原始产物，两者 SHA-256 必须一致。
- 签名状态：若未提供签名材料，则未签名。README 明示：未签名 HAP 需在 DevEco Studio 配置自动/手动签名，或用小白调试助手自动签名后安装；不能声称可直接 `hdc install`。
- 若工具链获取/构建失败：交付完整工程源码、构建命令、探测日志，并明确报告阻塞项；不创建伪 `.hap`。
