import { router, promptAction } from '@kit.ArkUI';
import { AppService } from '../services/AppService';
import { Book, CancelToken } from '../model/Models';
import {
  ConversionOptions,
  NewlineMode,
  NoteStyleKind,
  NoteStyle,
  UnencodablePolicy,
  defaultConversionOptions,
  noteStyleFromKind
} from '../model/Options';
import {
  EncodingName,
  encodingLabel,
  outputEncodings,
  sourceEncodings
} from '../encoding/EncodingTypes';
import { ConversionRouteParams, SplitRouteParams } from '../model/RouteParams';
import { describeError } from '../common/Errors';
import { formatBytes } from '../common/Util';
import {
  ConversionQueue,
  ConversionQueueBook,
  ConversionTask,
  ConversionTaskStatus
} from '../convert/ConversionQueue';
import { ConversionService } from '../services/ConversionService';
import {
  ConflictPolicy,
  SplitMode,
  SplitOptions,
  defaultSplitOptions,
  splitModeLabel
} from '../split/SplitModels';
import { SplitFailure, SplitOutputFile, SplitReport } from '../split/SplitReport';
import { saveExistingFileWithPicker } from '../services/FileService';

function noteKindChoices(): NoteStyleKind[] {
  return [NoteStyleKind.PARENTHESES, NoteStyleKind.BRACKET, NoteStyleKind.LENTICULAR, NoteStyleKind.CUSTOM];
}

function noteKindLabel(kind: NoteStyleKind): string {
  if (kind === NoteStyleKind.PARENTHESES) {
    return '（注：…）';
  }
  if (kind === NoteStyleKind.BRACKET) {
    return '[注：…]';
  }
  if (kind === NoteStyleKind.LENTICULAR) {
    return '【注：…】';
  }
  return '自定义括号';
}

function unencodableChoices(): UnencodablePolicy[] {
  return [UnencodablePolicy.REPLACE, UnencodablePolicy.SKIP, UnencodablePolicy.ERROR];
}

function unencodableLabel(policy: UnencodablePolicy): string {
  if (policy === UnencodablePolicy.SKIP) {
    return '跳过该字符';
  }
  if (policy === UnencodablePolicy.ERROR) {
    return '报错中止';
  }
  return '替换为 ?';
}

function splitModeChoices(): SplitMode[] {
  return [SplitMode.CHAPTERS, SplitMode.FREE, SplitMode.MIXED];
}

function conflictChoices(): ConflictPolicy[] {
  return [ConflictPolicy.APPEND, ConflictPolicy.OVERWRITE, ConflictPolicy.SKIP];
}

function conflictLabel(policy: ConflictPolicy): string {
  if (policy === ConflictPolicy.OVERWRITE) {
    return '覆盖同名文件';
  }
  if (policy === ConflictPolicy.SKIP) {
    return '跳过同名文件';
  }
  return '自动追加序号';
}

function copyTask(task: ConversionTask): ConversionTask {
  return {
    taskId: task.taskId,
    bookId: task.bookId,
    bookTitle: task.bookTitle,
    status: task.status,
    outputPath: task.outputPath,
    outputFileName: task.outputFileName,
    outputBytes: task.outputBytes,
    encoding: task.encoding,
    unresolvedNotes: task.unresolvedNotes,
    errorMessage: task.errorMessage,
    replacedChars: task.replacedChars,
    skippedChars: task.skippedChars
  };
}

function taskStatusLabel(status: ConversionTaskStatus): string {
  if (status === ConversionTaskStatus.RUNNING) {
    return '转换中';
  }
  if (status === ConversionTaskStatus.SUCCESS) {
    return '成功';
  }
  if (status === ConversionTaskStatus.FAILED) {
    return '失败';
  }
  if (status === ConversionTaskStatus.CANCELLED) {
    return '已取消';
  }
  return '等待中';
}

@Entry
@Component
struct ConversionCenter {
  @State tab: string = 'convert';
  @State books: Book[] = [];
  @State selectedIds: string[] = [];
  @State running: boolean = false;
  @State tasks: ConversionTask[] = [];
  @State splitRunning: boolean = false;
  @State splitReports: SplitReport[] = [];
  @State splitErrors: string[] = [];
  @State splitProgressText: string = '';
  @State outputEncoding: EncodingName = EncodingName.UTF8;
  @State sourceEncoding: EncodingName = EncodingName.AUTO;
  @State includeBom: boolean = false;
  @State newline: NewlineMode = NewlineMode.LF;
  @State includeMetadata: boolean = true;
  @State includeToc: boolean = true;
  @State includeNotes: boolean = true;
  @State noteKind: NoteStyleKind = NoteStyleKind.PARENTHESES;
  @State noteOpen: string = '（注：';
  @State noteClose: string = '）';
  @State separatorLine: string = '────────';
  @State imagePlaceholders: boolean = true;
  @State blankLineCleanupMode: string = 'keep';
  @State blankLineMaxConsecutive: number = 1;
  @State unencodablePolicy: UnencodablePolicy = UnencodablePolicy.REPLACE;
  @State splitMode: SplitMode = SplitMode.MIXED;
  @State keepChapterTitle: boolean = true;
  @State namingTemplate: string = '{title}_{index}_{node}';
  @State conflictPolicy: ConflictPolicy = ConflictPolicy.APPEND;
  private conversionQueue: ConversionQueue | undefined = undefined;
  private splitToken: CancelToken | undefined = undefined;

