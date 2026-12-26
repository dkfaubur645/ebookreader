// Folder persistence/move rules and book export wiring. AppService is loaded
// with file-picker/file-system dependencies stubbed; its pure data operations
// and export naming are exercised directly on an AppService prototype instance.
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
const { normalizeFolderName, folderNameExists, UNFILED_FILTER, FOLDER_NAME_MAX_LENGTH } =
  require(ets('common/FolderUtil.ets'));
assert.strictEqual(normalizeFolderName('  轻   小说  '), '轻 小说');
assert.strictEqual(normalizeFolderName('   '), '');
assert.strictEqual(normalizeFolderName('x'.repeat(80)).length, FOLDER_NAME_MAX_LENGTH);
assert.strictEqual(folderNameExists(['文学', '科幻'], ' 文学 '), true);
assert.strictEqual(folderNameExists(['Light Novel'], 'light novel'), true);
assert.strictEqual(folderNameExists(['文学'], ''), false);
assert.ok(UNFILED_FILTER.length > 0 && UNFILED_FILTER.startsWith('@'));
ok('FolderUtil normalizes whitespace/length and detects case-insensitive duplicates');

let savedPickerCall = null;
function installStub(rel, exports) {
  const filename = ets(rel);
  const m = new Module(filename, module);
  m.filename = filename; m.loaded = true; m.exports = exports;
  require.cache[filename] = m;
}
installStub('services/FileService.ets', {
  pathExists: (p) => p === '/sandbox/books/b1/source.epub' || p === '/sandbox/books/b2/source.pdf',
  saveExistingFileWithPicker: async (context, sourcePath, name) => {
    savedPickerCall = { context, sourcePath, name };
    return '/user/selected/' + name;
  },
  copyFileToSandbox: () => {}, copyUriToSandbox: () => {}, deleteFileIfExists: () => {},
  directorySizeAndCount: () => [0, 0], ensureDir: () => {}, fileSize: () => 1, hashFile: async () => 'hash',
  listFilesRecursive: () => [], pickDocuments: async () => [], readBytes: () => new Uint8Array(),
  removePathRecursive: () => {}, saveBytesWithPicker: async () => '', writeBytes: () => {}
});
const originalLoad = Module._load;
Module._load = function (request, parent, isMain) {
  if (request === '@kit.AbilityKit') return { common: {} };
  if (request === '@kit.ArkData') return { preferences: {} };
  if (request === '@kit.CoreFileKit') return { fileIo: {}, fileUri: {}, picker: {} };
  if (request === '@kit.BasicServicesKit') return { BusinessError: class {}, cryptoFramework: {}, zlib: {}, pasteboard: {} };
  if (request === '@kit.ArkTS') return { util: {} };
  if (request === '@kit.CryptoArchitectureKit') return { cryptoFramework: {} };
  if (request === '@kit.ArkUI') return { promptAction: {}, router: {} };
  if (request === '@kit.PerformanceAnalysisKit') return { hilog: { info() {}, error() {} } };
  return originalLoad.apply(this, arguments);
};
const { AppService } = require(ets('services/AppService.ets'));
const { defaultReaderSettings } = require(ets('services/AppService.ets'));
function fakeService() {
  const service = Object.create(AppService.prototype);
  service.data = {
    schemaVersion: 1,
    books: [
      { id: 'b1', title: '第一本', author: '作者', group: '文学', tags: ['旧标签'], updatedAt: 0, sourcePath: '/sandbox/books/b1/source.epub' },
      { id: 'b2', title: '第二本', author: '', group: '', tags: [], updatedAt: 0, sourcePath: '/sandbox/books/b2/source.pdf' },
      { id: 'b3', title: '第三本', author: '', group: '文学', tags: [], updatedAt: 0 }
    ],
    folders: ['文学'],
    settings: { reader: defaultReaderSettings(), bookshelfView: 'grid', sortBy: 'recent', groupFilter: '文学' },
    bookmarks: [], annotations: [], dailyStats: [], bookStats: []
  };
  service.persistCount = 0;
  service.persist = async function () { this.persistCount++; };
  service.getContext = () => ({});
  return service;
}
(async () => {
  const s = fakeService();
  const created = await s.createFolder('  轻   小说  ');
  assert.strictEqual(created, '轻 小说');
  assert.deepStrictEqual(s.getFolders(), ['文学', '轻 小说']);
  await assert.rejects(() => s.createFolder('轻  小说'), /同名文件夹/);
  await assert.rejects(() => s.createFolder('   '), /请输入文件夹名称/);
  const copy = s.getFolders(); copy.push('不该出现');
  assert.deepStrictEqual(s.getFolders(), ['文学', '轻 小说']);
  ok('createFolder trims/collapses, rejects duplicates/empty, getFolders returns copy');

  assert.strictEqual(await s.moveBooksToFolder(['b1', 'b3', 'missing'], '轻 小说'), 2);
  assert.strictEqual(s.getBook('b1').group, '轻 小说');
  assert.strictEqual(s.getBook('b3').group, '轻 小说');
  assert.strictEqual(await s.moveBooksToFolder(['b1'], '轻 小说'), 0);
  await assert.rejects(() => s.moveBooksToFolder(['b1'], '不存在的文件夹'), /目标文件夹不存在/);
  assert.strictEqual(await s.moveBooksToFolder(['b1'], ''), 1);
  assert.strictEqual(s.getBook('b1').group, '');
  assert.strictEqual(s.getBook('b3').group, '轻 小说');
  ok('moveBooksToFolder batch moves, supports unfiled, skips unchanged/missing, rejects unknown folder');

  await s.updateBookMeta('b2', '  新 分类  ', [' 标签一 ', '', '标签二']);
  assert.strictEqual(s.getBook('b2').group, '新 分类');
  assert.deepStrictEqual(s.getBook('b2').tags, ['标签一', '标签二']);
  assert.ok(s.getFolders().includes('新 分类'));
  ok('updateBookMeta from detail sheet auto-creates a new folder and normalizes it');

  await s.renameFolder('文学', '经典 文学');
  assert.deepStrictEqual(s.getFolders(), ['经典 文学', '轻 小说', '新 分类']);
  assert.strictEqual(s.getBook('b3').group, '轻 小说');
  assert.strictEqual(s.getBook('b1').group, '');
  assert.strictEqual(s.data.settings.groupFilter, '经典 文学');
  await assert.rejects(() => s.renameFolder('经典 文学', '轻 小说'), /同名文件夹/);
  await assert.rejects(() => s.renameFolder('不存在', '其他'), /找不到要重命名/);
  ok('renameFolder updates folder, member books, and active filter; rejects collisions');

  s.data.settings.groupFilter = '经典 文学';
  await s.deleteFolder('经典 文学');
  assert.deepStrictEqual(s.getFolders(), ['轻 小说', '新 分类']);
  assert.strictEqual(s.data.settings.groupFilter, '');
  assert.strictEqual(s.getBook('b3').group, '轻 小说');
  assert.ok(s.data.books.length === 3);
  await assert.rejects(() => s.deleteFolder('经典 文学'), /找不到要删除/);
  ok('deleteFolder moves its books to unfiled without deleting books and clears filter');

  await s.setGroupFilter(UNFILED_FILTER);
  assert.strictEqual(s.data.settings.groupFilter, UNFILED_FILTER);
  await s.setGroupFilter('轻 小说');
  assert.strictEqual(s.data.settings.groupFilter, '轻 小说');
  await s.setGroupFilter('不存在的文件夹');
  assert.strictEqual(s.data.settings.groupFilter, '');
  ok('setGroupFilter persists unfiled sentinel, canonicalizes folders, invalid -> all');

  savedPickerCall = null;
  const uri = await s.exportBookToDevice('b1');
  assert.strictEqual(uri, '/user/selected/第一本.epub');
  assert.strictEqual(savedPickerCall.sourcePath, '/sandbox/books/b1/source.epub');
  assert.strictEqual(savedPickerCall.name, '第一本.epub');
  await assert.rejects(() => s.exportBookToDevice('missing'), /找不到要导出的书籍/);
  s.data.books[1].sourcePath = '/sandbox/books/b2/source.pdf';
  const uri2 = await s.exportBookToDevice('b2');
  assert.strictEqual(savedPickerCall.name, '第二本.pdf');
  assert.strictEqual(uri2, '/user/selected/第二本.pdf');
  const originalPathExists = require(ets('services/FileService.ets')).pathExists;
  require(ets('services/FileService.ets')).pathExists = () => false;
  await assert.rejects(() => s.exportBookToDevice('b1'), /找不到原书文件/);
  require(ets('services/FileService.ets')).pathExists = originalPathExists;
  ok('exportBookToDevice uses source bytes via save picker with title+extension and handles missing');

  const { buildUserDataExport, isUserDataExport } = require(ets('services/UserDataService.ets'));
  const exported = buildUserDataExport(s.data, [], []);
  assert.ok(Array.isArray(exported.folders) && exported.folders.includes('轻 小说'));
  assert.strictEqual(exported.books.find(b => b.id === 'b3').group, '轻 小说');
  assert.strictEqual(isUserDataExport(exported), true);
  const oldBackup = JSON.parse(JSON.stringify(exported)); delete oldBackup.folders; oldBackup.books.forEach(b => delete b.group);
  assert.strictEqual(isUserDataExport(oldBackup), true);
  ok('user data export includes folders and per-book group; old backup objects remain valid');

  const index = fs.readFileSync(ets('pages/Index.ets'), 'utf8');
  const detail = fs.readFileSync(ets('components/BookDetailSheet.ets'), 'utf8');
  const app = fs.readFileSync(ets('services/AppService.ets'), 'utf8');
  assert.ok(index.includes('UNFILED_FILTER') && index.includes('＋新建文件夹') && index.includes('移动到文件夹') && index.includes('文件夹管理'));
  assert.ok(index.includes('this.openCreateFolder()') && index.includes('this.openRenameFolder(folder)') && index.includes('this.confirmDeleteFolder(folder)'));
  assert.ok(index.includes('this.moveSelectedTo(folder)') && index.includes('this.createAndMoveSelected()'));
  assert.ok(index.includes('this.exportSelectedBooks()') && index.includes('exportOverlay()') && index.includes('AppService.get().exportBookToDevice'));
  assert.ok(detail.includes("Text('文件夹')") && detail.includes('保存文件夹与标签') && detail.includes('exportBook()') &&
    detail.includes('this.actionButton(\'导出书本\'') && detail.includes('AppService.get().exportBookToDevice'));
  assert.ok(app.includes('base.folders = folders') && app.includes('groupFilter !== UNFILED_FILTER'));
  ok('Index/BookDetailSheet/AppService contain folder management, move and export UI wiring');
  console.log(JSON.stringify({ passed: checks.length, checks }));
})().catch(e => { console.error(e && e.stack || e); process.exit(1); });
