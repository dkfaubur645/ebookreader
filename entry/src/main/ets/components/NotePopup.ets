import { NoteItem } from '../model/Models';

@Component
export struct NotePopup {
  @Prop visible: boolean = false;
  @Prop notes: NoteItem[] = [];
  @Prop index: number = 0;
  onClose: () => void = () => {
  };
  onPrev: () => void = () => {
  };
  onNext: () => void = () => {
  };

  private currentNote(): NoteItem {
    const safe = Math.min(Math.max(0, this.index), Math.max(0, this.notes.length - 1));
    return this.notes[safe];
  }

  @Builder
  private panel() {
    Column() {
      Row() {
        Column() {
          Text(this.currentNote().title)
            .fontSize(19)
            .fontWeight(FontWeight.Bold)
            .fontColor('#302722')
          Text(`${this.currentNote().source} · ${this.index + 1}/${this.notes.length}`)
            .fontSize(12)
            .fontColor('#8A7B72')
            .margin({ top: 4 })
        }
        .alignItems(HorizontalAlign.Start)
        .layoutWeight(1)

        Button('关闭')
          .fontSize(13)
          .height(34)
          .backgroundColor('#F1E4DE')
          .fontColor('#8A4954')
          .onClick(() => this.onClose())
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)

      Divider().color('#E8DAD2').margin({ top: 12, bottom: 12 })

      Scroll() {
        Text(this.currentNote().body)
          .fontSize(16)
          .lineHeight(26)
          .fontColor('#3A302B')
          .copyOption(CopyOptions.LocalDevice)
          .width('100%')
      }
      .width('100%')
      .constraintSize({ maxHeight: 340 })
      .scrollBar(BarState.Auto)
      .align(Alignment.TopStart)

      Row({ space: 12 }) {
        Button('上一条')
          .layoutWeight(1)
          .height(40)
          .enabled(this.index > 0)
          .backgroundColor('#F1E4DE')
          .fontColor('#6E4E4F')
          .onClick(() => this.onPrev())
        Button('下一条')
          .layoutWeight(1)
          .height(40)
          .enabled(this.index < this.notes.length - 1)
          .backgroundColor('#A96068')
          .fontColor('#FFFFFF')
          .onClick(() => this.onNext())
      }
      .width('100%')
      .margin({ top: 16 })
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 20, bottom: 26 })
    .backgroundColor('#FFFBF7')
    .borderRadius({ topLeft: 22, topRight: 22 })
  }

  build() {
    if (this.visible && this.notes.length > 0) {
      Stack({ alignContent: Alignment.Bottom }) {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor('#66000000')
          .onClick(() => this.onClose())
        this.panel()
      }
      .width('100%')
      .height('100%')
    }
  }
}
