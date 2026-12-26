// Unit tests for the actual ArkTS TextRenderer and split planning modules.
// .ets files are transpiled with the hvigor-bundled TypeScript compiler.
// HarmonyOS-only parser registry/file services are replaced by tiny stubs
// because these tested modules are deliberately independent of them.
const fs = require('fs');
const path = require('path');
const Module = require('module');
const assert = require('assert');

const root = path.resolve(__dirname, '..');
const ts = require(path.join(root, '.toolchain', 'command-line-tools', 'hvigor', 'hvigor', 'node_modules', 'typescript'));
const ets = (rel) => path.join(root, 'entry', 'src', 'main', 'ets', rel);

function plainBlockText(block) {
  if (block.kind === 'image') return block.alt.length > 0 ? `[图片：${block.alt}]` : '[图片]';
  return block.spans.map(s => s.text).join('');
}
function stub(file, exports) {
  const filename = ets(file);
  const m = new Module(filename, module);
  m.filename = filename;
  m.loaded = true;
  m.exports = exports;
  require.cache[filename] = m;
  return exports;
}
stub('parser/ParserRegistry.ets', { formatDisplayName: (f) => String(f).toUpperCase() });
stub('parser/DocumentBuilder.ets', { plainBlockText });

const originalLoad = Module._load;
Module._load = function (request, parent, isMain) {
  if (request === '@kit.AbilityKit') return { common: {} };
  if (request === '@kit.CoreFileKit') return { fileIo: {}, fileUri: {}, picker: {} };
  if (request === '@kit.BasicServicesKit') return { BusinessError: class {}, cryptoFramework: {}, pasteboard: {} };
  if (request === '@kit.ArkTS') return { util: {} };
  if (request === '@kit.CryptoArchitectureKit') return { cryptoFramework: {} };
  if (request === '@kit.ArkData') return { preferences: {} };
  return originalLoad.apply(this, arguments);
};
require.extensions['.ets'] = function (module, filename) {
  const out = ts.transpileModule(fs.readFileSync(filename, 'utf8'), {
    compilerOptions: { module: ts.ModuleKind.CommonJS, target: ts.ScriptTarget.ES2020, esModuleInterop: true }
  });
  module._compile(out.outputText, filename);
};

const { defaultConversionOptions, defaultSplitOptions, NewlineMode, UnencodablePolicy } = require(ets('model/Options.ets'));
const { renderDocumentText, renderUnits, renderMetadataHeader, allDocumentUnits } = require(ets('convert/TextRenderer.ets'));
const { TxtConverter } = require(ets('convert/TxtConverter.ets'));
const { buildSplitDocumentModel, unitIndexForOffset, boundaryOffset } = require(ets('split/SplitDocumentModel.ets'));
const { SplitNodeGenerator } = require(ets('split/SplitNodeGenerator.ets'));
const { SplitNodeManager } = require(ets('split/SplitNodeManager.ets'));
const { planSplit } = require(ets('split/SplitPlanner.ets'));

let passed = 0;
function test(name, fn) {
  try { fn(); passed++; console.log('ok', name); }
  catch (e) { console.error('FAIL', name, e && e.stack || e); process.exitCode = 1; }
}
function span(kind, text, extra = {}) {
  return { kind, text, href: '', noteId: '', noteCandidate: false, targetChapter: -1, targetBlock: -1, ...extra };
}
function block(kind, spans, extra = {}) {
  return { kind, level: 0, spans, imageId: '', alt: '', anchorIds: [], ...extra };
}
function chapter(index, title, level, blocks) {
  return { index, title, level, blocks };
}
function sampleDoc(notes = [], noteSpanExtra = {}) {
  const ch1blocks = [
    block('heading', [span('text', '第一章')], { level: 1 }),
    block('paragraph', [
      span('text', '这是正文'), span('note', '[1]', { noteId: 'n1', ...noteSpanExtra }), span('text', '继续正文。')
    ]),
    block('paragraph', [span('text', 'A'.repeat(40))]),
    block('paragraph', [span('text', 'B'.repeat(40))])
  ];
  const ch2blocks = [
    block('heading', [span('text', '第二章')], { level: 1 }),
    block('paragraph', [span('text', 'C'.repeat(40))])
  ];
  return {
    metadata: { format: 'epub', title: '测试书', author: '作者', language: 'zh', description: '',
      publisher: '', identifier: '', coverPath: '', chapterCount: 2, wordCount: 0, imageCount: 0 },
    chapters: [chapter(0, '第一章', 1, ch1blocks), chapter(1, '第二章', 1, ch2blocks)],
    toc: [], notes, images: [], diagnostics: []
  };
}
const note = { id: 'n1', title: '注释 1', source: 'EPUB', body: '这是注释内容', citation: '[1]',
  chapterIndex: 0, blockIndex: 2 };
