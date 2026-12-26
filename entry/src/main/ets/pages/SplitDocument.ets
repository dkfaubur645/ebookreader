import { router, promptAction } from '@kit.ArkUI';
import { AppService } from '../services/AppService';
import {
  Annotation,
  BlockKind,
  Bookmark,
  CancelToken,
  PlainDocument
} from '../model/Models';
import { ReaderRouteParams, SplitRouteParams } from '../model/RouteParams';
import {
  ConflictPolicy,
  SplitConfig,
  SplitDocumentModel,
  SplitMode,
  SplitNode,
  SplitNodeType,
  SplitOptions,
  SplitSide,
  SplitUnit,
  cloneSplitConfig,
  cloneSplitOptions,
  defaultSplitOptions,
  splitModeLabel,
  splitSourceLabel
} from '../split/SplitModels';
import {
  buildSplitDocumentModel,
  contextSnippetAt,
  firstUnitOfChapter,
  unitIndexForOffset,
  unitTitleAt
} from '../split/SplitDocumentModel';
import { SplitNodeGenerator } from '../split/SplitNodeGenerator';
import { SplitNodeManager } from '../split/SplitNodeManager';
import { SplitExecutor } from '../split/SplitExecutor';
import {
  SplitFailure,
  SplitOutputFile,
  SplitPreview,
  SplitPreviewItem,
  SplitReport
} from '../split/SplitReport';
import { SplitPreviewDialog } from '../components/SplitPreviewDialog';
import {
  EncodingName,
  encodingLabel,
  outputEncodings,
  sourceEncodings
} from '../encoding/EncodingTypes';
import {
  NewlineMode,
  NoteStyle,
  NoteStyleKind,
  UnencodablePolicy,
  noteStyleFromKind
} from '../model/Options';
import {
  clamp,
  formatBytes,
  formatDate,
  snippet
} from '../common/Util';
import { describeError } from '../common/Errors';
import { plainBlockText } from '../parser/DocumentBuilder';
import { saveExistingFileWithPicker } from '../services/FileService';

function splitNoteKinds(): NoteStyleKind[] {
  return [NoteStyleKind.PARENTHESES, NoteStyleKind.BRACKET, NoteStyleKind.LENTICULAR,
    NoteStyleKind.CUSTOM];
}

function splitNoteLabel(kind: NoteStyleKind): string {
  if (kind === NoteStyleKind.PARENTHESES) {
    return '（注：…）';
  }
  if (kind === NoteStyleKind.BRACKET) {
    return '[注：…]';
  }
  if (kind === NoteStyleKind.LENTICULAR) {
    return '【注：…】';
  }
  return '自定义';
}

function splitPolicies(): UnencodablePolicy[] {
  return [UnencodablePolicy.REPLACE, UnencodablePolicy.SKIP, UnencodablePolicy.ERROR];
}

function splitPolicyLabel(policy: UnencodablePolicy): string {
  if (policy === UnencodablePolicy.SKIP) {
    return '跳过';
  }
  if (policy === UnencodablePolicy.ERROR) {
    return '报错中止';
  }
  return '替换为 ?';
}

function splitModes(): SplitMode[] {
  return [SplitMode.CHAPTERS, SplitMode.FREE, SplitMode.MIXED];
}

function splitConflicts(): ConflictPolicy[] {
  return [ConflictPolicy.APPEND, ConflictPolicy.OVERWRITE, ConflictPolicy.SKIP];
}

function splitConflictLabel(policy: ConflictPolicy): string {
  if (policy === ConflictPolicy.OVERWRITE) {
    return '覆盖';
  }
  if (policy === ConflictPolicy.SKIP) {
    return '跳过';
  }
  return '追加序号';
}

@Entry
@Component
struct SplitDocument {
  @State bookId: string = '';
  @State bookTitle: string = '';
  @State loading: boolean = true;
  @State errorText: string = '';
  @State nodes: SplitNode[] = [];
  @State selectedNodeId: string = '';
  @State editTitle: string = '';
  @State editNote: string = '';
  @State editEnabled: boolean = true;
  @State options: SplitOptions = defaultSplitOptions();
  @State creatorType: string = '';
  @State creatorText: string = '';
  @State creatorSide: string = SplitSide.BEFORE;
  @State manualPage: number = 0;
  @State chapterLevel: number = 1;
  @State bookmarks: Bookmark[] = [];
  @State annotations: Annotation[] = [];
  @State previewVisible: boolean = false;
  @State previewItems: SplitPreviewItem[] = [];
  @State previewWarnings: string[] = [];
  @State previewTotal: number = 0;
  @State previewEmpty: number = 0;
  @State previewUnitCount: number = 0;
  @State previewCharCount: number = 0;
  @State running: boolean = false;
  @State progressText: string = '';
  @State hasReport: boolean = false;
  @State reportSuccess: number = 0;
  @State reportFailure: number = 0;
  @State reportEmpty: number = 0;
  @State reportUnresolved: number = 0;
  @State reportBytes: number = 0;
  @State reportDir: string = '';
  @State reportEncoding: string = '';
  @State reportCancelled: boolean = false;
  @State reportOutputs: SplitOutputFile[] = [];
  @State reportFailures: SplitFailure[] = [];
  private document: PlainDocument | undefined = undefined;
  private model: SplitDocumentModel | undefined = undefined;
  private config: SplitConfig | undefined = undefined;
  private splitToken: CancelToken | undefined = undefined;
  private readerChapter: number = 0;
  private readerBlock: number = 0;

  aboutToAppear(): void {
    this.initialize();
  }

  onPageShow(): void {
    if (this.model !== undefined) {
      this.bookmarks = AppService.get().getBookmarks(this.bookId);
      this.annotations = AppService.get().getAnnotations(this.bookId);
    }
  }

  private async initialize(): Promise<void> {
    this.loading = true;
    this.errorText = '';
    try {
      const params = router.getParams() as SplitRouteParams;
      let id = '';
      if (params !== undefined && params !== null) {
        if (params.bookId !== undefined) {
          id = params.bookId;
        } else if (params.bookIds !== undefined && params.bookIds.length > 0) {
          id = params.bookIds[0];
        }
      }
      const app = AppService.get();
      if (id.length === 0 && app.getBooks().length > 0) {
        id = app.getBooks()[0].id;
      }
      const book = app.getBook(id);
      if (book === undefined) {
        this.errorText = '找不到要拆分的书籍，请先从书架或阅读器进入。';
        return;
      }
      this.bookId = book.id;
      this.bookTitle = book.title;
      this.bookmarks = app.getBookmarks(book.id);
      this.annotations = app.getAnnotations(book.id);
      this.options = await app.getSplitOptions();
      const doc = await app.getDocument(book);
      this.document = doc;
      this.model = buildSplitDocumentModel(doc, book.id);
      let config = await app.getSplitConfig(book.id);
      if (config === undefined) {
        config = await app.generateAutoSplitConfig(book, doc);
      }
      config = SplitNodeManager.refreshOffsets(config, this.model);
      await app.saveSplitConfig(config);
      this.applyConfig(config);
      if (params !== undefined && params !== null && params.chapterIndex !== undefined) {
        this.readerChapter = params.chapterIndex;
        this.readerBlock = params.blockIndex !== undefined ? params.blockIndex : 0;
      } else {
        this.readerChapter = book.lastChapter;
        this.readerBlock = book.lastBlock;
      }
    } catch (error) {
      this.errorText = describeError(error as Object);
    } finally {
      this.loading = false;
    }
  }

