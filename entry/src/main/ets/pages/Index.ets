import { router, promptAction } from '@kit.ArkUI';
import { AppService } from '../services/AppService';
import {
  Book,
  ImportResult
} from '../model/Models';
import {
  ConversionRouteParams,
  ReaderRouteParams
} from '../model/RouteParams';
import { APP_NAME } from '../common/Constants';
import {
  fileBaseName,
  naturalCompare,
  snippet
} from '../common/Util';
import { describeError } from '../common/Errors';
import { formatDisplayName } from '../parser/ParserRegistry';
import { uriForPath } from '../services/FileService';
import { BookDetailSheet } from '../components/BookDetailSheet';
import { UNFILED_FILTER } from '../common/FolderUtil';

@Entry
@Component
struct Index {
  @State books: Book[] = [];
  @State query: string = '';
  @State viewMode: string = 'grid';
  @State sortBy: string = 'recent';
  @State groupFilter: string = '';
  @State folders: string[] = [];
  @State selecting: boolean = false;
  @State selectedIds: string[] = [];
  @State importing: boolean = false;
  @State importMessage: string = '';
  @State detailBookId: string = '';
  @State notice: string = '';
  @State folderManagerVisible: boolean = false;
  @State folderManagerMode: string = 'manage';
  @State folderEditVisible: boolean = false;
  @State folderEditMode: string = 'create';
  @State folderEditOld: string = '';
  @State folderEditName: string = '';
  @State folderEditError: string = '';
  @State moveNewName: string = '';
  @State moveError: string = '';
  @State exporting: boolean = false;
  @State exportMessage: string = '';

  aboutToAppear(): void {
    this.reload();
  }

  onPageShow(): void {
    this.reload();
  }

  private reload(): void {
    const app = AppService.get();
    this.books = app.getBooks();
    const settings = app.getSettings();
    this.viewMode = settings.bookshelfView;
    this.sortBy = settings.sortBy;
    this.groupFilter = settings.groupFilter;
    this.folders = app.getFolders().slice().sort((a: string, b: string): number => naturalCompare(a, b));
    const ids = this.selectedIds.filter((id: string): boolean => app.getBook(id) !== undefined);
    this.selectedIds = ids;
    if (ids.length === 0) {
      this.selecting = false;
    }
  }

  private filteredBooks(): Book[] {
    let list = this.books.slice();
    if (this.groupFilter === UNFILED_FILTER) {
      list = list.filter((book: Book): boolean => book.group.trim().length === 0);
    } else if (this.groupFilter.length > 0) {
      list = list.filter((book: Book): boolean => book.group === this.groupFilter);
    }
    const query = this.query.trim().toLowerCase();
    if (query.length > 0) {
      list = list.filter((book: Book): boolean =>
        book.title.toLowerCase().indexOf(query) >= 0 || book.author.toLowerCase().indexOf(query) >= 0);
    }
    list.sort((a: Book, b: Book): number => {
      if (this.sortBy === 'title') {
        return naturalCompare(a.title, b.title);
      }
      if (this.sortBy === 'author') {
        return naturalCompare(a.author, b.author) || naturalCompare(a.title, b.title);
      }
      if (this.sortBy === 'added') {
        return b.addedAt - a.addedAt;
      }
      if (this.sortBy === 'progress') {
        return b.progress - a.progress;
      }
      return (b.lastOpenedAt || b.addedAt) - (a.lastOpenedAt || a.addedAt);
    });
    return list;
  }

  private sortLabel(): string {
    if (this.sortBy === 'title') {
      return '书名';
    }
    if (this.sortBy === 'author') {
      return '作者';
    }
    if (this.sortBy === 'added') {
      return '导入时间';
    }
    if (this.sortBy === 'progress') {
      return '阅读进度';
    }
    return '最近阅读';
  }

  // ForEach in ArkUI V1 reuses an item when its key is unchanged. Book objects
  // are mutated in place by AppService when Reader saves progress, so a key
  // of just book.id keeps the old card/progress-bar even though reload()
  // assigned a new array. Include the visible progress and metadata here so
  // returning from Reader rebuilds the affected card immediately.
  private bookRenderKey(book: Book): string {
    return `${book.id}_${Math.round(book.progress * 100000)}_${book.lastOpenedAt}_` +
      `${book.updatedAt}_${book.title}_${book.author}_${book.group}`;
  }

  private async cycleSort(): Promise<void> {
    const order = ['recent', 'title', 'author', 'added', 'progress'];
    const next = order[(order.indexOf(this.sortBy) + 1) % order.length];
    this.sortBy = next;
    await AppService.get().setSortBy(next);
    promptAction.showToast({ message: `排序：${this.sortLabel()}` });
  }

  private async toggleView(): Promise<void> {
    if (this.viewMode === 'folder') {
      this.viewMode = 'grid';
    } else if (this.viewMode === 'grid') {
      this.viewMode = 'list';
    } else {
      this.viewMode = 'folder';
    }
    await AppService.get().setBookshelfView(this.viewMode);
  }

  private nextViewLabel(): string {
    if (this.viewMode === 'folder') {
      return '网格';
    }
    if (this.viewMode === 'grid') {
      return '列表';
    }
    return '文件夹';
  }

  private folderDisplayName(folder: string): string {
    return folder === UNFILED_FILTER ? '未分类' : folder;
  }

