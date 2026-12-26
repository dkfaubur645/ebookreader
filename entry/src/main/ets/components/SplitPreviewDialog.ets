import { SplitPreviewItem } from '../split/SplitReport';
import { formatBytes, snippet } from '../common/Util';

@Component
export struct SplitPreviewDialog {
  @Prop visible: boolean = false;
  @Prop items: SplitPreviewItem[] = [];
  @Prop warnings: string[] = [];
  @Prop totalFiles: number = 0;
  @Prop emptyIntervals: number = 0;
  @Prop unitCount: number = 0;
  @Prop charCount: number = 0;
  onCancel: () => void = () => {
  };
  onConfirm: () => void = () => {
  };

  build() {
    if (this.visible) {
      Stack({ alignContent: Alignment.Center }) {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor('#77000000')
          .onClick(() => this.onCancel())
        Column() {
          Text('拆分预览')
            .fontSize(19)
            .fontWeight(FontWeight.Bold)
            .fontColor('#302722')
            .width('100%')
          Text(`将生成 ${this.totalFiles} 个 TXT 文件 · ${this.unitCount} 个内容块 · ${this.charCount} 字符 · 空区间 ${this.emptyIntervals} 个`)
            .fontSize(12)
            .fontColor('#75675F')
            .width('100%')
            .margin({ top: 6, bottom: 8 })
          if (this.warnings.length > 0) {
            Column() {
              ForEach(this.warnings, (warning: string) => {
                Text(`! ${warning}`)
                  .fontSize(12)
                  .fontColor('#9B5B38')
                  .width('100%')
                  .margin({ bottom: 3 })
              }, (warning: string, index: number) => `${index}_${warning}`)
            }
            .width('100%')
            .padding(8)
            .backgroundColor('#FFF0DF')
            .borderRadius(8)
            .margin({ bottom: 8 })
          }
          Scroll() {
            Column() {
              ForEach(this.items, (item: SplitPreviewItem) => {
                Column() {
                  Row() {
                    Text(`${item.index + 1}. ${item.title}`)
                      .fontSize(14)
                      .fontWeight(FontWeight.Medium)
                      .fontColor('#3A302B')
                      .layoutWeight(1)
                      .maxLines(1)
                      .textOverflow({ overflow: TextOverflow.Ellipsis })
                    Text(item.empty ? '空区间' : `${item.unitCount} 块`)
                      .fontSize(11)
                      .fontColor(item.empty ? '#B04A3F' : '#8A7B72')
                  }
                  .width('100%')
                  Text(item.fileName)
                    .fontSize(12)
                    .fontColor('#8A5560')
                    .width('100%')
                    .margin({ top: 3 })
                  Text(`${item.startOffset}–${item.endOffset} 字符 · ${item.excerpt.length > 0 ? item.excerpt : '（无正文）'}`)
                    .fontSize(11)
                    .fontColor('#8B7D75')
                    .lineHeight(18)
                    .width('100%')
                    .margin({ top: 3 })
                }
                .width('100%')
                .padding({ top: 8, bottom: 8 })
                .border({ width: { bottom: 1 }, color: '#EFE2DA' })
              }, (item: SplitPreviewItem) => `${item.index}_${item.fileName}`)
            }
            .width('100%')
          }
          .constraintSize({ maxHeight: 380 })
          .scrollBar(BarState.Auto)
          .margin({ top: 4 })

          Row({ space: 10 }) {
            Button('返回调整')
              .layoutWeight(1)
              .height(40)
              .backgroundColor('#F1E4DE')
              .fontColor('#6E4E4F')
              .onClick(() => this.onCancel())
            Button('确认并开始拆分')
              .layoutWeight(1)
              .height(40)
              .backgroundColor('#A96068')
              .fontColor('#FFFFFF')
              .enabled(this.totalFiles > 0)
              .onClick(() => this.onConfirm())
          }
          .width('100%')
          .margin({ top: 12 })
        }
        .width('92%')
        .padding(18)
        .backgroundColor('#FFFBF7')
        .borderRadius(18)
      }
      .width('100%')
      .height('100%')
    }
  }
}