  private unitCount(): number {
    return this.model !== undefined ? this.model.units.length : 0;
  }

  private enabledCount(): number {
    return this.nodes.filter((node: SplitNode): boolean => node.enabled).length;
  }

  private findNode(nodeId: string): SplitNode | undefined {
    for (let i = 0; i < this.nodes.length; i++) {
      if (this.nodes[i].id === nodeId) {
        return this.nodes[i];
      }
    }
    return undefined;
  }

  private loadEditor(node: SplitNode | undefined): void {
    if (node === undefined) {
      this.selectedNodeId = '';
      this.editTitle = '';
      this.editNote = '';
      this.editEnabled = true;
      return;
    }
    this.selectedNodeId = node.id;
    this.editTitle = node.title;
    this.editNote = node.note;
    this.editEnabled = node.enabled;
  }

  private applyConfig(config: SplitConfig): void {
    this.config = SplitNodeManager.normalized(config);
    this.nodes = this.config.nodes;
    let selected = this.findNode(this.selectedNodeId);
    if (selected === undefined && this.nodes.length > 0) {
      selected = this.nodes[0];
    }
    this.loadEditor(selected);
  }

  private async commit(config: SplitConfig): Promise<void> {
    this.applyConfig(config);
    if (this.config !== undefined) {
      await AppService.get().saveSplitConfig(this.config);
    }
  }

  private selectNode(node: SplitNode): void {
    this.loadEditor(node);
  }

  private async saveNodeEdits(): Promise<void> {
    if (this.config === undefined || this.selectedNodeId.length === 0) {
      return;
    }
    const next = SplitNodeManager.updateNode(this.config, this.selectedNodeId, this.editTitle,
      this.editNote, this.editEnabled);
    await this.commit(next);
    promptAction.showToast({ message: '已保存节点修改' });
  }

  private async toggleEditEnabled(value: boolean): Promise<void> {
    this.editEnabled = value;
    if (this.config === undefined || this.selectedNodeId.length === 0) {
      return;
    }
    const selected = this.findNode(this.selectedNodeId);
    if (selected !== undefined && selected.enabled === value) {
      // The Toggle was synchronised programmatically (e.g. selecting another
      // node); there is no user change to persist.
      return;
    }
    const next = SplitNodeManager.updateNode(this.config, this.selectedNodeId, this.editTitle,
      this.editNote, value);
    try {
      await this.commit(next);
      promptAction.showToast({ message: value ? '已启用该节点，立即生效' : '已禁用该节点，立即生效' });
    } catch (error) {
      this.editEnabled = !value;
      promptAction.showToast({ message: `切换启用状态失败：${describeError(error as Object)}` });
    }
  }

  private async deleteSelectedNode(): Promise<void> {
    if (this.config === undefined || this.selectedNodeId.length === 0) {
      return;
    }
    const next = SplitNodeManager.removeNode(this.config, this.selectedNodeId);
    this.selectedNodeId = '';
    await this.commit(next);
  }

  private async moveSelected(delta: number): Promise<void> {
    if (this.config === undefined || this.selectedNodeId.length === 0) {
      return;
    }
    const next = SplitNodeManager.moveNode(this.config, this.selectedNodeId, delta);
    await this.commit(next);
  }

  private async mergeSelectedWithNext(): Promise<void> {
    if (this.config === undefined || this.selectedNodeId.length === 0) {
      return;
    }
    const next = SplitNodeManager.mergeWithNext(this.config, this.selectedNodeId);
    await this.commit(next);
    promptAction.showToast({ message: '已与后一个相邻区间合并（下一节点已禁用）' });
  }

  private async disableAllNodes(): Promise<void> {
    if (this.config === undefined) {
      return;
    }
    const next = cloneSplitConfig(this.config);
    for (let i = 0; i < next.nodes.length; i++) {
      next.nodes[i].enabled = false;
    }
    await this.commit(next);
    promptAction.showToast({ message: '已禁用全部节点（取消拆分）；再次启用节点即可恢复' });
  }

  private addCreatedNodes(created: SplitNode[]): void {
    if (this.config === undefined || this.model === undefined) {
      return;
    }
    const valid: SplitNode[] = [];
    for (let i = 0; i < created.length; i++) {
      if (created[i].unitIndex >= 0 && created[i].unitIndex < this.model.units.length) {
        valid.push(created[i]);
      }
    }
    if (valid.length === 0) {
      promptAction.showToast({ message: '没有可添加的拆分点（位置可能在文末或无匹配）' });
      return;
    }
    const next = SplitNodeManager.addNodes(this.config, valid);
    this.selectedNodeId = valid[valid.length - 1].id;
    this.commit(next);
    promptAction.showToast({ message: `已添加 ${valid.length} 个自由节点` });
  }

  private makeFreeAt(unitIndex: number, title: string, source: string, side: string,
    note: string = ''): void {
    if (this.model === undefined || unitIndex < 0 || unitIndex >= this.model.units.length) {
      promptAction.showToast({ message: '该位置在文末或无效，无法创建新的拆分区间' });
      return;
    }
    const node = SplitNodeGenerator.createFreeNodeAtBoundary(this.model, unitIndex, title, source, side, note);
    this.addCreatedNodes([node]);
  }

  private unitForSource(chapterIndex: number, blockIndex: number): number {
    if (this.model === undefined) {
      return 0;
    }
    for (let i = 0; i < this.model.units.length; i++) {
      const unit = this.model.units[i];
      if (unit.chapterIndex === chapterIndex && unit.blockIndex >= blockIndex) {
        return i;
      }
    }
    const first = firstUnitOfChapter(this.model, chapterIndex);
    return first >= 0 ? first : this.model.units.length;
  }

  private paragraphOrdinalUnit(ordinal: number): number {
    if (this.model === undefined || ordinal < 1) {
      return -1;
    }
    let count = 0;
    for (let i = 0; i < this.model.units.length; i++) {
      if (this.model.units[i].block.kind === BlockKind.PARAGRAPH) {
        count++;
        if (count === ordinal) {
          return this.model.units[i].unitIndex;
        }
      }
    }
    return -1;
  }

  private addReaderPositionNode(): void {
    if (this.model === undefined) {
      return;
    }
    const unitIndex = this.unitForSource(this.readerChapter, this.readerBlock);
    const boundary = this.creatorSide === SplitSide.AFTER ? unitIndex + 1 : unitIndex;
    this.makeFreeAt(boundary, `阅读位置：${unitTitleAt(this.model, Math.min(unitIndex,
      Math.max(0, this.model.units.length - 1)))}`, 'reader-position', this.creatorSide,
      `来自阅读位置：章节 ${this.readerChapter + 1}，块 ${this.readerBlock + 1}`);
  }

  private addFromBookmark(bookmark: Bookmark): void {
    if (this.model === undefined) {
      return;
    }
    const unitIndex = this.unitForSource(bookmark.chapterIndex, bookmark.blockIndex);
    this.makeFreeAt(unitIndex, `书签：${snippet(bookmark.chapterTitle, 22)}`, 'bookmark', SplitSide.BEFORE,
      `书签位置：第 ${bookmark.chapterIndex + 1} 章，块 ${bookmark.blockIndex + 1}；${snippet(bookmark.excerpt, 80)}`);
  }

