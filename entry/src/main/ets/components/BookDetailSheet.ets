import { promptAction } from '@kit.ArkUI';
import { AppService } from '../services/AppService';
import { describeError } from '../common/Errors';
import { formatBytes, naturalCompare } from '../common/Util';
import { uriForPath } from '../services/FileService';
import { formatDisplayName } from '../parser/ParserRegistry';

@Component
export struct BookDetailSheet {
  @Prop visible: boolean = false;
  @Prop bookId: string = '';
  onClose: () => void = () => {
  };
  onRead: (bookId: string) => void = () => {
  };
  onConvert: (bookId: string) => void = () => {
  };
  onSplit: (bookId: string) => void = () => {
  };
  onDelete: (bookId: string) => void = () => {
  };
  onChanged: () => void = () => {
  };
  @State title: string = '';
  @State author: string = '';
  @State group: string = '';
  @State folders: string[] = [];
  @State tagsText: string = '';
  @State coverPath: string = '';
  @State progressPercent: number = 0;
  @State formatLabel: string = '';
  @State chapterCount: number = 0;
  @State wordCount: number = 0;
  @State fileSize: number = 0;
  @State loaded: boolean = false;

  aboutToAppear(): void {
    this.loadBook();
  }

  private loadBook(): void {
    const book = AppService.get().getBook(this.bookId);
    if (book === undefined) {
      return;
    }
    this.title = book.title;
    this.author = book.author;
    this.group = book.group;
    this.folders = AppService.get().getFolders().slice()
      .sort((a: string, b: string): number => naturalCompare(a, b));
    this.tagsText = book.tags.join('，');
    this.coverPath = book.coverPath;
    this.progressPercent = Math.round(book.progress * 100);
    this.formatLabel = formatDisplayName(book.format);
    this.chapterCount = book.chapterCount;
    this.wordCount = book.wordCount;
    this.fileSize = book.fileSize;
    this.loaded = true;
  }

  private async saveMeta(): Promise<void> {
    try {
      const tags = this.tagsText.split(/[,，、;；\n]+/).map((tag: string): string => tag.trim())
        .filter((tag: string): boolean => tag.length > 0);
      await AppService.get().updateBookMeta(this.bookId, this.group, tags);
      const updated = AppService.get().getBook(this.bookId);
      if (updated !== undefined) {
        this.group = updated.group;
      }
      this.folders = AppService.get().getFolders().slice()
        .sort((a: string, b: string): number => naturalCompare(a, b));
      this.tagsText = tags.join('，');
      this.onChanged();
      promptAction.showToast({ message: '已保存文件夹与标签' });
    } catch (error) {
      promptAction.showToast({ message: describeError(error as Object) });
    }
  }

  private async exportBook(): Promise<void> {
    try {
      const uri = await AppService.get().exportBookToDevice(this.bookId);
      if (uri.length > 0) {
        promptAction.showToast({ message: '已导出书本到所选位置' });
      }
    } catch (error) {
      promptAction.showToast({ message: describeError(error as Object) });
    }
  }

  @Builder
  private actionButton(label: string, action: () => void, primary: boolean = false) {
    Button(label)
      .height(36)
      .fontSize(13)
      .fontColor(primary ? '#FFFFFF' : '#6E4E4F')
      .backgroundColor(primary ? '#A96068' : '#F4E8E3')
      .margin({ right: 8, bottom: 8 })
      .onClick(() => action())
  }

