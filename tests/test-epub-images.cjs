// Validation for the third user-provided EPUB (读前必看), including real image
// extraction through the actual ArkTS ResourceHelper and EpubParser modules.
// Pre-extract the fixture into .toolchain/fixtures/duqian-cache/extracted.
const fs = require('fs');
const path = require('path');
const Module = require('module');
const assert = require('assert');
const root = path.resolve(__dirname, '..');
const ts = require(path.join(root, '.toolchain', 'command-line-tools', 'hvigor', 'hvigor', 'node_modules', 'typescript'));
const ets = (rel) => path.join(root, 'entry', 'src', 'main', 'ets', rel);
// HarmonyOS paths are absolute POSIX paths. ResourceHelper.collapsePath adds
// a leading slash, so convert "/D:/..." back to "D:/..." only for Node fs calls.
const nodePath = (p) => String(p).replace(/^\/([A-Za-z]:)/, '$1');
const fixture = path.join(root, '.toolchain', 'fixtures', 'duqian-cache', 'extracted');
if (!fs.existsSync(path.join(fixture, 'META-INF', 'container.xml'))) {
  console.log('fixture missing: extract user-duqian.epub to .toolchain/fixtures/duqian-cache/extracted first');
  process.exit(0);
}
const fileService = {
  pathExists: (p) => fs.existsSync(nodePath(p)),
  ensureDir: (p) => fs.mkdirSync(p, { recursive: true }),
  writeBytes: (p, bytes) => { fs.mkdirSync(path.dirname(p), { recursive: true }); fs.writeFileSync(p, Buffer.from(bytes)); },
  readBytes: (p) => new Uint8Array(fs.readFileSync(p)),
  readBytesChunked: async (p) => new Uint8Array(fs.readFileSync(p)),
  readTextAuto: async () => { throw new Error('not used'); },
  fileSize: (p) => fs.statSync(p).size,
  removePathRecursive: (p) => fs.rmSync(p, { recursive: true, force: true }),
  deleteFileIfExists: (p) => { try { fs.unlinkSync(p); } catch {} },
  listFilesRecursive: (dir) => {
    const out = [];
    if (!fs.existsSync(dir)) return out;
    for (const n of fs.readdirSync(dir)) {
      const f = path.join(dir, n);
      if (fs.statSync(f).isDirectory()) out.push(...fileService.listFilesRecursive(f)); else out.push(f);
    }
    return out;
  },
  directorySizeAndCount: () => [0, 0],
};
const archiveStub = { ArchiveService: { get: () => ({ extractTo: async () => { throw new Error('pre-extracted fixture only'); } }) } };
function stub(rel, exports) {
  const filename = ets(rel);
  const m = new Module(filename, module); m.filename = filename; m.loaded = true; m.exports = exports;
  require.cache[filename] = m;
}
stub('services/FileService.ets', fileService);
stub('services/ArchiveService.ets', archiveStub);
const originalLoad = Module._load;
Module._load = function (request, parent, isMain) {
  if (request === '@kit.AbilityKit') return { common: {} };
  if (request === '@kit.BasicServicesKit') return { zlib: {}, BusinessError: class {}, cryptoFramework: {} };
  if (request === '@kit.CoreFileKit') return { fileIo: { accessSync: (p) => fs.existsSync(nodePath(p)) } };
  if (request === '@kit.ArkTS') return {
    util: { Base64Helper: class { decodeSync(v) { return new Uint8Array(Buffer.from(v, 'base64')); } } }
  };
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
  EncodingCodec.get().initialize({ resourceManager: { getRawFileContentSync: (name) =>
    new Uint8Array(fs.readFileSync(path.join(rawDir, name))) } });
  const { EpubParser } = require(ets('parser/EpubParser.ets'));
  const context = {
    bookId: 'duqian', bookTitle: '读前必看', filePath: path.join(root, '.toolchain', 'fixtures', 'duqian', 'user-duqian.epub'),
    cacheDir: path.join(root, '.toolchain', 'fixtures', 'duqian-cache'), resourcesDir: '',
    sourceEncoding: EncodingName.AUTO, txtChapterRegex: defaultTxtChapterRegex()
  };
  const doc = await new EpubParser().extractPlainText(context);
  console.log('title:', doc.metadata.title, 'chapters:', doc.chapters.length, 'images:', doc.images.length);
  for (const im of doc.images) console.log(' image', im.id, im.fileName, im.mimeType, 'exists=', fs.existsSync(nodePath(im.path)), im.path);
  const blocks = doc.chapters.flatMap(c => c.blocks);
  const imageBlocks = blocks.filter(b => b.imageId);
  console.log('image blocks:', imageBlocks.length, imageBlocks.map(b => b.imageId).join(','));
  console.log('ruby spans:', blocks.flatMap(b => b.spans).filter(s => s.ruby).map(s => `${s.text}=${s.ruby}`).join(' | '));
  assert.strictEqual(doc.metadata.title, '【S0_00】读前必看');
  assert.strictEqual(doc.chapters.length, 3);
  assert.strictEqual(doc.images.length, 3, 'cover + two inline images should be extracted');
  assert.ok(doc.images.some(i => i.fileName === 'S0_00-01.png' && i.mimeType === 'image/png' && fs.existsSync(nodePath(i.path))));
  assert.ok(doc.images.some(i => i.fileName === 'S0_00-02.jpg' && i.mimeType === 'image/jpeg' && fs.existsSync(nodePath(i.path))));
  assert.ok(doc.images.some(i => i.fileName === 'S0_00-Cover.jpg' && fs.existsSync(nodePath(i.path))));
  assert.strictEqual(imageBlocks.length, 3);
  assert.ok(imageBlocks.every(b => doc.images.some(i => i.id === b.imageId)));
  assert.ok(doc.images.every(i => nodePath(i.path).replace(/\\/g, '/').startsWith(context.cacheDir.replace(/\\/g, '/'))));
  assert.ok(blocks.some(b => b.spans.some(s => s.text === '幻想杀手' && s.ruby === 'Imagine Breaker')));
  assert.ok(blocks.some(b => b.spans.some(s => s.text === '妹妹' && s.ruby === 'Soror')));
  console.log('EPUB_IMAGE_PARSE_PASS');
})().catch(e => { console.error(e || e.stack); process.exit(1); });