  private addFromAnnotation(annotation: Annotation): void {
    if (this.model === undefined) {
      return;
    }
    const unitIndex = this.unitForSource(annotation.chapterIndex, annotation.blockIndex);
    this.makeFreeAt(unitIndex, `批注：${snippet(annotation.selectedText, 22)}`, 'annotation', SplitSide.BEFORE,
      `批注位置：第 ${annotation.chapterIndex + 1} 章，块 ${annotation.blockIndex + 1}；${snippet(annotation.note, 80)}`);
  }

  private addManualNode(unitIndex: number, side: string): void {
    if (this.model === undefined) {
      return;
    }
    const boundary = side === SplitSide.AFTER ? unitIndex + 1 : unitIndex;
    const titleUnit = Math.min(unitIndex, Math.max(0, this.model.units.length - 1));
    this.makeFreeAt(boundary, `手动：${unitTitleAt(this.model, titleUnit)}`, 'selection', side,
      `上下文：${contextSnippetAt(this.model, titleUnit, 1)}`);
  }

  private createFromInput(): void {
    if (this.model === undefined || this.config === undefined) {
      return;
    }
    const text = this.creatorText.trim();
    try {
      if (this.creatorType === 'keyword') {
        this.addCreatedNodes(SplitNodeGenerator.generateKeywordNodes(this.model, text, this.creatorSide,
          this.config.nodes.length));
      } else if (this.creatorType === 'regex') {
        this.addCreatedNodes(SplitNodeGenerator.generateRegexNodes(this.model, text, this.creatorSide,
          this.config.nodes.length));
      } else if (this.creatorType === 'periodic-paragraph' || this.creatorType === 'periodic-page') {
        const step = parseInt(text, 10);
        if (isNaN(step) || step < 1) {
          promptAction.showToast({ message: '请输入不小于 1 的整数间隔' });
          return;
        }
        const paragraphRule = this.creatorType === 'periodic-paragraph';
        this.addCreatedNodes(SplitNodeGenerator.generatePeriodicNodes(this.model, step, paragraphRule,
          paragraphRule ? `段落规则/每${step}段` : `分页规则/每${step}块`, this.config.nodes.length));
      } else if (this.creatorType === 'page') {
        const page = parseInt(text, 10);
        if (isNaN(page) || page < 1) {
          promptAction.showToast({ message: '请输入不小于 1 的页码' });
          return;
        }
        const offset = (page - 1) * 600;
        const unitIndex = unitIndexForOffset(this.model, offset, this.creatorSide === SplitSide.AFTER);
        this.makeFreeAt(unitIndex, `页码 ${page}`, 'page', this.creatorSide,
          `按约 600 字符/页估算，估算字符偏移 ${offset}，吸附到内容块 ${unitIndex} 的边界`);
      } else if (this.creatorType === 'offset') {
        const offset = parseInt(text, 10);
        if (isNaN(offset) || offset < 0) {
          promptAction.showToast({ message: '请输入不小于 0 的字符偏移' });
          return;
        }
        const unitIndex = unitIndexForOffset(this.model, offset, this.creatorSide === SplitSide.AFTER);
        this.makeFreeAt(unitIndex, `字符偏移 ${offset}`, 'offset', this.creatorSide,
          `原文规范字符偏移 ${offset}，吸附到内容块 ${unitIndex} 的边界`);
      } else if (this.creatorType === 'paragraph') {
        const ordinal = parseInt(text, 10);
        if (isNaN(ordinal) || ordinal < 1) {
          promptAction.showToast({ message: '请输入不小于 1 的段落序号' });
          return;
        }
        const unitIndex = this.paragraphOrdinalUnit(ordinal);
        if (unitIndex < 0) {
          promptAction.showToast({ message: '没有这个段落序号' });
          return;
        }
        const boundary = this.creatorSide === SplitSide.AFTER ? unitIndex + 1 : unitIndex;
        this.makeFreeAt(boundary, `段落序号 ${ordinal}`, 'paragraph', this.creatorSide,
          `第 ${ordinal} 个段落块，原始单元 ${unitIndex}`);
      }
    } catch (error) {
      promptAction.showToast({ message: describeError(error as Object) });
    }
  }

  private rebuildChapterNodes(level: number): void {
    if (this.config === undefined || this.model === undefined || this.document === undefined) {
      return;
    }
    const generated = SplitNodeGenerator.generateChapterNodes(this.document, this.model);
    SplitNodeGenerator.applyLevelGranularity(generated, level >= 99 ? 9 : level);
    const copy = cloneSplitConfig(this.config);
    copy.nodes = copy.nodes.filter((node: SplitNode): boolean => node.type === SplitNodeType.FREE)
      .concat(generated);
    this.selectedNodeId = '';
    this.commit(SplitNodeManager.normalized(copy));
    promptAction.showToast({ message: `已重建章节节点（${level >= 99 ? '全部层级' : '最多 ' + level + ' 级'}启用）` });
  }

  private manualUnits(): SplitUnit[] {
    if (this.model === undefined) {
      return [];
    }
    const start = this.manualPage * 20;
    return this.model.units.slice(start, Math.min(this.model.units.length, start + 20));
  }

  private manualMaxPage(): number {
    if (this.model === undefined) {
      return 0;
    }
    return Math.max(0, Math.ceil(this.model.units.length / 20) - 1);
  }

  private async openPreview(): Promise<void> {
    if (this.document === undefined || this.model === undefined || this.config === undefined) {
      return;
    }
    try {
      await AppService.get().saveSplitOptions(this.options);
      const preview: SplitPreview = SplitExecutor.preview(this.document, this.model, this.config, this.options);
      this.previewItems = preview.items;
      this.previewWarnings = preview.warnings;
      this.previewTotal = preview.totalFiles;
      this.previewEmpty = preview.emptyIntervals;
      this.previewUnitCount = preview.unitCount;
      this.previewCharCount = preview.charCount;
      this.previewVisible = true;
    } catch (error) {
      promptAction.showToast({ message: describeError(error as Object) });
    }
  }

  private fillReport(report: SplitReport): void {
    this.hasReport = true;
    this.reportSuccess = report.successCount;
    this.reportFailure = report.failureCount;
    this.reportEmpty = report.emptyIntervalCount;
    this.reportUnresolved = report.unresolvedNotes;
    this.reportBytes = report.totalBytes;
    this.reportDir = report.outputDir;
    this.reportEncoding = report.encoding;
    this.reportCancelled = report.cancelled;
    this.reportOutputs = report.outputs.slice();
    this.reportFailures = report.failures.slice();
  }

  private async runSplit(): Promise<void> {
    if (this.running || this.bookId.length === 0) {
      return;
    }
    this.previewVisible = false;
    this.running = true;
    this.progressText = '正在准备拆分…';
    const token = new CancelToken();
    this.splitToken = token;
    try {
      await AppService.get().saveSplitOptions(this.options);
      const report = await AppService.get().splitBook(this.bookId, this.options, token,
        (done: number, total: number, label: string) => {
          this.progressText = `${label}（${done}/${total}）`;
        });
      this.fillReport(report);
      promptAction.showToast({ message: `拆分完成：成功 ${report.successCount}，失败 ${report.failureCount}` });
    } catch (error) {
      promptAction.showToast({ message: describeError(error as Object) });
    } finally {
      this.running = false;
      this.splitToken = undefined;
    }
  }

  private cancelSplit(): void {
    if (this.splitToken !== undefined) {
      this.splitToken.cancel('用户取消拆分');
      this.progressText = '正在取消…';
    }
  }