  build() {
    if (this.visible) {
      Stack({ alignContent: Alignment.Bottom }) {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor('#66000000')
          .onClick(() => this.onClose())
        Column() {
          Row() {
            Text('书籍详情')
              .fontSize(19)
              .fontWeight(FontWeight.Bold)
              .fontColor('#302722')
              .layoutWeight(1)
            Button('关闭')
              .height(34)
              .fontSize(13)
              .backgroundColor('#F1E4DE')
              .fontColor('#7A5558')
              .onClick(() => this.onClose())
          }
          .width('100%')
          .margin({ bottom: 10 })

          Scroll() {
            Column() {
              Row() {
                if (this.coverPath.length > 0) {
                  Image(uriForPath(this.coverPath))
                    .width(82)
                    .height(112)
                    .objectFit(ImageFit.Cover)
                    .borderRadius(8)
                }
                Column() {
                  Text(this.title)
                    .fontSize(17)
                    .fontWeight(FontWeight.Bold)
                    .fontColor('#302722')
                    .maxLines(2)
                  Text(this.author.length > 0 ? this.author : '作者未知')
                    .fontSize(13)
                    .fontColor('#7C6B62')
                    .margin({ top: 4 })
                  Text(`${this.formatLabel} · ${this.chapterCount} 章 · ${this.wordCount} 字`)
                    .fontSize(12)
                    .fontColor('#8F7E75')
                    .margin({ top: 6 })
                  Text(`文件 ${formatBytes(this.fileSize)} · 已读 ${this.progressPercent}%`)
                    .fontSize(12)
                    .fontColor('#8F7E75')
                    .margin({ top: 4 })
                }
                .alignItems(HorizontalAlign.Start)
                .margin({ left: 12 })
                .layoutWeight(1)
              }
              .width('100%')

              Text('文件夹')
                .fontSize(13)
                .fontColor('#5A4A42')
                .width('100%')
                .margin({ top: 14, bottom: 4 })
              Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start, alignItems: ItemAlign.Center }) {
                Button('未分类')
                  .height(30)
                  .fontSize(12)
                  .backgroundColor(this.group.length === 0 ? '#A96068' : '#F1E4DE')
                  .fontColor(this.group.length === 0 ? '#FFFFFF' : '#6F5859')
                  .margin({ right: 7, bottom: 6 })
                  .onClick(() => {
                    this.group = '';
                  })
                ForEach(this.folders, (folder: string) => {
                  Button(folder)
                    .height(30)
                    .fontSize(12)
                    .backgroundColor(this.group === folder ? '#A96068' : '#F1E4DE')
                    .fontColor(this.group === folder ? '#FFFFFF' : '#6F5859')
                    .margin({ right: 7, bottom: 6 })
                    .onClick(() => {
                      this.group = folder;
                    })
                }, (folder: string) => folder)
              }
              .width('100%')
              TextInput({ text: this.group, placeholder: '选择上方文件夹，或输入新文件夹名称' })
                .height(40)
                .fontSize(14)
                .onChange((value: string) => {
                  this.group = value;
                })
              Text('标签（用逗号、顿号或换行分隔）')
                .fontSize(13)
                .fontColor('#5A4A42')
                .width('100%')
                .margin({ top: 8, bottom: 4 })
              TextInput({ text: this.tagsText, placeholder: '例如：轻小说，收藏' })
                .height(40)
                .fontSize(14)
                .onChange((value: string) => {
                  this.tagsText = value;
                })
              Button('保存文件夹与标签')
                .height(36)
                .fontSize(13)
                .backgroundColor('#A96068')
                .fontColor('#FFFFFF')
                .margin({ top: 8 })
                .onClick(() => {
                  this.saveMeta();
                })

              Divider().color('#EADBD2').margin({ top: 14, bottom: 10 })
              Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start, alignItems: ItemAlign.Center }) {
                this.actionButton('开始阅读', () => this.onRead(this.bookId), true)
                this.actionButton('转换为 TXT', () => this.onConvert(this.bookId))
                this.actionButton('拆分文档', () => this.onSplit(this.bookId))
                this.actionButton('导出书本', () => this.exportBook())
              }
              .width('100%')
              Button('从书架删除')
                .height(36)
                .fontSize(13)
                .fontColor('#9B404A')
                .backgroundColor('#FBEAE6')
                .margin({ top: 8, bottom: 10 })
                .onClick(() => this.onDelete(this.bookId))
            }
            .width('100%')
          }
          .constraintSize({ maxHeight: 560 })
          .scrollBar(BarState.Auto)
        }
        .width('100%')
        .padding({ left: 18, right: 18, top: 18, bottom: 22 })
        .backgroundColor('#FFFBF7')
        .borderRadius({ topLeft: 22, topRight: 22 })
      }
      .width('100%')
      .height('100%')
    }
  }
}
