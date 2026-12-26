// Runs the real ImageOutputService with stubbed HarmonyOS media/share/file kits.
// The system dialogs themselves are device-only; this covers our request
// construction, authorized-URI byte copy, cancellation, errors and share data.
const fs = require('fs');
const path = require('path');
const Module = require('module');
const assert = require('assert');
const root = path.resolve(__dirname, '..');
const ts = require(path.join(root, '.toolchain', 'command-line-tools', 'hvigor', 'hvigor', 'node_modules', 'typescript'));
const ets = (rel) => path.join(root, 'entry', 'src', 'main', 'ets', rel);
require.extensions['.ets'] = function (module, filename) {
  const out = ts.transpileModule(fs.readFileSync(filename, 'utf8'), {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020, esModuleInterop: true }
  });
  module._compile(out.outputText, filename);
};
const checks = [];
const ok = (name) => checks.push(name);
const { albumExtensionForImage, shareUtdForImage } = require(ets('common/ImageOutputUtil.ets'));
assert.strictEqual(albumExtensionForImage('封面.JPG', ''), 'jpg');
assert.strictEqual(albumExtensionForImage('', '/cache/cover.PNG'), 'png');
assert.strictEqual(albumExtensionForImage('diagram.webp', ''), 'webp');
assert.strictEqual(albumExtensionForImage('icon.svg', ''), '');
assert.strictEqual(albumExtensionForImage('noextension', ''), '');
assert.strictEqual(shareUtdForImage('photo.jpeg'), 'general.jpeg');
assert.strictEqual(shareUtdForImage('photo.png'), 'general.png');
assert.strictEqual(shareUtdForImage('animation.gif'), 'general.gif');
assert.strictEqual(shareUtdForImage('picture.bmp'), 'com.microsoft.bmp');
assert.strictEqual(shareUtdForImage('scan.tiff'), 'general.tiff');
assert.strictEqual(shareUtdForImage('icon.ico'), 'com.microsoft.ico');
assert.strictEqual(shareUtdForImage('picture.webp'), 'general.image');
assert.strictEqual(shareUtdForImage('vector.svg'), 'general.image');
ok('image extension and UTD helpers handle precise/common/fallback types');

let existsState = true;
let dialogArgs = null;
let dialogResult = ['file://media/Photo/1.jpg'];
let dialogThrows = false;
let failDestinationOpen = false;
let shareRecord = null;
let shareShow = null;
const sourcePath = '/sandbox/cache/books/b1/img_0.jpg';
const sourceBytes = Buffer.from([1, 2, 3, 250, 251, 252, 253, 254, 255]);
let sourceOffset = 0;
let destinationChunks = [];
let openEvents = [];
const fakeFs = {
  OpenMode: { READ_ONLY: 0, WRITE_ONLY: 2 },
  openSync: (filePath, mode) => {
    openEvents.push([filePath, mode]);
    if (mode === 0) {
      sourceOffset = 0;
      return { fd: 101 };
    }
    if (failDestinationOpen) throw new Error('write open failed');
    destinationChunks = [];
    return { fd: 102 };
  },
  readSync: (fd, buffer, options) => {
    if (fd !== 101) throw new Error('unexpected read fd');
    if (sourceOffset >= sourceBytes.length) return 0;
    const count = Math.min(options.length, sourceBytes.length - sourceOffset);
    new Uint8Array(buffer).set(sourceBytes.subarray(sourceOffset, sourceOffset + count));
    sourceOffset += count;
    return count;
  },
  writeSync: (fd, buffer) => {
    if (fd !== 102) throw new Error('unexpected write fd');
    const bytes = Buffer.from(buffer);
    destinationChunks.push(bytes);
    return bytes.length;
  },
  closeSync: () => {}
};
const photoAccessHelper = {
  PhotoType: { IMAGE: 1 },
  getPhotoAccessHelper: (context) => ({
    showAssetsCreationDialog: async (srcFileUris, photoCreationConfigs) => {
      dialogArgs = { context, srcFileUris, photoCreationConfigs };
      if (dialogThrows) throw new Error('dialog unavailable');
      return dialogResult;
    }
  })
};
const systemShare = {
  SharedData: class { constructor(record) { shareRecord = record; } },
  ShareController: class {
    constructor(data) { this.data = data; }
    async show(context, options) { shareShow = { context, options, data: this.data }; }
  },
  SelectionMode: { SINGLE: 0 },
  SharePreviewMode: { DETAIL: 1 }
};
function installStub(rel, exports) {
  const filename = ets(rel);
  const m = new Module(filename, module);
  m.filename = filename; m.loaded = true; m.exports = exports;
  require.cache[filename] = m;
}
installStub('services/FileService.ets', {
  pathExists: () => existsState,
  uriForPath: (p) => 'file://sandbox/' + p
});
const originalLoad = Module._load;
Module._load = function (request, parent, isMain) {
  if (request === '@kit.AbilityKit') return { common: {} };
  if (request === '@kit.CoreFileKit') return { fileIo: fakeFs };
  if (request === '@kit.MediaLibraryKit') return { photoAccessHelper };
  if (request === '@kit.ShareKit') return { systemShare };
  return originalLoad.apply(this, arguments);
};
const { saveImageToAlbum, shareImageWithSystem } = require(ets('services/ImageOutputService.ets'));