  private async saveReportFile(path: string, fileName: string): Promise<void> {
    try {
      const uri = await saveExistingFileWithPicker(AppService.get().getContext(), path, fileName);
      if (uri.length > 0) {
        promptAction.showToast({ message: '已保存到所选位置' });
      }
    } catch (error) {
      promptAction.showToast({ message: `保存失败：${describeError(error as Object)}` });
    }
  }

  private async previewNodeInReader(): Promise<void> {
    if (this.model === undefined || this.model.units.length === 0) {
      return;
    }
    const node = this.findNode(this.selectedNodeId);
    if (node === undefined) {
      return;
    }
    const unitIndex = clamp(node.unitIndex, 0, this.model.units.length - 1);
    const unit = this.model.units[unitIndex];
    try {
      const params: ReaderRouteParams = {
        bookId: this.bookId,
        chapterIndex: unit.chapterIndex,
        blockIndex: unit.blockIndex
      };
      await router.pushUrl({ url: 'pages/Reader', params: params });
    } catch (error) {
      promptAction.showToast({ message: describeError(error as Object) });
    }
  }

  @Builder
  private sectionTitle(title: string, hint: string = '') {
    Column() {
      Text(title)
        .fontSize(15)
        .fontWeight(FontWeight.Bold)
        .fontColor('#3A2F2A')
        .width('100%')
      if (hint.length > 0) {
        Text(hint)
          .fontSize(11)
          .fontColor('#97877D')
          .lineHeight(17)
          .width('100%')
          .margin({ top: 2 })
      }
    }
    .alignItems(HorizontalAlign.Start)
    .width('100%')
    .margin({ bottom: 8 })
  }

  @Builder
  private smallChoice(label: string, group: number, value: string) {
    Button(label)
      .height(32)
      .fontSize(12)
      .fontColor(this.splitChoiceSelected(group, value) ? '#FFFFFF' : '#6E4E4F')
      .backgroundColor(this.splitChoiceSelected(group, value) ? '#8A6B86' : '#F4E8F0')
      .margin({ right: 7, bottom: 6 })
      .onClick(() => this.applySplitChoice(group, value))
  }

  // Read option state INSIDE the component observers. Passing `selected`/
  // `isOn` (and callbacks) as @Builder parameters leaves the UI on stale
  // values even after this.options changed, because ArkUI does not rerun an
  // unchanged ForEach/If generator when only a selected state changed.
  private splitChoiceSelected(group: number, value: string): boolean {
    if (group === 0) {
      return this.options.outputEncoding === value;
    }
    if (group === 1) {
      return this.options.sourceEncoding === value;
    }
    if (group === 2) {
      return this.options.newline === value;
    }
    if (group === 3) {
      return this.options.unencodablePolicy === value;
    }
    if (group === 4) {
      return this.options.noteStyle.kind === value;
    }
    if (group === 5) {
      return this.options.mode === value;
    }
    if (group === 6) {
      return this.options.conflictPolicy === value;
    }
    if (group === 7) {
      return this.chapterLevel === Number(value);
    }
    return false;
  }

  private applySplitChoice(group: number, value: string): void {
    if (group === 7) {
      this.chapterLevel = Number(value);
      return;
    }
    const next = cloneSplitOptions(this.options);
    if (group === 0) {
      next.outputEncoding = value as EncodingName;
      if (next.outputEncoding === EncodingName.UTF8_BOM) {
        next.includeBom = true;
      }
    } else if (group === 1) {
      next.sourceEncoding = value as EncodingName;
    } else if (group === 2) {
      next.newline = value as NewlineMode;
    } else if (group === 3) {
      next.unencodablePolicy = value as UnencodablePolicy;
    } else if (group === 4) {
      const kind = value as NoteStyleKind;
      next.noteStyle = noteStyleFromKind(kind,
        kind === NoteStyleKind.CUSTOM ? next.noteStyle.openText : '（注：',
        kind === NoteStyleKind.CUSTOM ? next.noteStyle.closeText : '）');
    } else if (group === 5) {
      next.mode = value as SplitMode;
    } else if (group === 6) {
      next.conflictPolicy = value as ConflictPolicy;
    }
    this.options = next;
  }

  private splitSwitchValue(group: number): boolean {
    if (group === 0) {
      return this.options.includeBom;
    }
    if (group === 1) {
      return this.options.includeMetadata;
    }
    if (group === 2) {
      return this.options.includeToc;
    }
    if (group === 3) {
      return this.options.includeNotes;
    }
    if (group === 4) {
      return this.options.keepChapterTitle;
    }
    return false;
  }

  private setSplitSwitch(group: number, value: boolean): void {
    const next = cloneSplitOptions(this.options);
    if (group === 0) {
      next.includeBom = value;
    } else if (group === 1) {
      next.includeMetadata = value;
    } else if (group === 2) {
      next.includeToc = value;
    } else if (group === 3) {
      next.includeNotes = value;
    } else if (group === 4) {
      next.keepChapterTitle = value;
    }
    this.options = next;
  }

  private blankLineCleanupLabel(): string {
    if (this.options.blankLineCleanupMode === 'all') {
      return '删除所有空行';
    }
    if (this.options.blankLineCleanupMode === 'limit') {
      return `每处最多保留 ${this.options.blankLineMaxConsecutive} 个空行`;
    }
    return '保留原有空行';
  }

  private setBlankLineCleanupMode(mode: string): void {
    const next = cloneSplitOptions(this.options);
    next.blankLineCleanupMode = mode;
    this.options = next;
  }

  private changeBlankLineLimit(delta: number): void {
    const next = cloneSplitOptions(this.options);
    next.blankLineMaxConsecutive = Math.max(0, Math.min(50,
      (typeof next.blankLineMaxConsecutive === 'number' ? next.blankLineMaxConsecutive : 1) + delta));
    this.options = next;
  }

  @Builder
  private switchRow(label: string, group: number) {
    Row() {
      Text(label)
        .fontSize(14)
        .fontColor('#3A302B')
        .layoutWeight(1)
      Toggle({ type: ToggleType.Switch, isOn: this.splitSwitchValue(group) })
        .onChange((value: boolean) => this.setSplitSwitch(group, value))
    }
    .width('100%')
    .height(40)
  }

  @Builder
  private creatorButton(label: string, creator: string) {
    Button(label)
      .height(32)
      .fontSize(12)
      .fontColor(this.creatorType === creator ? '#FFFFFF' : '#6E4E4F')
      .backgroundColor(this.creatorType === creator ? '#8A6B86' : '#F4E8F0')
      .margin({ right: 7, bottom: 6 })
      .onClick(() => {
        this.creatorType = creator;
        this.creatorText = '';
        this.manualPage = 0;
      })
  }