  aboutToAppear(): void {
    this.initialize();
  }

  onPageShow(): void {
    this.refreshBooks();
  }

  private refreshBooks(): void {
    const app = AppService.get();
    this.books = app.getBooks();
    this.selectedIds = this.selectedIds.filter((id: string): boolean => app.getBook(id) !== undefined);
  }

  private async initialize(): Promise<void> {
    this.refreshBooks();
    const params = router.getParams() as ConversionRouteParams;
    if (params !== undefined && params !== null) {
      if (params.startTab !== undefined && params.startTab === 'split') {
        this.tab = 'split';
      }
      if (params.bookIds !== undefined && Array.isArray(params.bookIds)) {
        this.selectedIds = params.bookIds.filter((id: string): boolean =>
          AppService.get().getBook(id) !== undefined);
      }
    }
    if (this.selectedIds.length === 0) {
      this.selectedIds = this.books.map((book: Book): string => book.id);
    }
    const app = AppService.get();
    const conversion = await app.getLastConversionOptions();
    this.outputEncoding = conversion.outputEncoding;
    this.sourceEncoding = conversion.sourceEncoding;
    this.includeBom = conversion.includeBom;
    this.newline = conversion.newline;
    this.includeMetadata = conversion.includeMetadata;
    this.includeToc = conversion.includeToc;
    this.includeNotes = conversion.includeNotes;
    this.noteKind = conversion.noteStyle.kind;
    this.noteOpen = conversion.noteStyle.openText;
    this.noteClose = conversion.noteStyle.closeText;
    this.imagePlaceholders = conversion.imagePlaceholders;
    this.blankLineCleanupMode = conversion.blankLineCleanupMode === 'all' ||
      conversion.blankLineCleanupMode === 'limit' ? conversion.blankLineCleanupMode : 'keep';
    this.blankLineMaxConsecutive = typeof conversion.blankLineMaxConsecutive === 'number' ?
      Math.max(0, Math.min(50, Math.round(conversion.blankLineMaxConsecutive))) : 1;
    this.unencodablePolicy = conversion.unencodablePolicy;
    const separatorText = conversion.chapterSeparator.replace(/^\n+|\n+$/g, '');
    this.separatorLine = separatorText;
    const split = await app.getSplitOptions();
    this.splitMode = split.mode;
    this.keepChapterTitle = split.keepChapterTitle;
    this.namingTemplate = split.namingTemplate;
    this.conflictPolicy = split.conflictPolicy;
  }

  private isSelected(bookId: string): boolean {
    return this.selectedIds.indexOf(bookId) >= 0;
  }

  private toggleBook(bookId: string): void {
    if (this.running || this.splitRunning) {
      return;
    }
    if (this.isSelected(bookId)) {
      this.selectedIds = this.selectedIds.filter((id: string): boolean => id !== bookId);
    } else {
      this.selectedIds = this.selectedIds.concat([bookId]);
    }
  }

  private selectAllBooks(): void {
    if (this.running || this.splitRunning) {
      return;
    }
    this.selectedIds = this.books.map((book: Book): string => book.id);
  }

  private clearSelected(): void {
    if (this.running || this.splitRunning) {
      return;
    }
    this.selectedIds = [];
  }

  private noteStyle(): NoteStyle {
    return noteStyleFromKind(this.noteKind, this.noteOpen.length > 0 ? this.noteOpen : '（注：',
      this.noteClose.length > 0 ? this.noteClose : '）');
  }

  private chapterSeparator(): string {
    const line = this.separatorLine.trim();
    return line.length > 0 ? `\n\n${line}\n\n` : '\n\n';
  }

  private buildConversionOptions(): ConversionOptions {
    const options = defaultConversionOptions();
    options.outputEncoding = this.outputEncoding;
    options.includeBom = this.includeBom || this.outputEncoding === EncodingName.UTF8_BOM;
    options.sourceEncoding = this.sourceEncoding;
    options.newline = this.newline;
    options.includeMetadata = this.includeMetadata;
    options.includeToc = this.includeToc;
    options.includeNotes = this.includeNotes;
    options.noteStyle = this.noteStyle();
    options.chapterSeparator = this.chapterSeparator();
    options.splitByChapter = false;
    options.unencodablePolicy = this.unencodablePolicy;
    options.imagePlaceholders = this.imagePlaceholders;
    options.blankLineCleanupMode = this.blankLineCleanupMode;
    options.blankLineMaxConsecutive = this.blankLineMaxConsecutive;
    return options;
  }

  private buildSplitOptions(): SplitOptions {
    const options = defaultSplitOptions();
    options.mode = this.splitMode;
    options.outputEncoding = this.outputEncoding;
    options.includeBom = this.includeBom || this.outputEncoding === EncodingName.UTF8_BOM;
    options.sourceEncoding = this.sourceEncoding;
    options.newline = this.newline;
    options.includeMetadata = this.includeMetadata;
    options.includeToc = this.includeToc;
    options.includeNotes = this.includeNotes;
    options.noteStyle = this.noteStyle();
    options.chapterSeparator = this.chapterSeparator();
    options.unencodablePolicy = this.unencodablePolicy;
    options.imagePlaceholders = this.imagePlaceholders;
    options.blankLineCleanupMode = this.blankLineCleanupMode;
    options.blankLineMaxConsecutive = this.blankLineMaxConsecutive;
    options.keepChapterTitle = this.keepChapterTitle;
    options.namingTemplate = this.namingTemplate.trim().length > 0 ? this.namingTemplate.trim() :
      '{title}_{index}_{node}';
    options.conflictPolicy = this.conflictPolicy;
    return options;
  }

