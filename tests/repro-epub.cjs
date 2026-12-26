// Validation harness for the user-provided EPUB fixture. It executes the real
// ArkTS EpubParser against a pre-extracted copy (Python zipfile extraction),
// with Node-backed FileService/ResourceHelper stubs for the device-only bits.
// This file is diagnostic; `test-epub-reader.cjs` contains the assertions.
const fs = require('fs');
const path = require('path');
const Module = require('module');
const root = path.resolve(__dirname, '..');
const ts = require(path.join(root, '.toolchain', 'command-line-tools', 'hvigor', 'hvigor', 'node_modules', 'typescript'));
const ets = (rel) => path.join(root, 'entry', 'src', 'main', 'ets', rel);

function readBytes(filePath, maxBytes = Infinity) {
  const stat = fs.statSync(filePath);
  if (stat.size > maxBytes) throw new Error('too large');
  return new Uint8Array(fs.readFileSync(filePath));
}
const fileService = {
  pathExists: (p) => fs.existsSync(p),
  fileSize: (p) => { try { return fs.statSync(p).size; } catch { return 0; } },
  readBytes,
  readTextAuto: async () => { throw new Error('not used'); },
  ensureDir: (p) => fs.mkdirSync(p, { recursive: true }),
  writeBytes: (p, b) => fs.writeFileSync(p, Buffer.from(b)),
  removePathRecursive: (p) => fs.rmSync(p, { recursive: true, force: true }),
  listFilesRecursive: (dir) => {
    const out = [];
    if (!fs.existsSync(dir)) return out;
    for (const name of fs.readdirSync(dir)) {
      const full = path.join(dir, name);
      if (fs.statSync(full).isDirectory()) out.push(...fileService.listFilesRecursive(full)); else out.push(full);
    }
    return out;
  },
  directorySizeAndCount: (dir) => [],
  deleteFileIfExists: (p) => { try { fs.unlinkSync(p); } catch {} },
};
const resourceHelper = {
  addImageByHref: () => undefined,
  extensionFromMime: () => 'jpg',
  mimeFromExtension: () => 'image/jpeg',
  parseDataUri: () => undefined,
  resolveLocalImagePath: () => ''
};
const archiveService = { ArchiveService: { get: () => ({ extractTo: async () => { throw new Error('archive extraction not expected'); } }) } };
function stub(file, exports) {
  const filename = ets(file);
  const m = new Module(filename, module);
  m.filename = filename; m.loaded = true; m.exports = exports;
  require.cache[filename] = m;
}
stub('services/FileService.ets', fileService);
stub('parser/ResourceHelper.ets', resourceHelper);
stub('services/ArchiveService.ets', archiveService);
const originalLoad = Module._load;
Module._load = function (request, parent, isMain) {
  if (request === '@kit.AbilityKit') return { common: {} };
  if (request === '@kit.BasicServicesKit') return { zlib: {}, BusinessError: class {}, cryptoFramework: {}, pasteboard: {} };
  if (request === '@kit.ArkTS') return { util: { Base64Helper: class { decodeSync(v) { return new Uint8Array(Buffer.from(v, 'base64')); } } } };
  if (request === '@kit.CryptoArchitectureKit') return { cryptoFramework: {} };
  return originalLoad.apply(this, arguments);
};
require.extensions['.ets'] = function (module, filename) {
  const out = ts.transpileModule(fs.readFileSync(filename, 'utf8'), {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020, esModuleInterop: true }
  });
  module._compile(out.outputText, filename);
};

