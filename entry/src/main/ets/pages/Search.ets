import { router, promptAction } from '@kit.ArkUI';
import { AppService } from '../services/AppService';
import { SearchResult } from '../model/Models';
import { ReaderRouteParams, SearchRouteParams } from '../model/RouteParams';
import { describeError } from '../common/Errors';
import { SearchService } from '../services/SearchService';

@Entry
@Component
struct SearchPage {
  @State bookId: string = '';
  @State bookTitle: string = '';
  @State query: string = '';
  @State searchedQuery: string = '';
  @State results: SearchResult[] = [];
  @State searching: boolean = false;
  @State searched: boolean = false;
  @State errorText: string = '';

  aboutToAppear(): void {
    const params = router.getParams() as SearchRouteParams;
    if (params !== undefined && params !== null && params.bookId !== undefined) {
      this.bookId = params.bookId;
      const book = AppService.get().getBook(this.bookId);
      if (book !== undefined) {
        this.bookTitle = book.title;
      }
    }
  }

  private async runSearch(): Promise<void> {
    const needle = this.query.trim();
    this.errorText = '';
    if (needle.length === 0) {
      this.results = [];
      this.searched = false;
      return;
    }
    const app = AppService.get();
    const book = app.getBook(this.bookId);
    if (book === undefined) {
      this.errorText = '找不到这本书。';
      return;
    }
    this.searching = true;
    this.searchedQuery = needle;
    try {
      const document = await app.getDocument(book);
      this.results = await SearchService.search(document, needle);
      this.searched = true;
    } catch (error) {
      this.results = [];
      this.errorText = describeError(error as Object);
    } finally {
      this.searching = false;
    }
  }

  private async openResult(result: SearchResult): Promise<void> {
    try {
      const params: ReaderRouteParams = {
        bookId: this.bookId,
        chapterIndex: result.chapterIndex,
        blockIndex: result.blockIndex
      };
      await router.pushUrl({ url: 'pages/Reader', params: params });
    } catch (error) {
      promptAction.showToast({ message: describeError(error as Object) });
    }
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
          Text('全文搜索')
            .fontSize(19)
            .fontWeight(FontWeight.Bold)
            .fontColor('#3A2F2A')
          Text(this.bookTitle)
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

      Row({ space: 8 }) {
        TextInput({ text: this.query, placeholder: '输入关键词，在当前书籍中搜索' })
          .height(40)
          .fontSize(14)
          .backgroundColor('#FFFBF7')
          .layoutWeight(1)
          .onChange((value: string) => {
            this.query = value;
          })
          .onSubmit(() => {
            this.runSearch();
          })
        Button(this.searching ? '搜索中' : '搜索')
          .height(40)
          .fontSize(13)
          .backgroundColor('#A96068')
          .fontColor('#FFFFFF')
          .enabled(!this.searching)
          .onClick(() => {
            this.runSearch();
          })
      }
      .width('100%')
      .padding({ left: 16, right: 16, bottom: 8 })

      if (this.searching) {
        Column() {
          LoadingProgress()
            .width(38)
            .height(38)
            .color('#A96068')
          Text('正在分块搜索正文，请稍候…')
            .fontSize(13)
            .fontColor('#7E6E64')
            .margin({ top: 8 })
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else if (this.errorText.length > 0) {
        Text(this.errorText)
          .fontSize(14)
          .fontColor('#A44750')
          .padding(20)
          .width('100%')
      } else if (this.searched && this.results.length === 0) {
        Column() {
          Text('没有找到匹配内容')
            .fontSize(17)
            .fontWeight(FontWeight.Medium)
            .fontColor('#3C302A')
          Text(`没有找到“${this.searchedQuery}”。可以换一个关键词，或检查 TXT 源编码设置。`)
            .fontSize(13)
            .fontColor('#8B7B72')
            .lineHeight(21)
            .textAlign(TextAlign.Center)
            .margin({ top: 8, left: 26, right: 26 })
        }
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else if (!this.searched) {
        Column() {
          Text('搜索当前书籍的全部章节')
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor('#3C302A')
          Text('结果最多保留 500 条；搜索在异步任务中逐章执行，不阻塞界面。点击结果可跳转到对应段落。')
            .fontSize(13)
            .fontColor('#8B7B72')
            .lineHeight(21)
            .textAlign(TextAlign.Center)
            .margin({ top: 8, left: 26, right: 26 })
        }
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
      } else {
        Text(`找到 ${this.results.length} 条结果（关键词：${this.searchedQuery}）`)
          .fontSize(12)
          .fontColor('#7E6E64')
          .width('100%')
          .padding({ left: 16, right: 16, top: 2, bottom: 6 })
        List({ space: 8 }) {
          ForEach(this.results, (result: SearchResult, index: number) => {
            ListItem() {
              Column() {
                Row() {
                  Text(`${index + 1}. ${result.chapterTitle}`)
                    .fontSize(13)
                    .fontColor('#8A5260')
                    .fontWeight(FontWeight.Medium)
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .layoutWeight(1)
                  Text(`第 ${result.blockIndex + 1} 段`)
                    .fontSize(11)
                    .fontColor('#9C8A80')
                }
                .width('100%')
                Text(result.excerpt)
                  .fontSize(13)
                  .fontColor('#443832')
                  .lineHeight(21)
                  .width('100%')
                  .margin({ top: 5 })
              }
              .width('100%')
              .padding(12)
              .backgroundColor('#FFFBF7')
              .borderRadius(12)
              .border({ width: 1, color: '#EFE2DA' })
              .onClick(() => {
                this.openResult(result);
              })
            }
          }, (result: SearchResult) => `${result.chapterIndex}_${result.blockIndex}_${result.matchStart}_${result.matchLength}`)
        }
        .padding({ left: 14, right: 14, bottom: 16 })
        .layoutWeight(1)
        .scrollBar(BarState.Auto)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F7F0E9')
  }
}