  @Builder
  private creatorPanel() {
    Column() {
      Row() {
        Text('在匹配位置之前拆分').fontSize(12).fontColor('#75675F').layoutWeight(1)
        Toggle({ type: ToggleType.Switch, isOn: this.creatorSide === SplitSide.AFTER })
          .onChange((isOn: boolean) => {
            this.creatorSide = isOn ? SplitSide.AFTER : SplitSide.BEFORE;
          })
        Text('之后拆分').fontSize(12).fontColor('#75675F').margin({ left: 6 })
      }
      .width('100%')
      .margin({ top: 4, bottom: 4 })

      if (this.creatorType === 'keyword' || this.creatorType === 'regex' ||
        this.creatorType === 'page' || this.creatorType === 'offset' ||
        this.creatorType === 'paragraph' || this.creatorType === 'periodic-paragraph' ||
        this.creatorType === 'periodic-page') {
        Text(this.creatorType === 'regex' ? '正则表达式（为每个匹配块添加拆分点，最多 300 个）' :
          this.creatorType === 'keyword' ? '关键词（为每个包含关键词的内容块添加拆分点）' :
            this.creatorType === 'page' ? '页码（按约 600 字符/页估算，自动吸附到段落块边界）' :
              this.creatorType === 'offset' ? '字符偏移（规范化纯文本偏移，自动吸附到段落块边界）' :
                this.creatorType === 'paragraph' ? '段落序号（从 1 开始的正文段落块序号）' :
                  '间隔（正整数）')
          .fontSize(12)
          .fontColor('#75675F')
          .width('100%')
          .margin({ bottom: 4 })
        Row({ space: 8 }) {
          TextInput({ text: this.creatorText, placeholder: this.creatorType === 'regex' ? '例如：第[一二三四五六七八九十]+章' :
            (this.creatorType === 'keyword' ? '例如：转折' : '输入数字') })
            .height(38)
            .fontSize(13)
            .layoutWeight(1)
            .onChange((value: string) => {
              this.creatorText = value;
            })
          Button('添加节点')
            .height(38)
            .fontSize(12)
            .backgroundColor('#8A6B86')
            .fontColor('#FFFFFF')
            .onClick(() => this.createFromInput())
        }
        .width('100%')
        Text(this.creatorType === 'periodic-paragraph' ? '每 N 个正文段落块生成一个拆分点。' :
          this.creatorType === 'periodic-page' ? '每 N 个内容块生成一个拆分点（分页规则近似）。' :
            '页码、偏移、段落序号均映射到完整内容块边界，不会在段落内部切断。')
          .fontSize(10)
          .fontColor('#97877D')
          .width('100%')
          .margin({ top: 5 })
      } else if (this.creatorType === 'reader-position') {
        Text(`当前阅读位置：第 ${this.readerChapter + 1} 章，块 ${this.readerBlock + 1}`)
          .fontSize(13)
          .fontColor('#4B3D37')
          .width('100%')
          .margin({ top: 4, bottom: 6 })
        Button('在当前位置添加拆分点')
          .height(36)
          .fontSize(12)
          .backgroundColor('#8A6B86')
          .fontColor('#FFFFFF')
          .onClick(() => this.addReaderPositionNode())
      } else if (this.creatorType === 'bookmark') {
        if (this.bookmarks.length === 0) {
          Text('当前书籍没有书签。').fontSize(13).fontColor('#8A7B72').margin({ top: 8 })
        } else {
          Column() {
            ForEach(this.bookmarks, (bookmark: Bookmark) => {
              Row() {
                Text(`${bookmark.chapterTitle} · ${snippet(bookmark.excerpt, 50)}`)
                  .fontSize(12)
                  .fontColor('#4B3D37')
                  .layoutWeight(1)
                  .maxLines(2)
                Button('添加')
                  .height(28)
                  .fontSize(11)
                  .backgroundColor('#8A6B86')
                  .fontColor('#FFFFFF')
                  .onClick(() => this.addFromBookmark(bookmark))
              }
              .width('100%')
              .margin({ top: 5 })
            }, (bookmark: Bookmark) => bookmark.id)
          }
          .width('100%')
        }
      } else if (this.creatorType === 'annotation') {
        if (this.annotations.length === 0) {
          Text('当前书籍没有批注。').fontSize(13).fontColor('#8A7B72').margin({ top: 8 })
        } else {
          Column() {
            ForEach(this.annotations, (annotation: Annotation) => {
              Row() {
                Text(`${snippet(annotation.selectedText, 48)}${annotation.note.length > 0 ? ' · ' + snippet(annotation.note, 28) : ''}`)
                  .fontSize(12)
                  .fontColor('#4B3D37')
                  .layoutWeight(1)
                  .maxLines(2)
                Button('添加')
                  .height(28)
                  .fontSize(11)
                  .backgroundColor('#8A6B86')
                  .fontColor('#FFFFFF')
                  .onClick(() => this.addFromAnnotation(annotation))
              }
              .width('100%')
              .margin({ top: 5 })
            }, (annotation: Annotation) => annotation.id)
          }
          .width('100%')
        }
      } else if (this.creatorType === 'selection') {
        Text(`手动浏览并选择段落位置（第 ${this.manualPage + 1}/${this.manualMaxPage() + 1} 页，每页最多 20 个内容块）`)
          .fontSize(12)
          .fontColor('#75675F')
          .width('100%')
        ForEach(this.manualUnits(), (unit: SplitUnit) => {
          Row() {
            Text(`${unit.unitIndex + 1}. ${snippet(plainBlockText(unit.block), 50)}`)
              .fontSize(12)
              .fontColor('#4B3D37')
              .layoutWeight(1)
              .maxLines(2)
            Button('前')
              .height(28)
              .fontSize(11)
              .backgroundColor('#F1E4DE')
              .fontColor('#6E4E4F')
              .margin({ left: 4 })
              .onClick(() => this.addManualNode(unit.unitIndex, SplitSide.BEFORE))
            Button('后')
              .height(28)
              .fontSize(11)
              .backgroundColor('#F1E4DE')
              .fontColor('#6E4E4F')
              .margin({ left: 4 })
              .onClick(() => this.addManualNode(unit.unitIndex, SplitSide.AFTER))
          }
          .width('100%')
          .margin({ top: 5 })
        }, (unit: SplitUnit) => `${unit.unitIndex}`)
        Row() {
          Button('上一页')
            .height(30)
            .fontSize(11)
            .backgroundColor('#F1E4DE')
            .fontColor('#6E4E4F')
            .enabled(this.manualPage > 0)
            .onClick(() => {
              this.manualPage = Math.max(0, this.manualPage - 1);
            })
          Button('下一页')
            .height(30)
            .fontSize(11)
            .backgroundColor('#F1E4DE')
            .fontColor('#6E4E4F')
            .margin({ left: 8 })
            .enabled(this.manualPage < this.manualMaxPage())
            .onClick(() => {
              this.manualPage = Math.min(this.manualMaxPage(), this.manualPage + 1);
            })
        }
        .width('100%')
        .margin({ top: 8 })
      }
    }
    .width('100%')
    .padding(10)
    .backgroundColor('#FBF7FA')
    .borderRadius(10)
    .margin({ top: 2 })
  }