(async () => {
  const { EncodingCodec } = require(ets('encoding/EncodingCodec.ets'));
  const { EncodingName } = require(ets('encoding/EncodingTypes.ets'));
  const { defaultTxtChapterRegex } = require(ets('model/Options.ets'));
  const rawDir = path.join(root, 'entry', 'src', 'main', 'resources', 'rawfile');
  EncodingCodec.get().initialize({ resourceManager: { getRawFileContentSync: (name) => new Uint8Array(fs.readFileSync(path.join(rawDir, name))) } });
  const { EpubParser } = require(ets('parser/EpubParser.ets'));
  const cacheDir = path.join(root, '.toolchain', 'fixtures', 'sample-cache');
  const context = {
    bookId: 'fixture-book', bookTitle: 'user-sample', filePath: path.join(root, '.toolchain', 'fixtures', 'user-sample.epub'),
    cacheDir, resourcesDir: '', sourceEncoding: EncodingName.AUTO, txtChapterRegex: defaultTxtChapterRegex()
  };
  const parser = new EpubParser();
  const doc = await parser.extractPlainText(context);
  if (process.argv.includes('--json')) {
    fs.writeFileSync(path.join(root, '.toolchain', 'fixtures', 'parsed-doc.json'), JSON.stringify(doc));
  }
  const { paginateChapter, blockEstimateHeight } = require(ets('reader/ReaderPagination.ets'));
  const settings = {
    fontSize: 19, lineHeight: 1.7, pageMargin: 22, fontFamily: '默认', textAlign: 'left',
    firstLineIndent: true, twoColumn: false, pageAnimation: 'none', theme: 'paper',
    customBackground: '#F5EFE7', customTextColor: '#302722', txtChapterRegex: ''
  };
  const layoutStats = [];
  // h is the actual reading Scroll viewport height (window height minus
  // top bar / bottom controls), as supplied by onAreaChange in the Reader.
  for (const [w, h] of [[360, 610], [393, 680], [360, 470], [437, 720]]) {
    const pagesPerChapter = doc.chapters.map(ch => paginateChapter(ch, settings, w, h).length);
    const total = pagesPerChapter.reduce((a, b) => a + b, 0);
    layoutStats.push({ view: `${w}x${h}`, totalPages: total, chapter5Pages: pagesPerChapter[5], chapter13Pages: pagesPerChapter[13] });
    console.log('layout', w, h, 'total pages', total, 'chapter5', pagesPerChapter[5], 'chapter13', pagesPerChapter[13]);
  }
  fs.writeFileSync(path.join(root, '.toolchain', 'fixtures', 'layout-stats.json'), JSON.stringify(layoutStats, null, 2));
  // Estimate fill ratio for chapter 5 (the longest-ish chapter in the fixture).
  const p5 = paginateChapter(doc.chapters[5], settings, 360, 610);
  const usableHeight = 610 - 8;
  const charsPerLine = Math.floor((360 - 44) / 19);
  const underfilled = p5.map((p, i) => ({
    page: i, blocks: p.length,
    chars: p.reduce((n, it) => n + it.block.spans.reduce((m, s) => m + s.text.length, 0), 0),
    height: p.reduce((n, it) => n + blockEstimateHeight(it.block, charsPerLine, settings), 0)
  })).filter(p => p.height < usableHeight * 0.65);
  console.log('chapter5 underfilled pages (<65% usable height)', underfilled.length, 'of', p5.length, 'usableHeight', usableHeight, 'samples', JSON.stringify(underfilled.slice(0, 8)));
  const outDir = process.env.READER_OUT || path.join(root, '.toolchain', 'fixtures');
  fs.writeFileSync(path.join(outDir, 'parsed-info.json'), JSON.stringify({
    title: doc.metadata.title, author: doc.metadata.author, chapterCount: doc.chapters.length,
    imageCount: doc.images.length, noteCount: doc.notes.length, tocRoots: doc.toc.length,
    chapters: doc.chapters.map(ch => ({ index: ch.index, title: ch.title, level: ch.level, blocks: ch.blocks.length,
      chars: ch.blocks.reduce((n, b) => n + b.spans.reduce((m, s) => m + s.text.length, 0), 0) }))
  }, null, 2));
  console.log('parsed', doc.metadata.title, 'chapters', doc.chapters.length, 'blocks', doc.chapters.reduce((n, c) => n + c.blocks.length, 0), 'notes', doc.notes.length, 'images', doc.images.length);
  for (const ch of doc.chapters) {
    const chars = ch.blocks.reduce((n, b) => n + b.spans.reduce((m, s) => m + s.text.length, 0), 0);
    console.log(ch.index, ch.level, `blocks=${ch.blocks.length} chars=${chars}`, ch.title.slice(0, 50));
  }
})().catch(e => { console.error(e); process.exit(1); });