  private folderGroup(folder: string): string {
    return folder === UNFILED_FILTER ? '' : folder;
  }

  private folderBookList(folder: string): Book[] {
    const group = this.folderGroup(folder);
    return this.books.filter((book: Book): boolean => book.group === group);
  }

  private folderRecentTitle(folder: string): string {
    const list = this.folderBookList(folder);
    if (list.length === 0) {
      return '暂无图书';
    }
    let recent = list[0];
    for (let i = 1; i < list.length; i++) {
      const left = list[i].lastOpenedAt > 0 ? list[i].lastOpenedAt : list[i].addedAt;
      const right = recent.lastOpenedAt > 0 ? recent.lastOpenedAt : recent.addedAt;
      if (left > right) {
        recent = list[i];
      }
    }
    return recent.title;
  }

  private folderCover(folder: string): string {
    const list = this.folderBookList(folder);
    let best: Book | undefined = undefined;
    for (let i = 0; i < list.length; i++) {
      if (list[i].coverPath.length === 0) {
        continue;
      }
      if (best === undefined) {
        best = list[i];
      } else {
        const left = list[i].lastOpenedAt > 0 ? list[i].lastOpenedAt : list[i].addedAt;
        const right = best.lastOpenedAt > 0 ? best.lastOpenedAt : best.addedAt;
        if (left > right) {
          best = list[i];
        }
      }
    }
    return best !== undefined ? best.coverPath : '';
  }

  private foldersForView(): string[] {
    const visibleBooks = this.filteredBooks();
    const hasQuery = this.query.trim().length > 0;
    const result: string[] = [];
    for (let i = 0; i < this.folders.length; i++) {
      const folder = this.folders[i];
      if (!hasQuery || visibleBooks.some((book: Book): boolean => book.group === folder)) {
        result.push(folder);
      }
    }
    if (this.books.some((book: Book): boolean => book.group.length === 0 &&
      (!hasQuery || visibleBooks.some((visible: Book): boolean => visible.id === book.id)))) {
      result.push(UNFILED_FILTER);
    }
    return result;
  }

  private async chooseGroup(group: string): Promise<void> {
    this.groupFilter = group;
    await AppService.get().setGroupFilter(group);
  }

  private folderCount(folder: string): number {
    let count = 0;
    for (let i = 0; i < this.books.length; i++) {
      if (this.books[i].group === folder) {
        count++;
      }
    }
    return count;
  }

  private openFolderManager(mode: string): void {
    this.reload();
    this.folderManagerMode = mode;
    this.folderManagerVisible = true;
    this.moveNewName = '';
    this.moveError = '';
  }

  private openCreateFolder(): void {
    this.folderEditMode = 'create';
    this.folderEditOld = '';
    this.folderEditName = '';
    this.folderEditError = '';
    this.folderEditVisible = true;
  }

  private openRenameFolder(name: string): void {
    this.folderEditMode = 'rename';
    this.folderEditOld = name;
    this.folderEditName = name;
    this.folderEditError = '';
    this.folderEditVisible = true;
  }

  private async submitFolderEdit(): Promise<void> {
    try {
      if (this.folderEditMode === 'rename') {
        await AppService.get().renameFolder(this.folderEditOld, this.folderEditName);
        promptAction.showToast({ message: '已重命名文件夹' });
      } else {
        const created = await AppService.get().createFolder(this.folderEditName);
        promptAction.showToast({ message: `已新建文件夹「${created}」` });
      }
      this.folderEditVisible = false;
      this.folderEditError = '';
      this.reload();
    } catch (error) {
      this.folderEditError = describeError(error as Object);
    }
  }

  private confirmDeleteFolder(name: string): void {
    AlertDialog.show({
      title: '删除文件夹',
      message: `将删除文件夹「${name}」，其中 ${this.folderCount(name)} 本书会移到“未分类”。书本文件不会被删除。`,
      primaryButton: {
        value: '取消',
        action: () => {
        }
      },
      secondaryButton: {
        value: '删除文件夹',
        fontColor: '#B23D48',
        action: () => {
          this.deleteFolder(name);
        }
      }
    });
  }

  private async deleteFolder(name: string): Promise<void> {
    try {
      await AppService.get().deleteFolder(name);
      this.reload();
      promptAction.showToast({ message: `已删除文件夹「${name}」，书本已移到未分类` });
    } catch (error) {
      promptAction.showToast({ message: describeError(error as Object) });
    }
  }

  private moveSelectedTo(folder: string): void {
    if (this.selectedIds.length === 0) {
      return;
    }
    this.performMove(this.selectedIds.slice(), folder);
  }

  private async performMove(ids: string[], folder: string): Promise<void> {
    try {
      const count = await AppService.get().moveBooksToFolder(ids, folder);
      this.folderManagerVisible = false;
      this.clearSelection();
      this.reload();
      promptAction.showToast({
        message: folder.length > 0 ? `已移动 ${count} 本书到「${folder}」` : `已将 ${count} 本书移到未分类`
      });
    } catch (error) {
      this.moveError = describeError(error as Object);
    }
  }

  private async createAndMoveSelected(): Promise<void> {
    if (this.selectedIds.length === 0) {
      return;
    }
    try {
      const created = await AppService.get().createFolder(this.moveNewName);
      this.moveNewName = '';
      this.moveError = '';
      await this.performMove(this.selectedIds.slice(), created);
    } catch (error) {
      this.moveError = describeError(error as Object);
    }
  }

