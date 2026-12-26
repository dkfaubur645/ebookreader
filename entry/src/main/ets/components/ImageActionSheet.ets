@Component
export struct ImageActionSheet {
  @Prop visible: boolean = false;
  @Prop fileName: string = '';
  @Prop originalHref: string = '';
  @Prop localPath: string = '';
  onClose: () => void = () => {
  };
  onView: () => void = () => {
  };
  onSave: () => void = () => {
  };
  onCopyInfo: () => void = () => {
  };
  onCopyName: () => void = () => {
  };
  onSaveToAlbum: () => void = () => {
  };
  onShare: () => void = () => {
  };
  onUnavailable: (message: string) => void = () => {
  };

  // Dispatch by an explicit action id instead of forwarding a closure through
  // a parameterised @Builder. This keeps every row's click handler direct and
  // avoids by-value builder parameters holding stale/undefined callbacks.
  private handleAction(actionId: number): void {
    if (actionId === 0) {
      this.onSave();
    } else if (actionId === 1) {
      this.onView();
    } else if (actionId === 2) {
      this.onCopyInfo();
    } else if (actionId === 3) {
      this.onCopyName();
    } else if (actionId === 4) {
      this.onSaveToAlbum();
    } else if (actionId === 5) {
      this.onShare();
    } else if (actionId === 6) {
      this.onUnavailable('当前版本未接入系统 OCR 文字识别。');
    }
  }

  @Builder
  private menuRow(label: string, hint: string, actionId: number) {
    Column() {
      Text(label)
        .fontSize(16)
        .fontColor('#3A302B')
        .width('100%')
      if (hint.length > 0) {
        Text(hint)
          .fontSize(11)
          .fontColor('#95857C')
          .margin({ top: 2 })
          .width('100%')
      }
    }
    .width('100%')
    .padding({ top: 12, bottom: 12 })
    .onClick(() => this.handleAction(actionId))
  }

  build() {
    if (this.visible) {
      Stack({ alignContent: Alignment.Bottom }) {
        Column()
          .width('100%')
          .height('100%')
          .backgroundColor('#66000000')
          .onClick(() => this.onClose())
        Scroll() {
          Column() {
            Text('图片操作')
              .fontSize(17)
              .fontWeight(FontWeight.Bold)
              .fontColor('#302722')
              .width('100%')
              .margin({ bottom: 4 })
            Text(`${this.fileName.length > 0 ? this.fileName : '图片'} · 所有操作异步执行，不阻塞阅读`)
              .fontSize(11)
              .fontColor('#95857C')
              .width('100%')
              .margin({ bottom: 6 })
            Divider().color('#E8DAD2')
            this.menuRow('保存图片到文件', '通过系统保存选择器选择位置', 0)
            this.menuRow('查看大图', '全屏查看、缩放、拖动', 1)
            this.menuRow('复制图片信息/路径', '仅文本剪贴板：文件名、相对路径、本地路径', 2)
            this.menuRow('复制图片地址/文件名', '适用于带资源路径的 EPUB / HTML / Markdown 等', 3)
            this.menuRow('保存到相册', '系统确认后写入设备相册，无需额外权限', 4)
            this.menuRow('分享图片', '打开系统分享面板，选择接收应用', 5)
            this.menuRow('OCR 识别文字（不可用）', '当前版本未接入系统 OCR 能力', 6)
            Button('取消')
              .width('100%')
              .height(40)
              .margin({ top: 8 })
              .backgroundColor('#F1E4DE')
              .fontColor('#6E4E4F')
              .onClick(() => this.onClose())
          }
          .width('100%')
          .padding({ left: 20, right: 20, top: 18, bottom: 24 })
        }
        .width('100%')
        .constraintSize({ maxHeight: '92%' })
        .backgroundColor('#FFFBF7')
        .borderRadius({ topLeft: 22, topRight: 22 })
        .scrollBar(BarState.Off)
      }
      .width('100%')
      .height('100%')
    }
  }
}