const noHeader = { ...defaultConversionOptions(), includeMetadata: false, includeToc: false };

test('note inline replaces marker at exact position', () => {
  const out = renderDocumentText(sampleDoc([note]), noHeader);
  assert(out.text.includes('这是正文（注：这是注释内容）继续正文。'));
  assert.strictEqual(out.unresolvedNotes, 0);
});
test('no-notes option removes marker and keeps body', () => {
  const out = renderDocumentText(sampleDoc([note]), { ...noHeader, includeNotes: false });
  assert(out.text.includes('这是正文继续正文。'));
  assert(!out.text.includes('（注：'));
});
test('ruby reading is inserted after its base text in full-width parentheses', () => {
  const doc = sampleDoc([note]);
  doc.chapters[0].blocks[1] = block('paragraph', [
    span('text', '这是'), span('text', '幻想杀手', { ruby: 'Imagine Breaker' }),
    span('text', '的力量。'), span('text', '世界', { ruby: '  World  ' }), span('text', '。')
  ]);
  const out = renderDocumentText(doc, noHeader);
  assert(out.text.includes('这是幻想杀手（Imagine Breaker）的力量。世界（World）。'));
  // The ruby reading must only be added once, not duplicate later text.
  assert.strictEqual(out.text.split('Imagine Breaker').length - 1, 1);
});
test('custom bracket style and long-note indentation', () => {
  const longNote = { ...note, body: '第一行\n第二行' };
  const opts = { ...noHeader, noteStyle: { kind: 'custom', openText: '[[注：', closeText: ']]' } };
  const out = renderDocumentText(sampleDoc([longNote]), opts);
  assert(out.text.includes('这是正文[[注：第一行\n    第二行]]继续正文。'));
});
test('unresolved note degrades to chapter-end block and is counted', () => {
  const out = renderDocumentText(sampleDoc([]), noHeader);
  assert(out.text.includes('[1]'));
  assert(out.text.includes('【注释】\n[1]（注释定位失败）'));
  assert.strictEqual(out.unresolvedNotes, 1);
});
test('chapter separator, metadata and TOC options', () => {
  const opts = { ...defaultConversionOptions(), includeMetadata: true, includeToc: true, chapterSeparator: '\n\n=====\n\n' };
  const out = renderDocumentText(sampleDoc([note]), opts);
  assert(out.text.startsWith('书名：测试书'));
  assert(out.text.includes('目录\n1. 第一章\n2. 第二章'));
  assert(out.text.includes('\n\n=====\n\n'));
});
test('image placeholder and empty note removal', () => {
  const doc = sampleDoc([]);
  doc.chapters[0].blocks.push(block('image', [], { imageId: 'img1', alt: '封面' }));
  doc.images.push({ id: 'img1', fileName: 'cover.png', originalHref: 'cover.png', path: '/x', mimeType: 'image/png',
    alt: '封面', width: 0, height: 0 });
  const out = renderDocumentText(doc, { ...noHeader, includeNotes: false });
  assert(out.text.includes('【图片：封面】'));
});
test('TXT converter consumes structured document, not UI', async () => {
  const out = await new TxtConverter().convert(sampleDoc([note]), noHeader);
  assert(out.text.includes('这是正文（注：这是注释内容）继续正文。'));
});

