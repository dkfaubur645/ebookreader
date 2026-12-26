// Regression guards for the ArkUI partial-update bug that left option chips,
// toggles and dynamic setting button labels showing stale state, plus the
// narrow-viewport overflow fixes. State must be read inside the component's
// observer callback, not supplied as an already-evaluated @Builder parameter.
const fs = require('fs');
const path = require('path');
const assert = require('assert');
const root = path.resolve(__dirname, '..');
const read = (rel) => fs.readFileSync(path.join(root, 'entry/src/main/ets', rel), 'utf8');
const conv = read('pages/ConversionCenter.ets');
const split = read('pages/SplitDocument.ets');
const settings = read('pages/Settings.ets');
const panel = read('components/ReaderSettingsPanel.ets');
const index = read('pages/Index.ets');
const checks = [];
const ok = (name) => checks.push(name);
function bodyOf(src, marker, endMarker) {
  const a = src.indexOf(marker);
  assert.ok(a >= 0, 'missing ' + marker);
  const b = src.indexOf(endMarker, a + marker.length);
  assert.ok(b > a, 'missing end marker ' + endMarker);
  return src.slice(a, b);
}

const convChoice = bodyOf(conv, 'private choiceButton(label: string, group: number, value: string)', 'private choiceSelected');
assert.ok(convChoice.includes('.fontColor(this.choiceSelected(group, value)'));
assert.ok(convChoice.includes('.backgroundColor(this.choiceSelected(group, value)'));
assert.ok(convChoice.includes('.onClick(() => this.applyChoice(group, value))'));
assert.ok(!conv.includes('private choiceButton(label: string, selected: boolean'));
assert.ok(!/this\.choiceButton\([^\n]*(===|=>)/.test(conv), 'no state-derived/closure args to choiceButton');
assert.ok(!/this\.switchRow\([^\n]*=>/.test(conv), 'no onChange closure passed to switchRow');
assert.ok(conv.includes("Toggle({ type: ToggleType.Switch, isOn: this.switchValue(group) })"));
assert.ok(conv.includes('this.switchHint(group)'));
assert.ok(conv.includes('return this.outputEncoding === value;'));
ok('ConversionCenter chips read live state inside Button observers');
ok('ConversionCenter switches read live state and hint inside observers');
ok('ConversionCenter no selector state/callback is passed by value');

const splitChoice = bodyOf(split, 'private smallChoice(label: string, group: number, value: string)', 'private splitChoiceSelected');
assert.ok(splitChoice.includes('.fontColor(this.splitChoiceSelected(group, value)'));
assert.ok(splitChoice.includes('.onClick(() => this.applySplitChoice(group, value))'));
assert.ok(!split.includes('private smallChoice(label: string, selected: boolean'));
assert.ok(!/this\.smallChoice\([^\n]*(===|=>)/.test(split), 'no state-derived/closure args to smallChoice');
assert.ok(split.includes("Toggle({ type: ToggleType.Switch, isOn: this.splitSwitchValue(group) })"));
assert.ok(split.includes('this.applySplitChoice(group, value)') && split.includes('this.splitSwitchValue(group)'));
assert.ok(split.includes('return this.options.outputEncoding === value;'));
assert.ok(split.includes('return this.chapterLevel === Number(value);'));
ok('SplitDocument chips read live split option state inside Button observers');
ok('SplitDocument toggles read live options state');
ok('SplitDocument chapter-level choice uses group 7 live state');

assert.ok(settings.includes('private readerCycleLabel(kind: number): string'));
assert.ok(settings.includes('private readerCycleButton(kind: number)'));
assert.ok(settings.includes('Button(this.readerCycleLabel(kind))'));
assert.ok(settings.includes('this.readerCycleButton(0)') && settings.includes('this.readerCycleButton(1)') &&
  settings.includes('this.readerCycleButton(2)'));
assert.ok(!settings.includes('this.smallButton(`字体：'));
assert.ok(!settings.includes('this.smallButton(`对齐：'));
assert.ok(!settings.includes('this.smallButton(`翻页动画：'));
ok('Settings font/alignment/animation button labels are reactive');

assert.ok(panel.includes('private cycleLabel(kind: number): string'));
assert.ok(panel.includes('private cycleCompactButton(kind: number)'));
assert.ok(panel.includes('Button(this.cycleLabel(kind))'));
assert.ok(panel.includes('this.cycleCompactButton(0)') && panel.includes('this.cycleCompactButton(1)'));
assert.ok(!panel.includes('this.compactButton(`字体：'));
assert.ok(!panel.includes('this.compactButton(`对齐：'));
ok('ReaderSettingsPanel font/alignment button labels are reactive');

for (const [name, src] of [['ConversionCenter', conv], ['SplitDocument', split], ['Settings', settings],
  ['ReaderSettingsPanel', panel], ['Index', index]]) {
  assert.ok(!src.includes('ScrollDirection.Horizontal'), name + ' must not rely on clipped horizontal option strips');
}
assert.ok(conv.includes('Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start, alignItems: ItemAlign.Center })'));
assert.ok(split.includes('Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start, alignItems: ItemAlign.Center })'));
assert.ok(panel.includes('Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start, alignItems: ItemAlign.Center })'));
assert.ok(settings.includes('Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start, alignItems: ItemAlign.Center })'));
assert.ok(index.includes('Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start, alignItems: ItemAlign.Center })'));
ok('option strips use wrapping Flex instead of clipped horizontal Scroll');

const toggleBody = bodyOf(split, 'private async toggleEditEnabled(value: boolean)', 'private async deleteSelectedNode');
assert.ok(toggleBody.includes('SplitNodeManager.updateNode(this.config, this.selectedNodeId, this.editTitle,'));
assert.ok(toggleBody.includes('await this.commit(next);'));
assert.ok(toggleBody.includes("value ? '已启用该节点，立即生效' : '已禁用该节点，立即生效'"));
assert.ok(split.includes('this.toggleEditEnabled(value);'));
assert.ok(split.includes('切换开关会立即保存并刷新上方节点列表'));
ok('SplitDocument node enabled toggle persists immediately and refreshes list');
assert.ok(settings.includes('margin({ right: 8, bottom: 10 })'));
assert.ok(panel.includes('margin({ right: 8, bottom: 10 })'));
assert.ok(panel.includes('.margin({ right: 8, bottom: 10 })'));
ok('theme rows have vertical spacing after wrapping');

console.log(JSON.stringify({ passed: checks.length, checks }));