  private async exportSelectedBooks(): Promise<void> {
    if (this.exporting || this.selectedIds.length === 0) {
      return;
    }
    const ids = this.selectedIds.slice();
    this.exporting = true;
    let saved = 0;
    let cancelled = false;
    const failures: string[] = [];
    for (let i = 0; i < ids.length; i++) {
      const book = AppService.get().getBook(ids[i]);
      const label = book !== undefined ? book.title : ids[i];
      this.exportMessage = `正在导出第 ${i + 1}/${ids.length} 本：${label}`;
      try {
        const uri = await AppService.get().exportBookToDevice(ids[i]);
        if (uri.length === 0) {
          cancelled = true;
          break;
        }
        saved++;
      } catch (error) {
        failures.push(`${label}：${describeError(error as Object)}`);
      }
    }
    this.exporting = false;
    this.exportMessage = '';
    this.clearSelection();
    this.reload();
    if (failures.length > 0) {
      AlertDialog.show({
        title: '导出结果',
        message: `已导出 ${saved} 本。\n未完成：\n${failures.slice(0, 4).join('\n')}`,
        confirm: {
          value: '知道了',
          action: () => {
          }
        }
      });
    } else if (cancelled) {
      promptAction.showToast({ message: saved > 0 ? `已导出 ${saved} 本，其余已取消` : '已取消导出' });
    } else if (saved > 0) {
      promptAction.showToast({ message: `已导出 ${saved} 本书到所选位置` });
    }
  }

  private isSelected(bookId: string): boolean {
    return this.selectedIds.indexOf(bookId) >= 0;
  }

  private toggleSelected(bookId: string): void {
    if (this.isSelected(bookId)) {
      this.selectedIds = this.selectedIds.filter((id: string): boolean => id !== bookId);
      if (this.selectedIds.length === 0) {
        this.selecting = false;
      }
    } else {
      this.selectedIds = this.selectedIds.concat([bookId]);
      this.selecting = true;
    }
  }

  private startSelection(bookId: string): void {
    if (!this.isSelected(bookId)) {
      this.selectedIds = this.selectedIds.concat([bookId]);
    }
    this.selecting = true;
  }

  private onBookLongPress(bookId: string): void {
    if (this.selecting) {
      this.toggleSelected(bookId);
    } else {
      this.detailBookId = bookId;
    }
  }

  private clearSelection(): void {
    this.selectedIds = [];
    this.selecting = false;
  }

  private toggleSelectAll(): void {
    const visible = this.filteredBooks();
    if (this.selectedIds.length === visible.length && visible.length > 0) {
      this.clearSelection();
      return;
    }
    this.selectedIds = visible.map((book: Book): string => book.id);
    this.selecting = this.selectedIds.length > 0;
  }

  private async openReader(bookId: string): Promise<void> {
    if (this.selecting) {
      this.toggleSelected(bookId);
      return;
    }
    try {
      const params: ReaderRouteParams = { bookId: bookId };
      await router.pushUrl({ url: 'pages/Reader', params: params });
    } catch (error) {
      promptAction.showToast({ message: describeError(error as Object) });
    }
  }

  private async openConversion(bookIds: string[], tab: string): Promise<void> {
    try {
      const params: ConversionRouteParams = { bookIds: bookIds, startTab: tab };
      await router.pushUrl({ url: 'pages/ConversionCenter', params: params });
    } catch (error) {
      promptAction.showToast({ message: describeError(error as Object) });
    }
  }

  private async openSettings(): Promise<void> {
    try {
      await router.pushUrl({ url: 'pages/Settings' });
    } catch (error) {
      promptAction.showToast({ message: describeError(error as Object) });
    }
  }

  private confirmDelete(ids: string[]): void {
    if (ids.length === 0) {
      return;
    }
    AlertDialog.show({
      title: '从书架删除',
      message: `将删除选中的 ${ids.length} 本书及其书签、批注、缓存。原始导入文件不受影响。`,
      primaryButton: {
        value: '取消',
        action: () => {
        }
      },
      secondaryButton: {
        value: '删除',
        fontColor: '#B23D48',
        action: () => {
          this.deleteBooks(ids);
        }
      }
    });
  }

  private async deleteBooks(ids: string[]): Promise<void> {
    try {
      await AppService.get().deleteBooks(ids);
      this.clearSelection();
      this.reload();
      promptAction.showToast({ message: `已删除 ${ids.length} 本书` });
    } catch (error) {
      promptAction.showToast({ message: describeError(error as Object) });
    }
  }

  private buildImportReport(result: ImportResult): string {
    const lines: string[] = [];
    lines.push(`新增：${result.added.length} 本`);
    lines.push(`重复跳过：${result.duplicates.length} 个`);
    lines.push(`失败：${result.failures.length} 个`);
    const limit = Math.min(6, result.duplicates.length);
    for (let i = 0; i < limit; i++) {
      lines.push(`· 重复 ${result.duplicates[i].fileName}：${result.duplicates[i].message}`);
    }
    const failureLimit = Math.min(8, result.failures.length);
    for (let i = 0; i < failureLimit; i++) {
      lines.push(`· 失败 ${result.failures[i].fileName}：${result.failures[i].message}`);
    }
    if (result.duplicates.length + result.failures.length > 10) {
      lines.push('…其余问题请减少文件数量后重试。');
    }
    return lines.join('\n');
  }

