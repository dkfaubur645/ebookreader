// Source-level regression guards for the image long-press flow. Device-side
// gesture arbitration and picker UI cannot run in Node; the real EPUB image
// extraction is separately asserted by tests/test-epub-images.cjs.
const fs = require('fs');
const path = require('path');
const assert = require('assert');
const root = path.resolve(__dirname, '..');
const read = (rel) => fs.readFileSync(path.join(root, 'entry/src/main/ets', rel), 'utf8');
const reader = read('pages/Reader.ets');
const sheet = read('components/ImageActionSheet.ets');
const viewer = read('components/ImageViewer.ets');
const checks = [];
const ok = (name) => checks.push(name);

assert.ok(reader.includes('.draggable(false)'), 'Image built-in drag is disabled');
assert.ok(reader.includes('.parallelGesture(LongPressGesture({ repeat: false, duration: 450 }).onAction(() => {'));
assert.ok(!/\.gesture\(LongPressGesture\(\)\.onAction\(\(\) => \{\s*this\.openImageSheetForBlock/.test(reader),
  'low-priority gesture must not remain on the image');
const lp = reader.indexOf('.parallelGesture(LongPressGesture({ repeat: false, duration: 450 })');
assert.ok(lp > 0 && reader.slice(lp, lp + 400).includes('this.openImageSheetForBlock(pageBlock.block);'));
ok('Image built-in drag disabled and long press uses parallelGesture');
ok('long press callback opens the image action sheet');
assert.ok(reader.includes('onClick(() => {\n          this.openImageSheetForBlock(pageBlock.block);\n        })'),
  'image caption provides a tap fallback to open the action sheet');
ok('image caption is a tap fallback');
assert.ok(sheet.includes('private handleAction(actionId: number): void {'));
for (const id of [0, 1, 2, 3, 4, 5, 6]) assert.ok(sheet.includes(`actionId === ${id}`));
for (const call of ['this.onSave()', 'this.onView()', 'this.onCopyInfo()', 'this.onCopyName()']) {
  assert.ok(sheet.includes(call));
}
assert.ok(sheet.includes('this.onSaveToAlbum()'));
assert.ok(sheet.includes('this.onShare()'));
assert.ok(sheet.includes("this.onUnavailable('当前版本未接入系统 OCR 文字识别。')"));
assert.ok(sheet.includes("this.menuRow('保存到相册'") && sheet.includes("this.menuRow('分享图片'"));
assert.ok(!sheet.includes('保存到相册（不可用）') && !sheet.includes('分享图片（不可用）'));
assert.ok(!sheet.includes('action: () => void'), 'no closure action parameter passes through @Builder');
for (const id of [0, 1, 2, 3, 4, 5, 6]) assert.ok(sheet.includes(`', ${id})`), 'menu row action id ' + id);
assert.ok(sheet.includes("this.menuRow('保存图片到文件'"));
assert.ok(sheet.includes("this.menuRow('查看大图'"));
assert.ok(sheet.includes("this.menuRow('复制图片信息/路径'"));
assert.ok(sheet.includes("this.menuRow('复制图片地址/文件名'"));
ok('menu dispatches explicit action ids to all callbacks');
ok('album/share dispatch real callbacks; OCR keeps its explicit unavailable message');
assert.ok(sheet.includes('Scroll() {') && sheet.includes(".constraintSize({ maxHeight: '92%' })"));
ok('menu is scrollable and constrained for short windows');
assert.ok(reader.includes('this.selectedImagePath = asset.path;') && reader.includes('this.imageSheetVisible = true;'));
assert.ok(reader.includes('saveExistingFileWithPicker(AppService.get().getContext(), this.selectedImagePath, name)'));
assert.ok(reader.includes('await copyTextToClipboard(text);'));
assert.ok(reader.includes("const value = this.selectedImageHref.startsWith('data:') ?"));
assert.ok(reader.includes('this.viewerPath = this.selectedImagePath;') && reader.includes('this.viewerVisible = true;'));
ok('save/view/copy handlers are wired to real services');
assert.ok(reader.includes('onSave: () => {') && reader.includes('onView: () => this.viewSelectedImage()') &&
  reader.includes('onCopyInfo: () => {') && reader.includes('onCopyName: () => {') &&
  reader.includes('onSaveToAlbum: () => {') && reader.includes('onShare: () => {'));
assert.ok(reader.includes('saveSelectedImageToAlbum') && reader.includes('shareSelectedImage') &&
  reader.includes("from '../services/ImageOutputService'"));
ok('Reader passes every action callback when constructing the sheet');
assert.ok(viewer.includes('private zoomBy(delta: number): void') && viewer.includes('private resetView(): void'));
assert.ok(viewer.includes('PanGesture()') && viewer.includes('.onClick(() => this.onClose())'));
assert.ok(viewer.includes("Button('－')") && viewer.includes("Button('＋')") && viewer.includes("Button('适应')"));
ok('ImageViewer provides zoom, fit, pan and close controls');
console.log(JSON.stringify({ passed: checks.length, checks }));