  private cleanupModeLabel(): string {
    if (this.blankLineCleanupMode === 'all') {
      return '删除所有空行';
    }
    if (this.blankLineCleanupMode === 'limit') {
      return `每处最多保留 ${this.blankLineMaxConsecutive} 个空行`;
    }
    return '保留原有空行';
  }

  private setCleanupMode(mode: string): void {
    if (this.running || this.splitRunning) {
      return;
    }
    this.blankLineCleanupMode = mode;
  }

  private changeCleanupLimit(delta: number): void {
    if (this.running || this.splitRunning) {
      return;
    }
    this.blankLineMaxConsecutive = Math.max(0, Math.min(50, this.blankLineMaxConsecutive + delta));
  }

  private queueBooks(): ConversionQueueBook[] {
    const result: ConversionQueueBook[] = [];
    for (let i = 0; i < this.selectedIds.length; i++) {
      const book = AppService.get().getBook(this.selectedIds[i]);
      if (book !== undefined) {
        result.push({ bookId: book.id, bookTitle: book.title });
      }
    }
    return result;
  }

  private onQueueUpdate(queue: ConversionQueue): void {
    this.tasks = queue.tasks.map((task: ConversionTask): ConversionTask => copyTask(task));
  }

  private async beginConversion(): Promise<void> {
    if (this.running || this.splitRunning) {
      return;
    }
    const initBooks = this.queueBooks();
    if (initBooks.length === 0) {
      promptAction.showToast({ message: '请先选择至少一本书' });
      return;
    }
    this.running = true;
    const options = this.buildConversionOptions();
    const queue = new ConversionQueue();
    queue.initialize(initBooks);
    this.conversionQueue = queue;
    this.onQueueUpdate(queue);
    try {
      await ConversionService.runQueue(AppService.get(), queue, options, (updated: ConversionQueue) => {
        this.onQueueUpdate(updated);
      });
      await AppService.get().saveLastConversionOptions(options);
    } catch (error) {
      promptAction.showToast({ message: describeError(error as Object) });
    } finally {
      this.running = false;
    }
  }

  private async retryConversion(): Promise<void> {
    if (this.running || this.splitRunning || this.conversionQueue === undefined) {
      return;
    }
    this.conversionQueue.retryFailed();
    this.onQueueUpdate(this.conversionQueue);
    this.running = true;
    const options = this.buildConversionOptions();
    try {
      await ConversionService.runQueue(AppService.get(), this.conversionQueue, options,
        (updated: ConversionQueue) => {
          this.onQueueUpdate(updated);
        });
      await AppService.get().saveLastConversionOptions(options);
    } catch (error) {
      promptAction.showToast({ message: describeError(error as Object) });
    } finally {
      this.running = false;
    }
  }

  private cancelConversion(): void {
    if (this.conversionQueue !== undefined) {
      this.conversionQueue.cancel();
    }
  }

  private successCount(): number {
    return this.tasks.filter((task: ConversionTask): boolean =>
      task.status === ConversionTaskStatus.SUCCESS).length;
  }

  private failedCount(): number {
    return this.tasks.filter((task: ConversionTask): boolean =>
      task.status === ConversionTaskStatus.FAILED).length;
  }

  private hasRetryableTasks(): boolean {
    return this.tasks.some((task: ConversionTask): boolean =>
      task.status === ConversionTaskStatus.FAILED || task.status === ConversionTaskStatus.CANCELLED);
  }

  private async saveOutputFile(path: string, fileName: string): Promise<void> {
    try {
      const uri = await saveExistingFileWithPicker(AppService.get().getContext(), path, fileName);
      if (uri.length > 0) {
        promptAction.showToast({ message: '已保存到所选位置' });
      }
    } catch (error) {
      promptAction.showToast({ message: `保存失败：${describeError(error as Object)}` });
    }
  }

  private async beginSplit(): Promise<void> {
    if (this.running || this.splitRunning) {
      return;
    }
    if (this.selectedIds.length === 0) {
      promptAction.showToast({ message: '请先选择至少一本书' });
      return;
    }
    this.splitRunning = true;
    this.splitReports = [];
    this.splitErrors = [];
    this.splitProgressText = '准备拆分…';
    const token = new CancelToken();
    this.splitToken = token;
    const options = this.buildSplitOptions();
    try {
      await AppService.get().saveSplitOptions(options);
      const ids = this.selectedIds.slice();
      for (let i = 0; i < ids.length; i++) {
        if (token.isCancelled()) {
          break;
        }
        const book = AppService.get().getBook(ids[i]);
        if (book === undefined) {
          continue;
        }
        this.splitProgressText = `正在拆分 ${i + 1}/${ids.length}：${book.title}`;
        try {
          const report = await AppService.get().splitBook(book.id, options, token,
            (done: number, total: number, label: string) => {
              this.splitProgressText = `${book.title}：${label}（${done}/${total}）`;
            });
          this.splitReports = this.splitReports.concat([report]);
        } catch (error) {
          if (!token.isCancelled()) {
            this.splitErrors = this.splitErrors.concat([`${book.title}：${describeError(error as Object)}`]);
          }
        }
      }
    } catch (error) {
      this.splitErrors = this.splitErrors.concat([describeError(error as Object)]);
    } finally {
      this.splitRunning = false;
      this.splitToken = undefined;
      this.splitProgressText = token.isCancelled() ? '拆分已取消（已完成的结果保留）' : '拆分完成';
    }
  }