  private async importBooks(): Promise<void> {
    if (this.importing) {
      return;
    }
    this.importing = true;
    this.importMessage = '正在打开系统文件选择器…';
    try {
      const result = await AppService.get().pickAndImportBooks((done: number, total: number,
        message: string) => {
        this.importMessage = `${message}（${done}/${total}）`;
      });
      this.reload();
      if (result.cancelled) {
        return;
      }
      if (result.duplicates.length > 0 || result.failures.length > 0) {
        AlertDialog.show({
          title: '导入结果',
          message: this.buildImportReport(result),
          confirm: {
            value: '知道了',
            action: () => {
            }
          }
        });
      } else if (result.added.length > 0) {
        promptAction.showToast({ message: `已导入 ${result.added.length} 本书` });
      } else {
        promptAction.showToast({ message: '没有新增书籍' });
      }
    } catch (error) {
      AlertDialog.show({
        title: '导入失败',
        message: describeError(error as Object),
        confirm: {
          value: '关闭',
          action: () => {
          }
        }
      });
    } finally {
      this.importing = false;
    }
  }

  private closeDetail(): void {
    this.detailBookId = '';
    this.reload();
  }

  @Builder
  private selectionCheck(bookId: string) {
    Text(this.isSelected(bookId) ? '✓' : '')
      .fontSize(16)
      .fontColor('#FFFFFF')
      .width(26)
      .height(26)
      .textAlign(TextAlign.Center)
      .backgroundColor(this.isSelected(bookId) ? '#A96068' : '#BBFFFFFF')
      .borderRadius(13)
      .border({ width: 1, color: this.isSelected(bookId) ? '#A96068' : '#B9A7A0' })
      .margin(8)
  }

  @Builder
  private gridCard(book: Book) {
    Column() {
      Stack({ alignContent: Alignment.TopEnd }) {
        if (book.coverPath.length > 0) {
          Image(uriForPath(book.coverPath))
            .width('100%')
            .height(184)
            .objectFit(ImageFit.Cover)
            .borderRadius(12)
        } else {
          Column() {
            Text(book.title.length > 0 ? book.title.substring(0, 1) : '书')
              .fontSize(38)
              .fontWeight(FontWeight.Bold)
              .fontColor('#9A6B70')
            Text(formatDisplayName(book.format))
              .fontSize(11)
              .fontColor('#9A7D7D')
              .margin({ top: 6 })
          }
          .width('100%')
          .height(184)
          .justifyContent(FlexAlign.Center)
          .backgroundColor('#EAD9D2')
          .borderRadius(12)
        }
        if (this.selecting) {
          this.selectionCheck(book.id)
        }
      }
      .width('100%')
      .height(184)

      Text(book.title)
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor('#342A25')
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
        .margin({ top: 8 })
      Text(book.author.length > 0 ? book.author : '作者未知')
        .fontSize(12)
        .fontColor('#8B7A71')
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .width('100%')
        .margin({ top: 2 })
      Row() {
        Text(`${formatDisplayName(book.format)} · ${Math.round(book.progress * 100)}%`)
          .fontSize(11)
          .fontColor('#9B8B81')
          .layoutWeight(1)
        if (book.group.length > 0) {
          Text(book.group)
            .fontSize(10)
            .fontColor('#8C5C64')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .constraintSize({ maxWidth: 72 })
        }
      }
      .width('100%')
      .margin({ top: 6 })
      Row() {
        Row()
          .height(4)
          .width(`${Math.round(book.progress * 100)}%`)
          .backgroundColor('#B46773')
          .borderRadius(2)
      }
      .width('100%')
      .height(4)
      .backgroundColor('#EADDD7')
      .borderRadius(2)
      .margin({ top: 5 })
    }
    .width('100%')
    .padding(9)
    .backgroundColor('#FFFBF7')
    .borderRadius(16)
    .shadow({ radius: 8, color: '#12000000', offsetY: 2 })
    .onClick(() => {
      this.openReader(book.id);
    })
    .gesture(LongPressGesture().onAction(() => {
      this.onBookLongPress(book.id);
    }))
  }

  @Builder
  private listCard(book: Book) {
    Row({ space: 12 }) {
      if (book.coverPath.length > 0) {
        Image(uriForPath(book.coverPath))
          .width(58)
          .height(80)
          .objectFit(ImageFit.Cover)
          .borderRadius(8)
      } else {
        Column() {
          Text(book.title.length > 0 ? book.title.substring(0, 1) : '书')
            .fontSize(24)
            .fontColor('#9A6B70')
        }
        .width(58)
        .height(80)
        .justifyContent(FlexAlign.Center)
        .backgroundColor('#EAD9D2')
        .borderRadius(8)
      }
      Column() {
        Text(book.title)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor('#342A25')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
        Text(book.author.length > 0 ? book.author : '作者未知')
          .fontSize(12)
          .fontColor('#8B7A71')
          .margin({ top: 3 })
        Text(`${formatDisplayName(book.format)} · ${book.chapterCount} 章 · 已读 ${Math.round(book.progress * 100)}%`)
          .fontSize(11)
          .fontColor('#9B8B81')
          .margin({ top: 4 })
        if (book.group.length > 0 || book.tags.length > 0) {
          Text(`${book.group.length > 0 ? book.group + ' · ' : ''}${book.tags.join(' / ')}`)
            .fontSize(11)
            .fontColor('#8C5C64')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .margin({ top: 4 })
        }
      }
      .alignItems(HorizontalAlign.Start)
      .layoutWeight(1)

      if (this.selecting) {
        this.selectionCheck(book.id)
      }
    }
    .width('100%')
    .padding(10)
    .backgroundColor('#FFFBF7')
    .borderRadius(14)
    .onClick(() => {
      this.openReader(book.id);
    })
    .gesture(LongPressGesture().onAction(() => {
      this.onBookLongPress(book.id);
    }))
  }