test('canonical model offsets are contiguous and unit count stable', () => {
  const doc = sampleDoc([note]);
  const model = buildSplitDocumentModel(doc, 'book');
  assert.strictEqual(model.units.length, 6);
  for (let i = 1; i < model.units.length; i++) {
    assert.strictEqual(model.units[i].startOffset, model.units[i - 1].endOffset + 1);
  }
  assert.strictEqual(boundaryOffset(model, 0), 0);
  assert.strictEqual(boundaryOffset(model, model.units.length), model.totalChars);
  assert.strictEqual(unitIndexForOffset(model, model.units[2].startOffset + 1, false), 2);
  assert.strictEqual(unitIndexForOffset(model, model.units[2].startOffset + 1, true), 3);
});
test('chapter nodes + mixed/free-only/mode-filtered splits are continuous', () => {
  const doc = sampleDoc([note]);
  const model = buildSplitDocumentModel(doc, 'book');
  const chapterNodes = SplitNodeGenerator.generateChapterNodes(doc, model);
  assert.deepStrictEqual(chapterNodes.map(n => n.unitIndex), [0, 4]);
  let config = { bookId: 'book', nodes: chapterNodes, updatedAt: 0 };
  let plan = planSplit(model, config, 'mixed');
  assert.deepStrictEqual(plan.sections.map(s => [s.startUnit, s.endUnit]), [[0, 4], [4, 6]]);
  assert.deepStrictEqual(plan.sections.flatMap(s => s.units.map(u => u.blockIndex)), [0, 1, 2, 3, 0, 1]);
  const free = SplitNodeGenerator.createFreeNodeAtBoundary(model, 2, '中段', 'keyword');
  config = SplitNodeManager.addNodes(config, [free]);
  plan = planSplit(model, config, 'mixed');
  assert.deepStrictEqual(plan.sections.map(s => [s.startUnit, s.endUnit]), [[0, 2], [2, 4], [4, 6]]);
  plan = planSplit(model, config, 'chapters');
  assert.deepStrictEqual(plan.sections.map(s => [s.startUnit, s.endUnit]), [[0, 4], [4, 6]]);
  plan = planSplit(model, config, 'free');
  assert.deepStrictEqual(plan.sections.map(s => [s.startUnit, s.endUnit]), [[0, 2], [2, 6]]);
  assert.strictEqual(plan.sections.flatMap(s => s.units).length, model.units.length);
});
test('keyword and regex generation and manager edits / merge / reorder', () => {
  const doc = sampleDoc([note]);
  const model = buildSplitDocumentModel(doc, 'book');
  let config = { bookId: 'book', nodes: SplitNodeGenerator.generateChapterNodes(doc, model), updatedAt: 0 };
  const keywordNodes = SplitNodeGenerator.generateKeywordNodes(model, 'BBBB', 'before', config.nodes.length);
  assert.strictEqual(keywordNodes.length, 1);
  assert.strictEqual(keywordNodes[0].unitIndex, 3);
  config = SplitNodeManager.addNodes(config, keywordNodes);
  const regexNodes = SplitNodeGenerator.generateRegexNodes(model, '^B+$', 'before', config.nodes.length);
  assert.strictEqual(regexNodes.length, 1);
  assert.strictEqual(regexNodes[0].unitIndex, 3);
  const fre = keywordNodes[0];
  config = SplitNodeManager.updateNode(config, fre.id, '改名', '备注', false);
  assert.strictEqual(SplitNodeManager.findNode(config, fre.id).title, '改名');
  assert.strictEqual(SplitNodeManager.findNode(config, fre.id).enabled, false);
  config = SplitNodeManager.toggleNode(config, fre.id);
  assert.strictEqual(SplitNodeManager.findNode(config, fre.id).enabled, true);
  const beforeOrder = config.nodes.find(n => n.id === fre.id).sortOrder;
  config = SplitNodeManager.moveNode(config, fre.id, -1);
  assert.notStrictEqual(SplitNodeManager.findNode(config, fre.id).sortOrder, beforeOrder);
  const planBefore = planSplit(model, config, 'mixed');
  assert.strictEqual(planBefore.sections.reduce((n, s) => n + s.units.length, 0), model.units.length);
  config = SplitNodeManager.mergeWithNext(config, 'chapter_0');
  const planAfter = planSplit(model, config, 'mixed');
  assert(planAfter.sections.length < planBefore.sections.length);
  assert.strictEqual(planAfter.sections.reduce((n, s) => n + s.units.length, 0), model.units.length);
});
test('periodic rules and chapter-level granularity', () => {
  const doc = sampleDoc([note]);
  const model = buildSplitDocumentModel(doc, 'book');
  const nodes = SplitNodeGenerator.generatePeriodicNodes(model, 1, true, '每段', 0);
  assert(nodes.length >= 3);
  for (const n of nodes) assert(n.unitIndex > 0 && n.unitIndex < model.units.length);
  const chapterNodes = SplitNodeGenerator.generateChapterNodes(doc, model);
  chapterNodes[1].level = 2;
  SplitNodeGenerator.applyLevelGranularity(chapterNodes, 1);
  assert.strictEqual(chapterNodes[0].enabled, true);
  assert.strictEqual(chapterNodes[1].enabled, false);
});
test('empty plan and all-disabled plan stay explicit', () => {
  const doc = sampleDoc([note]);
  const model = buildSplitDocumentModel(doc, 'book');
  let config = { bookId: 'book', nodes: [], updatedAt: 0 };
  let plan = planSplit(model, config, 'mixed');
  assert.strictEqual(plan.sections.length, 1);
  assert(plan.warnings.length > 0);
  assert.strictEqual(plan.sections[0].units.length, model.units.length);
  const emptyModel = buildSplitDocumentModel({ ...doc, chapters: [] }, 'empty');
  plan = planSplit(emptyModel, config, 'mixed');
  assert.strictEqual(plan.sections.length, 1);
  assert.strictEqual(plan.sections[0].isEmpty, true);
  assert.strictEqual(plan.emptyIntervalCount, 1);
});

console.log(JSON.stringify({ passed }));
if (process.exitCode) process.exit(process.exitCode);
