import { TocItem } from '../model/Models';
import { flattenToc } from '../parser/DocumentBuilder';

@Component
export struct TocPanel {
  @Prop items: TocItem[] = [];
  @Prop currentChapter: number = -1;
  onSelect: (item: TocItem) => void = () => {
  };
  @State treeMode: boolean = true;
  @State collapsed: string[] = [];

  private isCollapsed(id: string): boolean {
    return this.collapsed.indexOf(id) >= 0;
  }

  private toggleCollapsed(id: string): void {
    const index = this.collapsed.indexOf(id);
    if (index >= 0) {
      this.collapsed = this.collapsed.filter((item: string): boolean => item !== id);
    } else {
      this.collapsed = this.collapsed.concat([id]);
    }
  }

  private visibleList(): TocItem[] {
    if (!this.treeMode) {
      return flattenToc(this.items);
    }
    const result: TocItem[] = [];
    const visit = (nodes: TocItem[]): void => {
      for (let i = 0; i < nodes.length; i++) {
        result.push(nodes[i]);
        if (nodes[i].children.length > 0 && !this.isCollapsed(nodes[i].id)) {
          visit(nodes[i].children);
        }
      }
    };
    visit(this.items);
    return result;
  }

  build() {
    Column() {
      Row() {
        Text('目录')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor('#302722')
          .layoutWeight(1)
        Button(this.treeMode ? '树形' : '列表')
          .height(32)
          .fontSize(12)
          .backgroundColor('#F1E4DE')
          .fontColor('#7A5558')
          .onClick(() => {
            this.treeMode = !this.treeMode;
          })
      }
      .width('100%')
      .margin({ bottom: 8 })

      if (this.items.length === 0) {
        Text('这本书没有可用的目录。')
          .fontSize(14)
          .fontColor('#8A7B72')
          .margin({ top: 24 })
      } else {
        List({ space: 4 }) {
          ForEach(this.visibleList(), (item: TocItem) => {
            ListItem() {
              Row({ space: 6 }) {
                if (item.children.length > 0 && this.treeMode) {
                  Text(this.isCollapsed(item.id) ? '▸' : '▾')
                    .fontSize(13)
                    .fontColor('#8A7B72')
                    .width(18)
                    .textAlign(TextAlign.Center)
                    .onClick(() => this.toggleCollapsed(item.id))
                } else {
                  Text(' ')
                    .fontSize(13)
                    .width(18)
                }
                Text(item.title)
                  .fontSize(14)
                  .fontColor(item.chapterIndex === this.currentChapter ? '#8A3F4E' : '#463A34')
                  .fontWeight(item.chapterIndex === this.currentChapter ? FontWeight.Bold : FontWeight.Normal)
                  .maxLines(2)
                  .textOverflow({ overflow: TextOverflow.Ellipsis })
                  .layoutWeight(1)
              }
              .width('100%')
              .padding({ left: 8 + Math.min(6, item.level - 1) * 12, right: 8, top: 10, bottom: 10 })
              .backgroundColor(item.chapterIndex === this.currentChapter ? '#F4E4E1' : '#00000000')
              .borderRadius(10)
              .onClick(() => {
                if (item.chapterIndex >= 0) {
                  this.onSelect(item);
                }
              })
            }
          }, (item: TocItem) => item.id)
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