  @Builder
  private emptyView() {
    Column() {
      Text('＋')
        .fontSize(42)
        .fontColor('#B9707B')
        .width(76)
        .height(76)
        .textAlign(TextAlign.Center)
        .backgroundColor('#F4E3DE')
        .borderRadius(38)
      Text(this.books.length === 0 ? '书架还是空的' : '没有符合条件的书')
        .fontSize(19)
        .fontWeight(FontWeight.Bold)
        .fontColor('#3C302A')
        .margin({ top: 16 })
      Text(this.books.length === 0 ?
        '支持 EPUB、TXT、HTML、Markdown、FB2/FBZ、CBZ 等本地文件，全部离线保存在应用沙箱。' :
        '清空搜索关键词或切换到“全部”文件夹。')
        .fontSize(13)
        .fontColor('#8B7B72')
        .lineHeight(21)
        .textAlign(TextAlign.Center)
        .margin({ top: 8, left: 30, right: 30 })
      if (this.books.length === 0) {
        Button('导入本地电子书')
          .height(44)
          .fontSize(15)
          .backgroundColor('#A96068')
          .fontColor('#FFFFFF')
          .margin({ top: 18 })
          .onClick(() => {
            this.importBooks();
          })
      }
    }
    .width('100%')
    .layoutWeight(1)
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  private bottomBar() {
    Row() {
      Column() {
        Text('书架')
          .fontSize(15)
          .fontWeight(FontWeight.Bold)
          .fontColor('#A96068')
        Text('LIBRARY')
          .fontSize(9)
          .fontColor('#B99197')
          .margin({ top: 2 })
      }
      .layoutWeight(1)
      .onClick(() => {
      })
      Column() {
        Text('转换')
          .fontSize(15)
          .fontColor('#6F5E56')
        Text('TXT')
          .fontSize(9)
          .fontColor('#A7958C')
          .margin({ top: 2 })
      }
      .layoutWeight(1)
      .onClick(() => {
        this.openConversion(this.selectedIds.slice(), 'convert');
      })
      Column() {
        Text('设置')
          .fontSize(15)
          .fontColor('#6F5E56')
        Text('SETTINGS')
          .fontSize(9)
          .fontColor('#A7958C')
          .margin({ top: 2 })
      }
      .layoutWeight(1)
      .onClick(() => {
        this.openSettings();
      })
    }
    .width('100%')
    .height(58)
    .backgroundColor('#FFFBF7')
    .border({ width: { top: 1 }, color: '#ECE0D8' })
  }

  @Builder
  private folderManagerOverlay() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#66000000')
        .onClick(() => {
          this.folderManagerVisible = false;
        })
      Column() {
        Row() {
          Text(this.folderManagerMode === 'move' ? `移动 ${this.selectedIds.length} 本书` : '文件夹管理')
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor('#302722')
            .layoutWeight(1)
          Button('关闭')
            .height(32)
            .fontSize(12)
            .backgroundColor('#F1E4DE')
            .fontColor('#7A5558')
            .onClick(() => {
              this.folderManagerVisible = false;
            })
        }
        .width('100%')

        if (this.folderManagerMode === 'move') {
          Text('选择目标文件夹；也可以新建一个文件夹并立即移入。')
            .fontSize(12)
            .fontColor('#8A7B72')
            .width('100%')
            .margin({ top: 6, bottom: 8 })
          Scroll() {
            Column() {
              if (this.folders.length === 0) {
                Text('还没有文件夹，请在下方新建。')
                  .fontSize(13)
                  .fontColor('#8A7B72')
                  .margin({ top: 8, bottom: 8 })
              }
              ForEach(this.folders, (folder: string) => {
                Row() {
                  Text(folder)
                    .fontSize(14)
                    .fontColor('#3D302B')
                    .layoutWeight(1)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                  Text(`${this.folderCount(folder)} 本`)
                    .fontSize(11)
                    .fontColor('#9A8B82')
                    .margin({ right: 8 })
                  Button('移入')
                    .height(30)
                    .fontSize(12)
                    .backgroundColor('#6F8FA9')
                    .fontColor('#FFFFFF')
                    .onClick(() => {
                      this.moveSelectedTo(folder);
                    })
                }
                .width('100%')
                .padding({ top: 6, bottom: 6 })
                .border({ width: { bottom: 1 }, color: '#F0E4DE' })
              }, (folder: string) => folder)
              Button('移到未分类')
                .height(32)
                .fontSize(12)
                .backgroundColor('#F1E4DE')
                .fontColor('#6F5859')
                .margin({ top: 8 })
                .onClick(() => {
                  this.moveSelectedTo('');
                })
            }
            .width('100%')
          }
          .width('100%')
          .constraintSize({ maxHeight: 270 })
          .scrollBar(BarState.Auto)
          .align(Alignment.TopStart)
          TextInput({ text: this.moveNewName, placeholder: '新建文件夹名称' })
            .height(38)
            .fontSize(13)
            .width('100%')
            .margin({ top: 10 })
            .onChange((value: string) => {
              this.moveNewName = value;
              this.moveError = '';
            })
          Button('新建文件夹并移动')
            .height(36)
            .fontSize(13)
            .backgroundColor('#A96068')
            .fontColor('#FFFFFF')
            .margin({ top: 8 })
            .onClick(() => {
              this.createAndMoveSelected();
            })
          if (this.moveError.length > 0) {
            Text(this.moveError)
              .fontSize(12)
              .fontColor('#B23D48')
              .width('100%')
              .margin({ top: 6 })
          }
        } else {
          Text('重命名会同步更新其中书本；删除文件夹后书本回到未分类，书本文件不会被删除。')
            .fontSize(12)
            .fontColor('#8A7B72')
            .width('100%')
            .margin({ top: 6, bottom: 8 })
          Button('＋新建文件夹')
            .height(34)
            .fontSize(13)
            .backgroundColor('#A96068')
            .fontColor('#FFFFFF')
            .margin({ bottom: 8 })
            .onClick(() => this.openCreateFolder())
          if (this.folders.length === 0) {
            Text('还没有文件夹。点“＋新建文件夹”开始整理书架，随后可多选书并移动到文件夹。')
              .fontSize(13)
              .fontColor('#8A7B72')
              .lineHeight(21)
              .width('100%')
              .margin({ top: 8, bottom: 8 })
          } else {
            Scroll() {
              Column() {
                ForEach(this.folders, (folder: string) => {
                  Row() {
                    Text(folder)
                      .fontSize(14)
                      .fontColor('#3D302B')
                      .layoutWeight(1)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                    Text(`${this.folderCount(folder)} 本`)
                      .fontSize(11)
                      .fontColor('#9A8B82')
                      .margin({ right: 6 })
                    Button('重命名')
                      .height(30)
                      .fontSize(11)
                      .backgroundColor('#F1E4DE')
                      .fontColor('#6F5859')
                      .margin({ right: 5 })
                      .onClick(() => this.openRenameFolder(folder))
                    Button('删除')
                      .height(30)
                      .fontSize(11)
                      .backgroundColor('#F7E5E1')
                      .fontColor('#A44750')
                      .onClick(() => this.confirmDeleteFolder(folder))
                  }
                  .width('100%')
                  .padding({ top: 6, bottom: 6 })
                  .border({ width: { bottom: 1 }, color: '#F0E4DE' })
                }, (folder: string) => folder)
              }
              .width('100%')
            }
            .width('100%')
            .constraintSize({ maxHeight: 290 })
            .scrollBar(BarState.Auto)
            .align(Alignment.TopStart)
          }
        }
      }
      .width('88%')
      .padding(18)
      .backgroundColor('#FFFBF7')
      .borderRadius(18)
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  private folderEditOverlay() {
    Stack({ alignContent: Alignment.Center }) {
      Column()
        .width('100%')
        .height('100%')
        .backgroundColor('#77000000')
        .onClick(() => {
          this.folderEditVisible = false;
        })
      Column() {
        Text(this.folderEditMode === 'rename' ? '重命名文件夹' : '新建文件夹')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor('#302722')
          .width('100%')
        Text(this.folderEditMode === 'rename' ? `原名称：${this.folderEditOld}` :
          '文件夹名称最多 36 个字符；保存在本机，可直接筛选其中的书。')
          .fontSize(12)
          .fontColor('#8A7B72')
          .width('100%')
          .margin({ top: 6 })
        TextInput({ text: this.folderEditName, placeholder: '文件夹名称' })
          .height(42)
          .fontSize(14)
          .width('100%')
          .margin({ top: 12 })
          .onChange((value: string) => {
            this.folderEditName = value;
            this.folderEditError = '';
          })
        if (this.folderEditError.length > 0) {
          Text(this.folderEditError)
            .fontSize(12)
            .fontColor('#B23D48')
            .width('100%')
            .margin({ top: 6 })
        }
        Row({ space: 10 }) {
          Button('取消')
            .layoutWeight(1)
            .height(38)
            .backgroundColor('#F1E4DE')
            .fontColor('#6E4E4F')
            .onClick(() => {
              this.folderEditVisible = false;
            })
          Button(this.folderEditMode === 'rename' ? '保存' : '创建')
            .layoutWeight(1)
            .height(38)
            .backgroundColor('#A96068')
            .fontColor('#FFFFFF')
            .onClick(() => {
              this.submitFolderEdit();
            })
        }
        .width('100%')
        .margin({ top: 11 })
      }
      .width('86%')
      .padding(18)
      .backgroundColor('#FFFBF7')
      .borderRadius(18)
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  private exportOverlay() {
    Column() {
      Column({ space: 12 }) {
        LoadingProgress()
          .width(42)
          .height(42)
          .color('#A96068')
        Text('正在导出书本')
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor('#3C302A')
        Text(this.exportMessage)
          .fontSize(12)
          .fontColor('#806F66')
          .textAlign(TextAlign.Center)
      }
      .padding(24)
      .width('82%')
      .backgroundColor('#FFFBF7')
      .borderRadius(18)
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .backgroundColor('#66000000')
  }

  @Builder
  private folderCard(folder: string) {
    Column() {
      if (this.folderCover(folder).length > 0) {
        Image(uriForPath(this.folderCover(folder)))
          .width(76)
          .height(92)
          .objectFit(ImageFit.Cover)
          .borderRadius(10)
          .backgroundColor('#EADDD7')
      } else {
        Text('📁')
          .fontSize(52)
          .width(76)
          .height(92)
          .textAlign(TextAlign.Center)
      }
      Text(this.folderDisplayName(folder))
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor('#4B3C36')
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .margin({ top: 8 })
      Text(`${this.folderBookList(folder).length} 本`)
        .fontSize(11)
        .fontColor('#9A8076')
        .margin({ top: 2 })
      Text(`最近：${snippet(this.folderRecentTitle(folder), 16)}`)
        .fontSize(10)
        .fontColor('#A39085')
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
        .margin({ top: 3 })
    }
    .width('100%')
    .padding(10)
    .backgroundColor('#FFFBF7')
    .borderRadius(16)
    .onClick(() => {
      this.chooseGroup(folder);
    })
  }

  @Builder
  private folderIconView() {
    Grid() {
      ForEach(this.foldersForView(), (folder: string) => {
        GridItem() {
          this.folderCard(folder)
        }
      }, (folder: string) => `folder_${folder}`)
    }
    .columnsTemplate('1fr 1fr')
    .columnsGap(12)
    .rowsGap(12)
    .padding({ left: 14, right: 14, top: 8, bottom: 14 })
    .layoutWeight(1)
    .scrollBar(BarState.Off)
  }

  build() {
    Stack() {
      Column() {
        Row() {
          Column() {
            Text(APP_NAME)
              .fontSize(27)
              .fontWeight(FontWeight.Bold)
              .fontColor('#9E5661')
            Text('长按书籍编辑文件夹/标签 · 离线阅读 · 无广告')
              .fontSize(11)
              .fontColor('#99877E')
              .margin({ top: 2 })
          }
          .alignItems(HorizontalAlign.Start)
          .layoutWeight(1)

          Button(this.nextViewLabel())
            .height(34)
            .fontSize(12)
            .backgroundColor('#F0E2DB')
            .fontColor('#765A5B')
            .margin({ right: 6 })
            .onClick(() => {
              this.toggleView();
            })
          Button(this.selecting ? '完成' : '多选')
            .height(34)
            .fontSize(12)
            .backgroundColor('#F0E2DB')
            .fontColor('#765A5B')
            .margin({ right: 6 })
            .onClick(() => {
              if (this.selecting) {
                this.clearSelection();
              } else {
                this.selecting = true;
              }
            })
          Button('导入')
            .height(34)
            .fontSize(13)
            .backgroundColor('#A96068')
            .fontColor('#FFFFFF')
            .onClick(() => {
              this.importBooks();
            })
        }
        .width('100%')
        .padding({ left: 18, right: 16, top: 14, bottom: 8 })

        if (this.selecting) {
          Column() {
            Row() {
              Button('取消')
                .height(32)
                .fontSize(12)
                .backgroundColor('#F2E5DF')
                .fontColor('#71585A')
                .onClick(() => this.clearSelection())
              Text(`已选 ${this.selectedIds.length} 本`)
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor('#4B3C36')
                .margin({ left: 10 })
                .layoutWeight(1)
              Button(this.selectedIds.length === this.filteredBooks().length ? '取消全选' : '全选')
                .height(32)
                .fontSize(12)
                .backgroundColor('#F2E5DF')
                .fontColor('#71585A')
                .onClick(() => this.toggleSelectAll())
            }
            .width('100%')
            Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start, alignItems: ItemAlign.Center }) {
              Button('转 TXT')
                .height(34)
                .fontSize(12)
                .backgroundColor('#A96068')
                .fontColor('#FFFFFF')
                .margin({ right: 8, bottom: 6 })
                .onClick(() => this.openConversion(this.selectedIds.slice(), 'convert'))
              Button('拆分')
                .height(34)
                .fontSize(12)
                .backgroundColor('#8A6B86')
                .fontColor('#FFFFFF')
                .margin({ right: 8, bottom: 6 })
                .onClick(() => this.openConversion(this.selectedIds.slice(), 'split'))
              Button('移动到文件夹')
                .height(34)
                .fontSize(12)
                .backgroundColor('#6F8FA9')
                .fontColor('#FFFFFF')
                .margin({ right: 8, bottom: 6 })
                .onClick(() => this.openFolderManager('move'))
              Button('导出')
                .height(34)
                .fontSize(12)
                .backgroundColor('#5B8C74')
                .fontColor('#FFFFFF')
                .margin({ right: 8, bottom: 6 })
                .onClick(() => this.exportSelectedBooks())
              Button('删除')
                .height(34)
                .fontSize(12)
                .backgroundColor('#F7E5E1')
                .fontColor('#A44750')
                .margin({ right: 8, bottom: 6 })
                .onClick(() => this.confirmDelete(this.selectedIds.slice()))
            }
            .width('100%')
            .margin({ top: 4 })
          }
          .width('100%')
          .padding({ left: 16, right: 16, bottom: 6 })
        } else {
          Row({ space: 8 }) {
            TextInput({ text: this.query, placeholder: '搜索书名或作者' })
              .height(38)
              .fontSize(13)
              .backgroundColor('#FFFBF7')
              .layoutWeight(1)
              .onChange((value: string) => {
                this.query = value;
              })
            Button(`排序：${this.sortLabel()}`)
              .height(38)
              .fontSize(12)
              .backgroundColor('#EEDFD8')
              .fontColor('#71585A')
              .onClick(() => {
                this.cycleSort();
              })
          }
          .width('100%')
          .padding({ left: 16, right: 16, bottom: 6 })

          Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start, alignItems: ItemAlign.Center }) {
            Button('全部')
              .height(30)
              .fontSize(12)
              .backgroundColor(this.groupFilter.length === 0 ? '#A96068' : '#F0E2DB')
              .fontColor(this.groupFilter.length === 0 ? '#FFFFFF' : '#71585A')
              .margin({ right: 8, bottom: 6 })
              .onClick(() => {
                this.chooseGroup('');
              })
            Button('未分类')
              .height(30)
              .fontSize(12)
              .backgroundColor(this.groupFilter === UNFILED_FILTER ? '#A96068' : '#F0E2DB')
              .fontColor(this.groupFilter === UNFILED_FILTER ? '#FFFFFF' : '#71585A')
              .margin({ right: 8, bottom: 6 })
              .onClick(() => {
                this.chooseGroup(UNFILED_FILTER);
              })
            ForEach(this.folders, (group: string) => {
              Button(group)
                .height(30)
                .fontSize(12)
                .backgroundColor(this.groupFilter === group ? '#A96068' : '#F0E2DB')
                .fontColor(this.groupFilter === group ? '#FFFFFF' : '#71585A')
                .margin({ right: 8, bottom: 6 })
                .onClick(() => {
                  this.chooseGroup(group);
                })
            }, (group: string) => group)
            Button('＋新建文件夹')
              .height(30)
              .fontSize(12)
              .backgroundColor('#F6EAE4')
              .fontColor('#7A5558')
              .margin({ right: 8, bottom: 6 })
              .onClick(() => this.openCreateFolder())
            Button('管理')
              .height(30)
              .fontSize(12)
              .backgroundColor('#F6EAE4')
              .fontColor('#7A5558')
              .margin({ right: 8, bottom: 6 })
              .onClick(() => this.openFolderManager('manage'))
          }
          .width('100%')
          .padding({ left: 16, right: 16 })
          .margin({ bottom: 4 })
        }

        if (this.viewMode === 'folder' && this.groupFilter.length === 0) {
          if (this.foldersForView().length === 0) {
            this.emptyView()
          } else {
            this.folderIconView()
          }
        } else if (this.filteredBooks().length === 0) {
          this.emptyView()
        } else if (this.viewMode === 'grid' || this.viewMode === 'folder') {
          Grid() {
            ForEach(this.filteredBooks(), (book: Book) => {
              GridItem() {
                this.gridCard(book)
              }
            }, (book: Book) => this.bookRenderKey(book))
          }
          .columnsTemplate('1fr 1fr')
          .columnsGap(12)
          .rowsGap(12)
          .padding({ left: 14, right: 14, top: 8, bottom: 14 })
          .layoutWeight(1)
          .scrollBar(BarState.Off)
        } else {
          List({ space: 10 }) {
            ForEach(this.filteredBooks(), (book: Book) => {
              ListItem() {
                this.listCard(book)
              }
            }, (book: Book) => this.bookRenderKey(book))
          }
          .padding({ left: 14, right: 14, top: 6, bottom: 14 })
          .layoutWeight(1)
          .scrollBar(BarState.Off)
        }

        this.bottomBar()
      }
      .width('100%')
      .height('100%')
      .backgroundColor('#F7F0E9')

      if (this.importing) {
        Column() {
          Column({ space: 12 }) {
            LoadingProgress()
              .width(42)
              .height(42)
              .color('#A96068')
            Text('正在导入本地电子书')
              .fontSize(16)
              .fontWeight(FontWeight.Medium)
              .fontColor('#3C302A')
            Text(this.importMessage)
              .fontSize(12)
              .fontColor('#806F66')
              .textAlign(TextAlign.Center)
          }
          .padding(24)
          .width('82%')
          .backgroundColor('#FFFBF7')
          .borderRadius(18)
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor('#66000000')
      }

      if (this.exporting) {
        this.exportOverlay()
      }

      if (this.detailBookId.length > 0) {
        BookDetailSheet({
          visible: true,
          bookId: this.detailBookId,
          onClose: () => this.closeDetail(),
          onRead: (bookId: string) => {
            this.detailBookId = '';
            this.openReader(bookId);
          },
          onConvert: (bookId: string) => {
            this.detailBookId = '';
            this.openConversion([bookId], 'convert');
          },
          onSplit: (bookId: string) => {
            this.detailBookId = '';
            this.openConversion([bookId], 'split');
          },
          onDelete: (bookId: string) => {
            this.detailBookId = '';
            this.confirmDelete([bookId]);
          },
          onChanged: () => this.reload()
        })
      }

      if (this.folderManagerVisible) {
        this.folderManagerOverlay()
      }

      if (this.folderEditVisible) {
        this.folderEditOverlay()
      }
    }
    .width('100%')
    .height('100%')
  }
}