  private cancelSplit(): void {
    if (this.splitToken !== undefined) {
      this.splitToken.cancel('用户取消拆分');
    }
  }

  private async openSplitEditor(): Promise<void> {
    if (this.selectedIds.length === 0) {
      promptAction.showToast({ message: '请先选择一本书，再配置拆分节点' });
      return;
    }
    try {
      const params: SplitRouteParams = { bookId: this.selectedIds[0] };
      await router.pushUrl({ url: 'pages/SplitDocument', params: params });
    } catch (error) {
      promptAction.showToast({ message: describeError(error as Object) });
    }
  }

  @Builder
  private sectionTitle(title: string, subtitle: string = '') {
    Column() {
      Text(title)
        .fontSize(15)
        .fontWeight(FontWeight.Bold)
        .fontColor('#3A2F2A')
        .width('100%')
      if (subtitle.length > 0) {
        Text(subtitle)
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
  private choiceButton(label: string, group: number, value: string) {
    Button(label)
      .height(32)
      .fontSize(12)
      .fontColor(this.choiceSelected(group, value) ? '#FFFFFF' : '#6E4E4F')
      .backgroundColor(this.choiceSelected(group, value) ? '#A96068' : '#F5E8E2')
      .margin({ right: 7, bottom: 6 })
      .onClick(() => this.applyChoice(group, value))
  }

  // Selection state is read INSIDE the Button/Toggle observers (not passed as
  // an already-evaluated boolean parameter). ArkUI does not re-run an
  // unchanged If/ForEach item generator, so by-value `selected`/`isOn`/label
  // arguments would keep the old colors/labels even after the real option
  // changed. `group` and `value` are stable identifiers; these helpers read
  // the live @State.
  private choiceSelected(group: number, value: string): boolean {
    if (group === 0) {
      return this.outputEncoding === value;
    }
    if (group === 1) {
      return this.sourceEncoding === value;
    }
    if (group === 2) {
      return this.newline === value;
    }
    if (group === 3) {
      return this.unencodablePolicy === value;
    }
    if (group === 4) {
      return this.noteKind === value;
    }
    if (group === 5) {
      return this.splitMode === value;
    }
    if (group === 6) {
      return this.conflictPolicy === value;
    }
    return false;
  }

  private applyChoice(group: number, value: string): void {
    if (group === 0) {
      this.outputEncoding = value as EncodingName;
      if (this.outputEncoding === EncodingName.UTF8_BOM) {
        this.includeBom = true;
      }
    } else if (group === 1) {
      this.sourceEncoding = value as EncodingName;
    } else if (group === 2) {
      this.newline = value as NewlineMode;
    } else if (group === 3) {
      this.unencodablePolicy = value as UnencodablePolicy;
    } else if (group === 4) {
      const kind = value as NoteStyleKind;
      this.noteKind = kind;
      if (kind === NoteStyleKind.PARENTHESES) {
        this.noteOpen = '（注：';
        this.noteClose = '）';
      } else if (kind === NoteStyleKind.BRACKET) {
        this.noteOpen = '[注：';
        this.noteClose = ']';
      } else if (kind === NoteStyleKind.LENTICULAR) {
        this.noteOpen = '【注：';
        this.noteClose = '】';
      }
    } else if (group === 5) {
      this.splitMode = value as SplitMode;
    } else if (group === 6) {
      this.conflictPolicy = value as ConflictPolicy;
    }
  }

  private switchValue(group: number): boolean {
    if (group === 0) {
      return this.includeBom;
    }
    if (group === 1) {
      return this.includeMetadata;
    }
    if (group === 2) {
      return this.includeToc;
    }
    if (group === 3) {
      return this.includeNotes;
    }
    if (group === 4) {
      return this.imagePlaceholders;
    }
    if (group === 5) {
      return this.keepChapterTitle;
    }
    return false;
  }

  private setSwitchValue(group: number, value: boolean): void {
    if (group === 0) {
      this.includeBom = value;
    } else if (group === 1) {
      this.includeMetadata = value;
    } else if (group === 2) {
      this.includeToc = value;
    } else if (group === 3) {
      this.includeNotes = value;
    } else if (group === 4) {
      this.imagePlaceholders = value;
    } else if (group === 5) {
      this.keepChapterTitle = value;
    }
  }

  private switchHint(group: number): string {
    if (group === 0) {
      return this.outputEncoding === EncodingName.UTF8_BOM ?
        'UTF-8 with BOM 强制写入 BOM' : '仅对 UTF-8 / UTF-16 生效；GBK/GB18030 不写 BOM';
    }
    if (group === 3) {
      return '开启：注号位置替换为括号内联注释；关闭：移除注号，仅保留正文（注释内容不输出）';
    }
    if (group === 4) {
      return '输出【图片：文件名/说明】文本，供重新导入时辨认';
    }
    if (group === 5) {
      return '关闭时会移除标题块（仅移除标题，不重排正文）';
    }
    return '';
  }

  @Builder
  private switchRow(label: string, group: number) {
    Row() {
      Column() {
        Text(label)
          .fontSize(14)
          .fontColor('#3A302B')
          .width('100%')
        if (this.switchHint(group).length > 0) {
          Text(this.switchHint(group))
            .fontSize(10)
            .fontColor('#97877D')
            .width('100%')
            .margin({ top: 1 })
        }
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)
      Toggle({ type: ToggleType.Switch, isOn: this.switchValue(group) })
        .onChange((value: boolean) => this.setSwitchValue(group, value))
    }
    .width('100%')
    .padding({ top: 4, bottom: 4 })
  }

  @Builder
  private taskCard(task: ConversionTask) {
    Column() {
      Row() {
        Text(task.bookTitle)
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor('#3A302B')
          .layoutWeight(1)
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(taskStatusLabel(task.status))
          .fontSize(12)
          .fontWeight(FontWeight.Medium)
          .fontColor(task.status === ConversionTaskStatus.SUCCESS ? '#39755A' :
            (task.status === ConversionTaskStatus.FAILED ? '#B0434D' : '#8A6A62'))
      }
      .width('100%')
      if (task.errorMessage.length > 0) {
        Text(task.errorMessage)
          .fontSize(12)
          .fontColor('#B0434D')
          .lineHeight(18)
          .width('100%')
          .margin({ top: 4 })
      }
      if (task.status === ConversionTaskStatus.SUCCESS) {
        Text(task.outputPath)
          .fontSize(11)
          .fontColor('#7D6C63')
          .lineHeight(17)
          .width('100%')
          .margin({ top: 4 })
        Text(`${formatBytes(task.outputBytes)} · ${task.encoding} · 注释定位失败 ${task.unresolvedNotes} · 替换 ${task.replacedChars} · 跳过 ${task.skippedChars}`)
          .fontSize(11)
          .fontColor('#8B7C72')
          .width('100%')
          .margin({ top: 3 })
        Button('保存到用户选择的位置')
          .height(32)
          .fontSize(12)
          .backgroundColor('#F1E4DE')
          .fontColor('#6E4E4F')
          .margin({ top: 6 })
          .onClick(() => {
            this.saveOutputFile(task.outputPath, task.outputFileName);
          })
      }
    }
    .width('100%')
    .padding(12)
    .backgroundColor('#FFFBF7')
    .borderRadius(12)
    .border({ width: 1, color: '#EFE2DA' })
    .margin({ bottom: 8 })
  }

  @Builder
  private splitReportCard(report: SplitReport, reportIndex: number) {
    Column() {
      Text(`拆分报告${report.cancelled ? '（已取消）' : ''}`)
        .fontSize(14)
        .fontWeight(FontWeight.Bold)
        .fontColor('#3A302B')
        .width('100%')
      Text(`成功 ${report.successCount} · 失败 ${report.failureCount} · 跳过同名 ${report.skippedCount} · 空区间 ${report.emptyIntervalCount} · 注释定位失败 ${report.unresolvedNotes}`)
        .fontSize(12)
        .fontColor('#6F6058')
        .lineHeight(19)
        .width('100%')
        .margin({ top: 4 })
      Text(`输出目录：${report.outputDir}`)
        .fontSize(11)
        .fontColor('#8A7B72')
        .width('100%')
        .margin({ top: 3 })
      Text(`编码 ${report.encoding} · 总大小 ${formatBytes(report.totalBytes)} · 用时 ${Math.round(report.durationMs / 1000)} 秒`)
        .fontSize(11)
        .fontColor('#8A7B72')
        .width('100%')
        .margin({ top: 3 })
      ForEach(report.outputs, (output: SplitOutputFile) => {
        Row() {
          Column() {
            Text(output.fileName)
              .fontSize(12)
              .fontColor('#4B3D37')
              .width('100%')
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
            Text(`${formatBytes(output.size)} · ${output.startOffset}–${output.endOffset} 字符`)
              .fontSize(10)
              .fontColor('#8A7B72')
              .width('100%')
              .margin({ top: 1 })
          }
          .layoutWeight(1)
          Button('保存')
            .height(28)
            .fontSize(11)
            .backgroundColor('#F1E4DE')
            .fontColor('#6E4E4F')
            .onClick(() => {
              this.saveOutputFile(output.path, output.fileName);
            })
        }
        .width('100%')
        .margin({ top: 6 })
      }, (output: SplitOutputFile) => `${reportIndex}_${output.path}`)
      ForEach(report.failures, (failure: SplitFailure) => {
        Text(`失败：${failure.nodeTitle} — ${failure.message}`)
          .fontSize(11)
          .fontColor('#B0434D')
          .width('100%')
          .margin({ top: 3 })
      }, (failure: SplitFailure) => `${reportIndex}_${failure.index}_${failure.message}`)
    }
    .width('100%')
    .padding(12)
    .backgroundColor('#FFFBF7')
    .borderRadius(12)
    .border({ width: 1, color: '#EFE2DA' })
    .margin({ bottom: 8 })
  }

  build() {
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
          Text('格式转换与拆分')
            .fontSize(19)
            .fontWeight(FontWeight.Bold)
            .fontColor('#3A2F2A')
          Text('解析器插件 → 结构化纯文本 → TXT；批量异步队列')
            .fontSize(11)
            .fontColor('#95847A')
            .margin({ top: 2 })
        }
        .alignItems(HorizontalAlign.Start)
        .margin({ left: 12 })
        .layoutWeight(1)
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 14, bottom: 10 })

      Row() {
        Button('转换为 TXT')
          .layoutWeight(1)
          .height(38)
          .fontSize(14)
          .backgroundColor(this.tab === 'convert' ? '#A96068' : '#F0E2DB')
          .fontColor(this.tab === 'convert' ? '#FFFFFF' : '#71585A')
          .enabled(!this.running && !this.splitRunning)
          .onClick(() => {
            this.tab = 'convert';
          })
        Button('按节点拆分 TXT')
          .layoutWeight(1)
          .height(38)
          .fontSize(14)
          .backgroundColor(this.tab === 'split' ? '#8A6B86' : '#F0E2DB')
          .fontColor(this.tab === 'split' ? '#FFFFFF' : '#71585A')
          .margin({ left: 8 })
          .enabled(!this.running && !this.splitRunning)
          .onClick(() => {
            this.tab = 'split';
          })
      }
      .width('100%')
      .padding({ left: 16, right: 16, bottom: 8 })

      Scroll() {
        Column() {
          Column() {
            this.sectionTitle('选择书籍', '自动包含从书架多选或阅读器菜单进入时带入的书籍')
            Row() {
              Button('全选')
                .height(30)
                .fontSize(12)
                .backgroundColor('#F1E4DE')
                .fontColor('#6E4E4F')
                .onClick(() => this.selectAllBooks())
              Button('清空')
                .height(30)
                .fontSize(12)
                .backgroundColor('#F1E4DE')
                .fontColor('#6E4E4F')
                .margin({ left: 8 })
                .onClick(() => this.clearSelected())
              Text(`已选 ${this.selectedIds.length} / ${this.books.length}`)
                .fontSize(12)
                .fontColor('#7C6B62')
                .margin({ left: 10 })
                .layoutWeight(1)
            }
            .width('100%')
            .margin({ bottom: 6 })
            if (this.books.length === 0) {
              Text('书架为空，请先返回书架导入电子书。')
                .fontSize(13)
                .fontColor('#8B7B72')
                .width('100%')
                .margin({ top: 4 })
            } else {
              List({ space: 4 }) {
                ForEach(this.books, (book: Book) => {
                  ListItem() {
                    Row() {
                      Text(this.isSelected(book.id) ? '✓' : '')
                        .fontSize(13)
                        .fontColor('#FFFFFF')
                        .width(22)
                        .height(22)
                        .textAlign(TextAlign.Center)
                        .backgroundColor(this.isSelected(book.id) ? '#A96068' : '#EADDD7')
                        .borderRadius(6)
                      Text(book.title)
                        .fontSize(13)
                        .fontColor('#3F332D')
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                        .layoutWeight(1)
                        .margin({ left: 8 })
                      Text(book.format.toUpperCase())
                        .fontSize(10)
                        .fontColor('#957F74')
                    }
                    .width('100%')
                    .padding({ top: 7, bottom: 7 })
                    .onClick(() => this.toggleBook(book.id))
                  }
                }, (book: Book) => `${book.id}_${this.isSelected(book.id)}`)
              }
              .constraintSize({ maxHeight: 190 })
              .width('100%')
              .scrollBar(BarState.Auto)
            }
          }
          .width('100%')
          .padding(14)
          .backgroundColor('#FFFBF7')
          .borderRadius(16)
          .margin({ bottom: 12 })

          Column() {
            this.sectionTitle('输出与源编码', '内置纯 ArkTS 编码表；不可编码字符按策略处理')
            Text('输出编码')
              .fontSize(12)
              .fontColor('#75675F')
              .width('100%')
            Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start, alignItems: ItemAlign.Center }) {
              ForEach(outputEncodings(), (encoding: EncodingName) => {
                this.choiceButton(encodingLabel(encoding), 0, encoding)
              }, (encoding: EncodingName) => encoding)
            }
            .width('100%')
            .margin({ top: 4 })
            Text('源编码（TXT/HTML 可手动覆盖；AUTO 检测 BOM、UTF-8、UTF-16 与 GBK/GB18030）')
              .fontSize(12)
              .fontColor('#75675F')
              .width('100%')
              .margin({ top: 2 })
            Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start, alignItems: ItemAlign.Center }) {
              ForEach(sourceEncodings(), (encoding: EncodingName) => {
                this.choiceButton(encodingLabel(encoding), 1, encoding)
              }, (encoding: EncodingName) => encoding)
            }
            .width('100%')
            .margin({ top: 4 })
            this.switchRow('输出 BOM', 0)
            Text('换行符')
              .fontSize(12)
              .fontColor('#75675F')
              .width('100%')
              .margin({ top: 4 })
            Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start, alignItems: ItemAlign.Center }) {
              this.choiceButton('LF', 2, NewlineMode.LF)
              this.choiceButton('CRLF', 2, NewlineMode.CRLF)
            }
            .width('100%')
            Text('不可编码字符处理')
              .fontSize(12)
              .fontColor('#75675F')
              .width('100%')
              .margin({ top: 4 })
            Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start, alignItems: ItemAlign.Center }) {
              ForEach(unencodableChoices(), (policy: UnencodablePolicy) => {
                this.choiceButton(unencodableLabel(policy), 3, policy)
              }, (policy: UnencodablePolicy) => policy)
            }
            .width('100%')
          }
          .width('100%')
          .padding(14)
          .backgroundColor('#FFFBF7')
          .borderRadius(16)
          .margin({ bottom: 12 })

          Column() {
            this.sectionTitle('文本内容与注释内联', '默认把注释内容插入原注释引用标记位置，而不是堆到文末')
            this.switchRow('包含书名/作者等元数据', 1)
            this.switchRow('包含目录', 2)
            this.switchRow('包含注释（推荐）', 3)
            this.switchRow('保留图片信息标记', 4)
            Text(`空行清理：${this.cleanupModeLabel()}`)
              .fontSize(12)
              .fontColor('#75675F')
              .width('100%')
              .margin({ top: 6 })
            Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start, alignItems: ItemAlign.Center }) {
              Button('保留空行')
                .height(30)
                .fontSize(11)
                .backgroundColor(this.blankLineCleanupMode === 'keep' ? '#A96068' : '#F1E4DE')
                .fontColor(this.blankLineCleanupMode === 'keep' ? '#FFFFFF' : '#6E4E4F')
                .margin({ right: 6, bottom: 4 })
                .enabled(!this.running && !this.splitRunning)
                .onClick(() => this.setCleanupMode('keep'))
              Button('删除所有空行')
                .height(30)
                .fontSize(11)
                .backgroundColor(this.blankLineCleanupMode === 'all' ? '#A96068' : '#F1E4DE')
                .fontColor(this.blankLineCleanupMode === 'all' ? '#FFFFFF' : '#6E4E4F')
                .margin({ right: 6, bottom: 4 })
                .enabled(!this.running && !this.splitRunning)
                .onClick(() => this.setCleanupMode('all'))
              Button('限制连续空行')
                .height(30)
                .fontSize(11)
                .backgroundColor(this.blankLineCleanupMode === 'limit' ? '#A96068' : '#F1E4DE')
                .fontColor(this.blankLineCleanupMode === 'limit' ? '#FFFFFF' : '#6E4E4F')
                .margin({ right: 6, bottom: 4 })
                .enabled(!this.running && !this.splitRunning)
                .onClick(() => this.setCleanupMode('limit'))
            }
            .width('100%')
            if (this.blankLineCleanupMode === 'limit') {
              Row() {
                Button('空行上限 －')
                  .height(30)
                  .fontSize(11)
                  .backgroundColor('#F1E4DE')
                  .fontColor('#6E4E4F')
                  .onClick(() => this.changeCleanupLimit(-1))
                Button('空行上限 ＋')
                  .height(30)
                  .fontSize(11)
                  .backgroundColor('#F1E4DE')
                  .fontColor('#6E4E4F')
                  .margin({ left: 6 })
                  .onClick(() => this.changeCleanupLimit(1))
              }
              .width('100%')
              .margin({ bottom: 4 })
            }
            Text('空行清理只作用于本次生成的 TXT/TXT 拆分输出，不修改原书、阅读进度、书签、批注或拆分节点边界。')
              .fontSize(11)
              .fontColor('#95857C')
              .width('100%')
              .margin({ bottom: 4 })
            Text('注释括号样式')
              .fontSize(12)
              .fontColor('#75675F')
              .width('100%')
              .margin({ top: 6 })
            Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start, alignItems: ItemAlign.Center }) {
              ForEach(noteKindChoices(), (kind: NoteStyleKind) => {
                this.choiceButton(noteKindLabel(kind), 4, kind)
              }, (kind: NoteStyleKind) => kind)
            }
            .width('100%')
            if (this.noteKind === NoteStyleKind.CUSTOM) {
              Row({ space: 8 }) {
                TextInput({ text: this.noteOpen, placeholder: '前缀，例如（注：' })
                  .height(36)
                  .fontSize(12)
                  .layoutWeight(1)
                  .onChange((value: string) => {
                    this.noteOpen = value;
                  })
                TextInput({ text: this.noteClose, placeholder: '后缀，例如）' })
                  .height(36)
                  .fontSize(12)
                  .layoutWeight(1)
                  .onChange((value: string) => {
                    this.noteClose = value;
                  })
              }
              .width('100%')
            }
            Text('章节分隔符（前后自动补空行；清空则仅保留空行）')
              .fontSize(12)
              .fontColor('#75675F')
              .width('100%')
              .margin({ top: 6 })
            TextInput({ text: this.separatorLine, placeholder: '────────' })
              .height(38)
              .fontSize(13)
              .margin({ top: 4 })
              .onChange((value: string) => {
                this.separatorLine = value;
              })
            Text(`当前内联示例：正文${this.noteStyle().openText}注释内容${this.noteStyle().closeText}继续正文。`)
              .fontSize(11)
              .fontColor('#8A7B72')
              .width('100%')
              .margin({ top: 6 })
            if (this.tab === 'convert') {
              Text('“按章节拆分为多个 TXT”在拆分模块执行，请切换上方“按节点拆分 TXT”标签并选择拆分节点。')
                .fontSize(11)
                .fontColor('#91625F')
                .lineHeight(18)
                .width('100%')
                .margin({ top: 8 })
            }
          }
          .width('100%')
          .padding(14)
          .backgroundColor('#FFFBF7')
          .borderRadius(16)
          .margin({ bottom: 12 })

          if (this.tab === 'split') {
            Column() {
              this.sectionTitle('拆分规则', '拆分节点与转换选项分离，但复用上方编码、换行、注释内联设置')
              Text('拆分模式')
                .fontSize(12)
                .fontColor('#75675F')
                .width('100%')
              Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start, alignItems: ItemAlign.Center }) {
                ForEach(splitModeChoices(), (mode: SplitMode) => {
                  this.choiceButton(splitModeLabel(mode), 5, mode)
                }, (mode: SplitMode) => mode)
              }
              .width('100%')
              .margin({ top: 4 })
              this.switchRow('拆分文件开头保留章节标题', 5)
              Text('文件命名模板：{title} 书名，{author} 作者，{index} 序号，{node} 节点标题，{date} 日期')
                .fontSize(12)
                .fontColor('#75675F')
                .lineHeight(18)
                .width('100%')
                .margin({ top: 4 })
              TextInput({ text: this.namingTemplate, placeholder: '{title}_{index}_{node}' })
                .height(38)
                .fontSize(13)
                .margin({ top: 4 })
                .onChange((value: string) => {
                  this.namingTemplate = value;
                })
              Text('文件名冲突处理')
                .fontSize(12)
                .fontColor('#75675F')
                .width('100%')
                .margin({ top: 6 })
              Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start, alignItems: ItemAlign.Center }) {
                ForEach(conflictChoices(), (policy: ConflictPolicy) => {
                  this.choiceButton(conflictLabel(policy), 6, policy)
                }, (policy: ConflictPolicy) => policy)
              }
              .width('100%')
              Text('默认输出多个 TXT；文件落在应用沙箱的 filesDir/split/<bookId>/<时间戳>/ 下，可在下方报告中保存到用户选择的位置。')
                .fontSize(11)
                .fontColor('#8A7B72')
                .lineHeight(18)
                .width('100%')
                .margin({ top: 4 })
              Button('打开拆分节点编辑器（首个选中书籍）')
                .height(36)
                .fontSize(12)
                .backgroundColor('#8A6B86')
                .fontColor('#FFFFFF')
                .margin({ top: 8 })
                .onClick(() => {
                  this.openSplitEditor();
                })
            }
            .width('100%')
            .padding(14)
            .backgroundColor('#FFFBF7')
            .borderRadius(16)
            .margin({ bottom: 12 })
          }

          if (this.tab === 'convert' && this.tasks.length > 0) {
            Column() {
              this.sectionTitle('转换结果', `成功 ${this.successCount()} · 失败 ${this.failedCount()} · 共 ${this.tasks.length} 个任务`)
              ForEach(this.tasks, (task: ConversionTask) => {
                this.taskCard(task)
              }, (task: ConversionTask) => `${task.taskId}_${task.status}_${task.outputPath}_${task.errorMessage}`)
              if (this.hasRetryableTasks() && !this.running) {
                Button('重试失败/取消项')
                  .height(36)
                  .fontSize(13)
                  .backgroundColor('#8A6B86')
                  .fontColor('#FFFFFF')
                  .onClick(() => {
                    this.retryConversion();
                  })
              }
            }
            .width('100%')
            .padding(14)
            .backgroundColor('#FFFBF7')
            .borderRadius(16)
            .margin({ bottom: 12 })
          }

          if (this.tab === 'split' && (this.splitReports.length > 0 || this.splitErrors.length > 0)) {
            Column() {
              this.sectionTitle('拆分结果', this.splitProgressText)
              ForEach(this.splitErrors, (errorLine: string, index: number) => {
                Text(`失败：${errorLine}`)
                  .fontSize(12)
                  .fontColor('#B0434D')
                  .lineHeight(18)
                  .width('100%')
                  .margin({ bottom: 5 })
              }, (errorLine: string, index: number) => `${index}_${errorLine}`)
              ForEach(this.splitReports, (report: SplitReport, index: number) => {
                this.splitReportCard(report, index)
              }, (report: SplitReport, index: number) => `${index}_${report.successCount}_${report.durationMs}_${report.cancelled}`)
            }
            .width('100%')
            .padding(14)
            .backgroundColor('#FFFBF7')
            .borderRadius(16)
            .margin({ bottom: 12 })
          }
        }
        .width('100%')
        .padding({ left: 16, right: 16, top: 4, bottom: 16 })
      }
      .layoutWeight(1)
      .scrollBar(BarState.Auto)

      Column() {
        if (this.running || this.splitRunning) {
          Text(this.tab === 'split' ? this.splitProgressText :
            `转换中… 已完成 ${this.successCount()} / ${this.tasks.length}`)
            .fontSize(12)
            .fontColor('#6E5B52')
            .width('100%')
            .margin({ bottom: 6 })
        }
        Row({ space: 8 }) {
          if (this.tab === 'convert') {
            Button(this.running ? '转换中…' : '开始批量转换')
              .layoutWeight(1)
              .height(42)
              .fontSize(14)
              .backgroundColor('#A96068')
              .fontColor('#FFFFFF')
              .enabled(!this.running && !this.splitRunning && this.selectedIds.length > 0)
              .onClick(() => {
                this.beginConversion();
              })
            Button('取消')
              .height(42)
              .fontSize(13)
              .backgroundColor('#F1E4DE')
              .fontColor('#6E4E4F')
              .enabled(this.running)
              .onClick(() => this.cancelConversion())
          } else {
            Button(this.splitRunning ? '拆分中…' : '开始批量拆分')
              .layoutWeight(1)
              .height(42)
              .fontSize(14)
              .backgroundColor('#8A6B86')
              .fontColor('#FFFFFF')
              .enabled(!this.running && !this.splitRunning && this.selectedIds.length > 0)
              .onClick(() => {
                this.beginSplit();
              })
            Button('取消')
              .height(42)
              .fontSize(13)
              .backgroundColor('#F1E4DE')
              .fontColor('#6E4E4F')
              .enabled(this.splitRunning)
              .onClick(() => this.cancelSplit())
          }
        }
        .width('100%')
      }
      .width('100%')
      .padding({ left: 16, right: 16, top: 8, bottom: 12 })
      .backgroundColor('#F7F0E9')
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F7F0E9')
  }
}