  @Builder
  private optionHeader() {
    Column() {
      this.sectionTitle('拆分输出选项', '与转换选项共用编码、BOM、换行、不可编码策略与注释内联规则')
      Text('输出编码')
        .fontSize(12)
        .fontColor('#75675F')
        .width('100%')
      Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start, alignItems: ItemAlign.Center }) {
        ForEach(outputEncodings(), (encoding: EncodingName) => {
          this.smallChoice(encodingLabel(encoding), 0, encoding)
        }, (encoding: EncodingName) => encoding)
      }
      .width('100%')
      .margin({ top: 4 })
      Text('源编码')
        .fontSize(12)
        .fontColor('#75675F')
        .width('100%')
      Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start, alignItems: ItemAlign.Center }) {
        ForEach(sourceEncodings(), (encoding: EncodingName) => {
          this.smallChoice(encodingLabel(encoding), 1, encoding)
        }, (encoding: EncodingName) => encoding)
      }
      .width('100%')
      .margin({ top: 4 })
      this.switchRow('输出 BOM', 0)
      Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start, alignItems: ItemAlign.Center }) {
        this.smallChoice('换行 LF', 2, NewlineMode.LF)
        this.smallChoice('换行 CRLF', 2, NewlineMode.CRLF)
      }
      .width('100%')
      Text('不可编码字符')
        .fontSize(12)
        .fontColor('#75675F')
        .width('100%')
      Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start, alignItems: ItemAlign.Center }) {
        ForEach(splitPolicies(), (policy: UnencodablePolicy) => {
          this.smallChoice(splitPolicyLabel(policy), 3, policy)
        }, (policy: UnencodablePolicy) => policy)
      }
      .width('100%')
      this.switchRow('包含书名/作者等元数据', 1)
      this.switchRow('包含目录', 2)
      this.switchRow('包含注释（默认内联到原注释标记位置）', 3)
      Text(`空行清理：${this.blankLineCleanupLabel()}`)
        .fontSize(12)
        .fontColor('#75675F')
        .width('100%')
        .margin({ top: 4 })
      Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start, alignItems: ItemAlign.Center }) {
        Button('保留空行')
          .height(30)
          .fontSize(11)
          .backgroundColor(this.options.blankLineCleanupMode === 'keep' ||
            (this.options.blankLineCleanupMode !== 'all' && this.options.blankLineCleanupMode !== 'limit') ?
            '#A96068' : '#F1E4DE')
          .fontColor(this.options.blankLineCleanupMode === 'keep' ||
            (this.options.blankLineCleanupMode !== 'all' && this.options.blankLineCleanupMode !== 'limit') ?
            '#FFFFFF' : '#6E4E4F')
          .margin({ right: 6, bottom: 4 })
          .onClick(() => this.setBlankLineCleanupMode('keep'))
        Button('删除所有空行')
          .height(30)
          .fontSize(11)
          .backgroundColor(this.options.blankLineCleanupMode === 'all' ? '#A96068' : '#F1E4DE')
          .fontColor(this.options.blankLineCleanupMode === 'all' ? '#FFFFFF' : '#6E4E4F')
          .margin({ right: 6, bottom: 4 })
          .onClick(() => this.setBlankLineCleanupMode('all'))
        Button('限制连续空行')
          .height(30)
          .fontSize(11)
          .backgroundColor(this.options.blankLineCleanupMode === 'limit' ? '#A96068' : '#F1E4DE')
          .fontColor(this.options.blankLineCleanupMode === 'limit' ? '#FFFFFF' : '#6E4E4F')
          .margin({ right: 6, bottom: 4 })
          .onClick(() => this.setBlankLineCleanupMode('limit'))
        if (this.options.blankLineCleanupMode === 'limit') {
          Button('空行上限 －')
            .height(30)
            .fontSize(11)
            .backgroundColor('#F1E4DE')
            .fontColor('#6E4E4F')
            .margin({ right: 6, bottom: 4 })
            .onClick(() => this.changeBlankLineLimit(-1))
          Button('空行上限 ＋')
            .height(30)
            .fontSize(11)
            .backgroundColor('#F1E4DE')
            .fontColor('#6E4E4F')
            .margin({ right: 6, bottom: 4 })
            .onClick(() => this.changeBlankLineLimit(1))
        }
      }
      .width('100%')
      Text('只清理本次拆分输出的 TXT，不改原书、书签、批注或拆分节点边界。')
        .fontSize(11)
        .fontColor('#95857C')
        .width('100%')
        .margin({ bottom: 4 })
      Text('注释括号样式')
        .fontSize(12)
        .fontColor('#75675F')
        .width('100%')
      Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start, alignItems: ItemAlign.Center }) {
        ForEach(splitNoteKinds(), (kind: NoteStyleKind) => {
          this.smallChoice(splitNoteLabel(kind), 4, kind)
        }, (kind: NoteStyleKind) => kind)
      }
      .width('100%')
      if (this.options.noteStyle.kind === NoteStyleKind.CUSTOM) {
        Row({ space: 8 }) {
          TextInput({ text: this.options.noteStyle.openText, placeholder: '注释前缀' })
            .height(36)
            .fontSize(12)
            .layoutWeight(1)
            .onChange((value: string) => {
              const next = cloneSplitOptions(this.options);
              next.noteStyle.kind = NoteStyleKind.CUSTOM;
              next.noteStyle.openText = value;
              this.options = next;
            })
          TextInput({ text: this.options.noteStyle.closeText, placeholder: '注释后缀' })
            .height(36)
            .fontSize(12)
            .layoutWeight(1)
            .onChange((value: string) => {
              const next = cloneSplitOptions(this.options);
              next.noteStyle.kind = NoteStyleKind.CUSTOM;
              next.noteStyle.closeText = value;
              this.options = next;
            })
        }
        .width('100%')
        .margin({ top: 4 })
      }
      Text('章节分隔符（前后自动补空行）')
        .fontSize(12)
        .fontColor('#75675F')
        .width('100%')
        .margin({ top: 4 })
      TextInput({ text: this.options.chapterSeparator.replace(/^\n+|\n+$/g, ''), placeholder: '────────' })
        .height(36)
        .fontSize(12)
        .margin({ top: 3 })
        .onChange((value: string) => {
          const next = cloneSplitOptions(this.options);
          next.chapterSeparator = value.trim().length > 0 ? `\n\n${value.trim()}\n\n` : '\n\n';
          this.options = next;
        })
      Text('拆分模式')
        .fontSize(12)
        .fontColor('#75675F')
        .width('100%')
        .margin({ top: 6 })
      Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start, alignItems: ItemAlign.Center }) {
        ForEach(splitModes(), (mode: SplitMode) => {
          this.smallChoice(splitModeLabel(mode), 5, mode)
        }, (mode: SplitMode) => mode)
      }
      .width('100%')
      this.switchRow('拆分文件开头保留章节标题', 4)
      Text('文件命名模板：{title} 书名，{author} 作者，{index} 序号，{node} 节点标题，{date} 日期')
        .fontSize(11)
        .fontColor('#75675F')
        .lineHeight(17)
        .width('100%')
      TextInput({ text: this.options.namingTemplate, placeholder: '{title}_{index}_{node}' })
        .height(36)
        .fontSize(12)
        .margin({ top: 3 })
        .onChange((value: string) => {
          const next = cloneSplitOptions(this.options);
          next.namingTemplate = value;
          this.options = next;
        })
      Text('文件名冲突处理')
        .fontSize(12)
        .fontColor('#75675F')
        .width('100%')
        .margin({ top: 6 })
      Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start, alignItems: ItemAlign.Center }) {
        ForEach(splitConflicts(), (policy: ConflictPolicy) => {
          this.smallChoice(splitConflictLabel(policy), 6, policy)
        }, (policy: ConflictPolicy) => policy)
      }
      .width('100%')
    }
  }

  @Builder
  private nodeRow(node: SplitNode) {
    Column() {
      Row() {
        Text(node.enabled ? '●' : '○')
          .fontSize(12)
          .fontColor(node.enabled ? '#8A6B86' : '#BEB0BA')
        Text(node.title)
          .fontSize(13)
          .fontWeight(this.selectedNodeId === node.id ? FontWeight.Bold : FontWeight.Normal)
          .fontColor('#3E322D')
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
          .margin({ left: 6 })
        Text(node.type === SplitNodeType.CHAPTER ? `章节 L${node.level}` : '自由')
          .fontSize(10)
          .fontColor('#8A6B86')
      }
      .width('100%')
      Text(`${splitSourceLabel(node.source)} · 单元 ${node.unitIndex + 1} · 字符 ${node.startOffset}–${node.endOffset}${node.enabled ? '' : ' · 已禁用'}`)
        .fontSize(10)
        .fontColor('#97877D')
        .width('100%')
        .margin({ top: 3 })
      Text(`上下文：${this.model !== undefined ? contextSnippetAt(this.model, node.unitIndex, 1) : ''}`)
        .fontSize(11)
        .fontColor('#75675F')
        .lineHeight(17)
        .width('100%')
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .margin({ top: 3 })
    }
    .width('100%')
    .padding(10)
    .backgroundColor(this.selectedNodeId === node.id ? '#F2E9F1' : '#FFFBF7')
    .borderRadius(10)
    .border({ width: 1, color: this.selectedNodeId === node.id ? '#C3A9C0' : '#EFE2DA' })
    .margin({ bottom: 6 })
    .onClick(() => this.selectNode(node))
  }

  @Builder
  private reportCard() {
    Column() {
      this.sectionTitle(`拆分报告${this.reportCancelled ? '（已取消）' : ''}`)
      Text(`成功 ${this.reportSuccess} · 失败 ${this.reportFailure} · 空区间 ${this.reportEmpty} · 注释定位失败 ${this.reportUnresolved}`)
        .fontSize(13)
        .fontColor('#4B3D37')
        .width('100%')
      Text(`编码 ${this.reportEncoding} · 总大小 ${formatBytes(this.reportBytes)} · 输出目录 ${this.reportDir}`)
        .fontSize(11)
        .fontColor('#7D6C63')
        .lineHeight(18)
        .width('100%')
        .margin({ top: 4 })
      ForEach(this.reportOutputs, (output: SplitOutputFile, index: number) => {
        Row() {
          Column() {
            Text(output.fileName)
              .fontSize(12)
              .fontColor('#4B3D37')
              .width('100%')
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(`${formatBytes(output.size)} · ${output.startOffset}–${output.endOffset} 字符 · 注释定位失败 ${output.unresolvedNotes}`)
              .fontSize(10)
              .fontColor('#8A7B72')
              .width('100%')
              .margin({ top: 1 })
          }
          .layoutWeight(1)
          Button('保存到文件')
            .height(28)
            .fontSize(11)
            .backgroundColor('#F1E4DE')
            .fontColor('#6E4E4F')
            .onClick(() => this.saveReportFile(output.path, output.fileName))
        }
        .width('100%')
        .margin({ top: 6 })
      }, (output: SplitOutputFile, index: number) => `${index}_${output.path}`)
      ForEach(this.reportFailures, (failure: SplitFailure) => {
        Text(`失败：${failure.nodeTitle} — ${failure.message}`)
          .fontSize(11)
          .fontColor('#B0434D')
          .width('100%')
          .margin({ top: 3 })
      }, (failure: SplitFailure, index: number) => `${index}_${failure.index}_${failure.message}`)
    }
    .width('100%')
    .padding(14)
    .backgroundColor('#FFFBF7')
    .borderRadius(16)
    .margin({ bottom: 12 })
  }

  build() {
    Stack() {
      Column() {
        Row() {
          Button('返回')
            .height(34)
            .fontSize(13)
            .backgroundColor('#F0E2DB')
            .fontColor('#71585A')
            .onClick(() => {
              router.back();
            })
          Column() {
            Text('拆分文档')
              .fontSize(19)
              .fontWeight(FontWeight.Bold)
              .fontColor('#3A2F2A')
            Text(this.bookTitle.length > 0 ? this.bookTitle : '按节点拆分为多个 TXT')
              .fontSize(11)
              .fontColor('#95847A')
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .margin({ top: 2 })
          }
          .alignItems(HorizontalAlign.Start)
          .margin({ left: 12 })
          .layoutWeight(1)
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 14, bottom: 10 })

        if (this.loading) {
          Column() {
            LoadingProgress().width(40).height(40).color('#8A6B86')
            Text('正在解析书籍与拆分节点…').fontSize(14).fontColor('#7C6B62').margin({ top: 8 })
          }
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
        } else if (this.errorText.length > 0) {
          Column() {
            Text('无法打开拆分文档').fontSize(19).fontWeight(FontWeight.Bold).fontColor('#3A2F2A')
            Text(this.errorText).fontSize(14).fontColor('#8C5C64').lineHeight(22)
              .textAlign(TextAlign.Center).margin({ top: 8, left: 24, right: 24 })
            Button('返回').height(38).backgroundColor('#F0E2DB').fontColor('#6E4E4F').margin({ top: 16 })
              .onClick(() => {
                router.back();
              })
          }
          .layoutWeight(1)
          .justifyContent(FlexAlign.Center)
        } else {
          Scroll() {
            Column() {
              Column() {
                Text(`共 ${this.unitCount()} 个内容块 · ${this.nodes.length} 个拆分节点 · 启用 ${this.enabledCount()} 个`)
                  .fontSize(13)
                  .fontColor('#4B3D37')
                  .width('100%')
                Text('执行时始终按文档位置排序；节点列表顺序仅影响同位置节点的命名优先级，不会重排正文。所有拆分点吸附到内容块边界，相邻区间连续且不重叠。')
                  .fontSize(11)
                  .fontColor('#8A7B72')
                  .lineHeight(18)
                  .width('100%')
                  .margin({ top: 5 })
                Row({ space: 8 }) {
                  Button('预览拆分')
                    .layoutWeight(1)
                    .height(38)
                    .fontSize(13)
                    .backgroundColor('#F1E4DE')
                    .fontColor('#6E4E4F')
                    .onClick(() => this.openPreview())
                  Button(this.running ? '拆分中…' : '执行拆分')
                    .layoutWeight(1)
                    .height(38)
                    .fontSize(13)
                    .backgroundColor('#8A6B86')
                    .fontColor('#FFFFFF')
                    .enabled(!this.running)
                    .onClick(() => {
                      this.openPreview();
                    })
                  if (this.running) {
                    Button('取消')
                      .height(38)
                      .fontSize(12)
                      .backgroundColor('#F7E5E1')
                      .fontColor('#A44750')
                      .onClick(() => this.cancelSplit())
                  }
                }
                .width('100%')
                .margin({ top: 10 })
                if (this.running) {
                  Text(this.progressText).fontSize(11).fontColor('#7C6B62').width('100%').margin({ top: 6 })
                }
              }
              .width('100%')
              .padding(14)
              .backgroundColor('#FFFBF7')
              .borderRadius(16)
              .margin({ bottom: 12 })

              Column() {
                this.sectionTitle('自动生成章节节点', '按目录/标题层级生成；会替换既有章节节点，保留自由节点')
                Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start, alignItems: ItemAlign.Center }) {
                  this.smallChoice('一级目录', 7, '1')
                  this.smallChoice('二级', 7, '2')
                  this.smallChoice('三级', 7, '3')
                  this.smallChoice('全部层级', 7, '99')
                }
                .width('100%')
                Button('从目录/标题重建章节节点')
                  .height(36)
                  .fontSize(12)
                  .backgroundColor('#8A6B86')
                  .fontColor('#FFFFFF')
                  .onClick(() => this.rebuildChapterNodes(this.chapterLevel))
                Text('无目录的 TXT 可在下方“正则/关键词/规则”中按章节标题正则、段落或分页规则生成自由节点。')
                  .fontSize(11)
                  .fontColor('#8A7B72')
                  .lineHeight(17)
                  .width('100%')
                  .margin({ top: 6 })
              }
              .width('100%')
              .padding(14)
              .backgroundColor('#FFFBF7')
              .borderRadius(16)
              .margin({ bottom: 12 })

              Column() {
                this.sectionTitle('添加自由拆分节点', '支持阅读位置、关键词、正则、页码、字符偏移、段落序号、书签、批注、手动选择与规则生成')
                Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start, alignItems: ItemAlign.Center }) {
                    this.creatorButton('阅读位置', 'reader-position')
                    this.creatorButton('关键词', 'keyword')
                    this.creatorButton('正则（多个）', 'regex')
                    this.creatorButton('页码', 'page')
                    this.creatorButton('字符偏移', 'offset')
                    this.creatorButton('段落序号', 'paragraph')
                    this.creatorButton('书签', 'bookmark')
                    this.creatorButton('批注', 'annotation')
                    this.creatorButton('手动选择段落', 'selection')
                    this.creatorButton('每 N 段规则', 'periodic-paragraph')
                    this.creatorButton('每 N 块分页规则', 'periodic-page')
                }
                .width('100%')
                if (this.creatorType.length > 0) {
                  this.creatorPanel()
                } else {
                  Text('选择一个创建方式后，会在此处显示输入框或候选位置。')
                    .fontSize(12)
                    .fontColor('#8A7B72')
                    .margin({ top: 4 })
                }
              }
              .width('100%')
              .padding(14)
              .backgroundColor('#FFFBF7')
              .borderRadius(16)
              .margin({ bottom: 12 })

              Column() {
                this.sectionTitle('拆分节点', '点击节点可编辑；支持启用切换、重命名、备注、上下移动、删除、与后一段合并')
                if (this.nodes.length === 0) {
                  Text('还没有拆分节点。可在上方自动生成章节节点或添加自由节点；没有启用节点时会生成一个全文 TXT 并警告。')
                    .fontSize(13)
                    .fontColor('#8A7B72')
                    .lineHeight(20)
                    .width('100%')
                } else {
                  List({ space: 0 }) {
                    ForEach(this.nodes, (node: SplitNode) => {
                      ListItem() {
                        this.nodeRow(node)
                      }
                    }, (node: SplitNode) => `${node.id}_${node.enabled}_${node.sortOrder}_${node.title}`)
                  }
                  .height(285)
                  .width('100%')
                  .scrollBar(BarState.Auto)
                }

                if (this.selectedNodeId.length > 0) {
                  Column() {
                    Text(`编辑节点：${this.selectedNodeId}`)
                      .fontSize(13)
                      .fontWeight(FontWeight.Medium)
                      .fontColor('#4B3D37')
                      .width('100%')
                    TextInput({ text: this.editTitle, placeholder: '节点标题（用于文件名）' })
                      .height(36)
                      .fontSize(12)
                      .margin({ top: 6 })
                      .onChange((value: string) => {
                        this.editTitle = value;
                      })
                    TextInput({ text: this.editNote, placeholder: '备注（例如：在这里拆出番外）' })
                      .height(36)
                      .fontSize(12)
                      .margin({ top: 6 })
                      .onChange((value: string) => {
                        this.editNote = value;
                      })
                    Row() {
                      Text('启用节点')
                        .fontSize(13)
                        .fontColor('#3A302B')
                        .layoutWeight(1)
                      Toggle({ type: ToggleType.Switch, isOn: this.editEnabled })
                        .onChange((value: boolean) => {
                          this.toggleEditEnabled(value);
                        })
                    }
                    .width('100%')
                    .height(40)
                    Text('切换开关会立即保存并刷新上方节点列表；标题/备注修改请点击“保存修改”。')
                      .fontSize(11)
                      .fontColor('#8A7B72')
                      .lineHeight(17)
                      .width('100%')
                      .margin({ bottom: 4 })
                    Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start, alignItems: ItemAlign.Center }) {
                      Button('保存修改')
                        .height(32)
                        .fontSize(11)
                        .backgroundColor('#8A6B86')
                        .fontColor('#FFFFFF')
                        .onClick(() => this.saveNodeEdits())
                        .margin({ right: 6, bottom: 6 })
                      Button('上移')
                        .height(32)
                        .fontSize(11)
                        .backgroundColor('#F1E4DE')
                        .fontColor('#6E4E4F')
                        .onClick(() => this.moveSelected(-1))
                        .margin({ right: 6, bottom: 6 })
                      Button('下移')
                        .height(32)
                        .fontSize(11)
                        .backgroundColor('#F1E4DE')
                        .fontColor('#6E4E4F')
                        .onClick(() => this.moveSelected(1))
                        .margin({ right: 6, bottom: 6 })
                      Button('删除')
                        .height(32)
                        .fontSize(11)
                        .backgroundColor('#F7E5E1')
                        .fontColor('#A44750')
                        .onClick(() => this.deleteSelectedNode())
                      .margin({ right: 6, bottom: 6 })
                    }
                    .width('100%')
                    .margin({ top: 4 })
                    Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start, alignItems: ItemAlign.Center }) {
                      Button('与后一段合并')
                        .height(32)
                        .fontSize(11)
                        .backgroundColor('#F1E4DE')
                        .fontColor('#6E4E4F')
                        .onClick(() => this.mergeSelectedWithNext())
                        .margin({ right: 6, bottom: 6 })
                      Button('在阅读器中预览位置')
                        .height(32)
                        .fontSize(11)
                        .backgroundColor('#F1E4DE')
                        .fontColor('#6E4E4F')
                        .onClick(() => this.previewNodeInReader())
                        .margin({ right: 6, bottom: 6 })
                      Button('禁用全部节点')
                        .height(32)
                        .fontSize(11)
                        .backgroundColor('#F7E5E1')
                        .fontColor('#A44750')
                        .onClick(() => this.disableAllNodes())
                      .margin({ right: 6, bottom: 6 })
                    }
                    .width('100%')
                    .margin({ top: 6 })
                  }
                  .width('100%')
                  .padding(10)
                  .backgroundColor('#FBF7FA')
                  .borderRadius(10)
                  .margin({ top: 8 })
                }
              }
              .width('100%')
              .padding(14)
              .backgroundColor('#FFFBF7')
              .borderRadius(16)
              .margin({ bottom: 12 })

              Column() {
                this.optionHeader()
              }
              .width('100%')
              .padding(14)
              .backgroundColor('#FFFBF7')
              .borderRadius(16)
              .margin({ bottom: 12 })

              if (this.hasReport) {
                this.reportCard()
              }
            }
            .width('100%')
            .padding({ left: 16, right: 16, top: 4, bottom: 22 })
          }
          .layoutWeight(1)
          .scrollBar(BarState.Auto)
        }
      }
      .width('100%')
      .height('100%')
      .backgroundColor('#F7F0E9')

      if (this.previewVisible) {
        SplitPreviewDialog({
          visible: true,
          items: this.previewItems,
          warnings: this.previewWarnings,
          totalFiles: this.previewTotal,
          emptyIntervals: this.previewEmpty,
          unitCount: this.previewUnitCount,
          charCount: this.previewCharCount,
          onCancel: () => {
            this.previewVisible = false;
          },
          onConfirm: () => {
            this.runSplit();
          }
        })
      }
    }
    .width('100%')
    .height('100%')
  }
}
