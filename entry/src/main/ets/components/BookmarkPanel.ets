import { Bookmark } from '../model/Models';
import { formatDateTime, snippet } from '../common/Util';

@Component
export struct BookmarkPanel {
  @Prop bookmarks: Bookmark[] = [];
  onSelect: (bookmark: Bookmark) => void = () => {
  };
  onDelete: (bookmarkId: string) => void = () => {
  };

  build() {
    Column() {
      Row() {
        Text('书签')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor('#302722')
          .layoutWeight(1)
        Text(`${this.bookmarks.length} 个`)
          .fontSize(12)
          .fontColor('#8A7B72')
      }
      .width('100%')
      .margin({ bottom: 8 })

      if (this.bookmarks.length === 0) {
        Text('还没有书签。在阅读器底部点击“＋书签”即可保存当前位置。')
          .fontSize(14)
          .fontColor('#8A7B72')
          .lineHeight(22)
          .margin({ top: 24 })
      } else {
        List({ space: 10 }) {
          ForEach(this.bookmarks, (bookmark: Bookmark) => {
            ListItem() {
              Column() {
                Row() {
                  Text(bookmark.chapterTitle.length > 0 ? bookmark.chapterTitle : '当前位置')
                    .fontSize(14)
                    .fontWeight(FontWeight.Medium)
                    .fontColor('#3A302B')
                    .maxLines(1)
                    .textOverflow({ overflow: TextOverflow.Ellipsis })
                    .layoutWeight(1)
                  Text(formatDateTime(bookmark.createdAt))
                    .fontSize(11)
                    .fontColor('#9A8C84')
                }
                .width('100%')
                Text(snippet(bookmark.excerpt, 110))
                  .fontSize(13)
                  .fontColor('#75675F')
                  .lineHeight(20)
                  .margin({ top: 6 })
                  .width('100%')
                Row({ space: 10 }) {
                  Button('跳转')
                    .height(32)
                    .fontSize(12)
                    .backgroundColor('#A96068')
                    .fontColor('#FFFFFF')
                    .onClick(() => this.onSelect(bookmark))
                  Button('删除')
                    .height(32)
                    .fontSize(12)
                    .backgroundColor('#F4E8E3')
                    .fontColor('#7C585B')
                    .onClick(() => this.onDelete(bookmark.id))
                }
                .width('100%')
                .margin({ top: 8 })
                .justifyContent(FlexAlign.End)
              }
              .width('100%')
              .padding(12)
              .backgroundColor('#FFFBF7')
              .borderRadius(12)
              .border({ width: 1, color: '#EFE2DA' })
            }
          }, (bookmark: Bookmark) => bookmark.id)
        }
        .layoutWeight(1)
        .width('100%')
        .scrollBar(BarState.Auto)
      }
    }
    .width('100%')
    .height('100%')
    .padding(16)
  }
}