(async () => {
  const fakeContext = { name: 'fake-ui-ability-context' };
  dialogArgs = null; dialogResult = ['file://media/Photo/1.jpg']; dialogThrows = false; failDestinationOpen = false;
  existsState = true; openEvents = [];
  const saved = await saveImageToAlbum(fakeContext, sourcePath, '封面.JPG');
  assert.strictEqual(saved, true);
  assert.strictEqual(dialogArgs.context, fakeContext);
  assert.deepStrictEqual(dialogArgs.srcFileUris, ['file://sandbox/' + sourcePath]);
  assert.deepStrictEqual(dialogArgs.photoCreationConfigs, [{ title: '封面', fileNameExtension: 'jpg', photoType: 1 }]);
  assert.strictEqual(Buffer.concat(destinationChunks).equals(sourceBytes), true);
  assert.deepStrictEqual(openEvents, [[sourcePath, 0], ['file://media/Photo/1.jpg', 2]]);
  ok('saveImageToAlbum opens confirmation with sandbox URI/config and copies all bytes to authorized URI');

  dialogResult = []; destinationChunks = []; openEvents = [];
  assert.strictEqual(await saveImageToAlbum(fakeContext, sourcePath, '封面.JPG'), false);
  assert.deepStrictEqual(openEvents, []);
  ok('empty dialog result is a cancel and performs no write');

  dialogResult = ['file://media/Photo/1.jpg'];
  await assert.rejects(() => saveImageToAlbum(fakeContext, sourcePath, 'vector.svg'), /不支持保存到相册/);
  existsState = false;
  await assert.rejects(() => saveImageToAlbum(fakeContext, sourcePath, '封面.JPG'), /图片文件不存在/);
  existsState = true;
  dialogThrows = true;
  await assert.rejects(() => saveImageToAlbum(fakeContext, sourcePath, '封面.JPG'), /无法打开相册保存确认/);
  dialogThrows = false;
  failDestinationOpen = true;
  await assert.rejects(() => saveImageToAlbum(fakeContext, sourcePath, '封面.JPG'), /写入相册失败/);
  failDestinationOpen = false;
  ok('unsupported format/missing source/dialog error/write error produce explicit failures');

  shareRecord = null; shareShow = null;
  await shareImageWithSystem(fakeContext, sourcePath, '插图.PNG', '说明文字');
  assert.strictEqual(shareRecord.utd, 'general.png');
  assert.strictEqual(shareRecord.uri, 'file://sandbox/' + sourcePath);
  assert.strictEqual(shareRecord.title, '插图.PNG');
  assert.strictEqual(shareRecord.description, '说明文字');
  assert.strictEqual(shareShow.context, fakeContext);
  assert.deepStrictEqual(shareShow.options, { selectionMode: 0, previewMode: 1 });
  shareRecord = null;
  await shareImageWithSystem(fakeContext, sourcePath, '插图.webp');
  assert.strictEqual(shareRecord.utd, 'general.image');
  assert.strictEqual(shareRecord.description, undefined);
  existsState = false;
  await assert.rejects(() => shareImageWithSystem(fakeContext, sourcePath, '插图.png'), /图片文件不存在/);
  existsState = true;
  ok('share builds SharedData with file URI/UTD/title and shows ShareController SINGLE/DETAIL');

  const service = fs.readFileSync(ets('services/ImageOutputService.ets'), 'utf8');
  const sheet = fs.readFileSync(ets('components/ImageActionSheet.ets'), 'utf8');
  const reader = fs.readFileSync(ets('pages/Reader.ets'), 'utf8');
  const settings = fs.readFileSync(ets('pages/Settings.ets'), 'utf8');
  const moduleConfig = fs.readFileSync(path.join(root, 'entry/src/main/module.json5'), 'utf8');
  assert.ok(service.includes('showAssetsCreationDialog') && !service.includes('createAssetWithShortTermPermission') &&
    !service.includes('MediaAssetChangeRequest.createImageAssetRequest'));
  assert.ok(service.includes('WRITE_ONLY') && service.includes('slice(0, read)') && service.includes('await sleep(0)'));
  assert.ok(service.includes('systemShare.ShareController') && service.includes('systemShare.SelectionMode.SINGLE'));
  assert.ok(reader.includes('private imageActionBusy: boolean = false;') &&
    reader.includes('this.imageActionBusy = true;') && reader.includes('this.imageSheetVisible = false;'));
  assert.ok(reader.includes('promptAction.showToast({ message: saved ? \'已保存到相册\' : \'已取消保存到相册\' })'));
  assert.ok(sheet.includes("this.menuRow('保存到相册'") && sheet.includes("this.menuRow('分享图片'"));
  assert.ok(settings.includes('图片可保存到相册或通过系统分享面板分享') && !settings.includes('系统分享与直接保存相册'));
  assert.ok(!moduleConfig.includes('requestPermissions') && !moduleConfig.includes('WRITE_IMAGEVIDEO'));
  ok('album/share use user-confirmed APIs only; UI wiring/no restricted permission verified');

  console.log(JSON.stringify({ passed: checks.length, checks }));
})().catch(e => { console.error(e && e.stack || e); process.exit(1); });
