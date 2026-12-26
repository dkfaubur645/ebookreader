# 实际工程目录树

```text
ebookreader/
├── .gitignore
├── README.md
├── build-profile.json5
├── hvigorfile.ts
├── oh-package.json5
├── AppScope/
│   ├── app.json5
│   └── resources/base/
│       ├── element/string.json
│       └── media/app_icon.png
├── hvigor/
│   └── hvigor-config.json5
├── docs/
│   ├── DELIVERY_PLAN.md
│   ├── DIRECTORY_TREE.md
│   ├── BUILD_REPORT.md
│   ├── VERIFICATION.md
│   ├── ICON_REPORT.json
│   ├── ENCODING_TABLES_REPORT.json
│   ├── HAP_VERIFY.json
│   ├── MANUAL_EPUB_REPORT.json
│   ├── final-build.log
│   ├── final-build-1.2.0.log
│   ├── final-build-1.1.1.log
│   ├── final-build-1.1.0.log
│   ├── final-build-1.0.7.log
│   ├── final-build-1.0.6.log
│   ├── final-build-1.0.5.log
│   ├── final-build-1.0.4.log
│   ├── final-build-1.0.3.log
│   ├── final-build-1.0.2.log
│   ├── final-build-1.0.1.log
│   ├── final-build-1.0.0.log
│   ├── build-fix-import.log
│   ├── build-wrapper-test.log
│   └── build-attempt-*.log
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
│       │   │   ├── AnnotationPanel.ets
│       │   │   ├── BookDetailSheet.ets
│       │   │   ├── BookmarkPanel.ets
│       │   │   ├── ImageActionSheet.ets
│       │   │   ├── ImageViewer.ets
│       │   │   ├── NotePopup.ets
│       │   │   ├── ReaderSettingsPanel.ets
│       │   │   ├── SplitPreviewDialog.ets
│       │   │   └── TocPanel.ets
│       │   ├── model/
│       │   │   ├── Models.ets
│       │   │   ├── Options.ets
│       │   │   └── RouteParams.ets
│       │   ├── common/
│       │   │   ├── AnnotationStyle.ets
│       │   │   ├── Constants.ets
│       │   │   ├── Errors.ets
│       │   │   ├── FolderUtil.ets
│       │   │   ├── ImageOutputUtil.ets
│       │   │   └── Util.ets
│       │   ├── encoding/
│       │   │   ├── EncodingCodec.ets
│       │   │   └── EncodingTypes.ets
│       │   ├── parser/
│       │   │   ├── FormatParser.ets
│       │   │   ├── ParserRegistry.ets
│       │   │   ├── XmlDom.ets
│       │   │   ├── DocumentBuilder.ets
│       │   │   ├── ResourceHelper.ets
│       │   │   ├── TxtParser.ets
│       │   │   ├── HtmlParser.ets
│       │   │   ├── HtmlExtractor.ets
│       │   │   ├── MarkdownParser.ets
│       │   │   ├── EpubParser.ets
│       │   │   ├── Fb2Parser.ets
│       │   │   ├── CbzParser.ets
│       │   │   ├── MobiParser.ets
│       │   │   ├── RtfParser.ets
│       │   │   ├── DocxParser.ets
│       │   │   └── OdtParser.ets
│       │   ├── convert/
│       │   │   ├── Converter.ets
│       │   │   ├── ConverterRegistry.ets
│       │   │   ├── TxtConverter.ets
│       │   │   ├── TextRenderer.ets
│       │   │   ├── NoteInlineProcessor.ets
│       │   │   └── ConversionQueue.ets
│       │   ├── reader/
│       │   │   └── ReaderPagination.ets
│       │   ├── split/
│       │   │   ├── SplitModels.ets
│       │   │   ├── SplitDocumentModel.ets
│       │   │   ├── SplitNodeGenerator.ets
│       │   │   ├── SplitNodeManager.ets
│       │   │   ├── SplitPlanner.ets
│       │   │   ├── SplitExecutor.ets
│       │   │   └── SplitReport.ets
│       │   ├── manual/
│       │   │   └── ManualBook.ets
│       │   └── services/
│       │       ├── AppService.ets
│       │       ├── ArchiveService.ets
│       │       ├── ClipboardService.ets
│       │       ├── ConversionService.ets
│       │       ├── FileService.ets
│       │       ├── ImageOutputService.ets
│       │       ├── SearchService.ets
│       │       ├── StatsService.ets
│       │       └── UserDataService.ets
│       └── resources/
│           ├── base/
│           │   ├── element/{string.json,color.json}
│           │   ├── media/{app_icon.png,startIcon.png}
│           │   └── profile/main_pages.json
│           └── rawfile/
│               ├── unicode_to_gbk.bin
│               ├── gbk_to_unicode.bin
│               ├── unicode_to_gb18030_2.bin
│               ├── gb18030_2_to_unicode.bin
│               ├── manual_shizhi_zhibei.epub
│               └── gb18030_ranges.json
├── source/
│   ├── icon-attachment.jpg
│   └── icon-workspace-original.jpg
├── tests/
│   ├── encoding-vectors.json
│   ├── test-fileservice.cjs
│   ├── test-reader-pagination.cjs
│   ├── test-image-actions.cjs
│   ├── test-epub-images.cjs
│   ├── test-ui-options.cjs
│   ├── test-manual-book.cjs
│   ├── test-annotation-colors.cjs
│   ├── test-folders-export.cjs
│   ├── test-image-album-share.cjs
│   ├── repro-epub.cjs
│   ├── test-encoding.cjs
│   ├── test-core.cjs
│   └── test-parsers.cjs
├── tools/
│   ├── download-toolchain.mjs
│   ├── make_icon.py
│   ├── make_encoding_tables.py
│   ├── make_encoding_vectors.py
│   ├── make_manual_epub.py
│   ├── verify_hap.py
│   ├── package_source.py
│   └── run-hvigor.ps1
├── dist/
│   ├── ebookreader-entry-default-unsigned.hap
│   ├── ebookreader-project-source-and-hap.zip
│   └── SHA256SUMS.txt
└── entry/build/default/outputs/default/
    └── entry-default-unsigned.hap（原始构建产物，保留）
```

不列出的内容：`.toolchain/`（仅本机构建环境，`.gitignore` 已忽略；含下载的 HarmonyOS CLI 与本地 npm/hvigor 缓存）、`entry/build/` 下的其它中间产物、`entry/oh_modules/` 与 `.hvigor/`（若存在）。若在另一台机器上克隆工程，无需 `.toolchain/` 或 `entry/build/`；使用 DevEco Studio 打开并按 README 构建即可。
