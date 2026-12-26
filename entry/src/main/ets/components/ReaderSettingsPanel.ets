import { ReaderSettings } from '../model/Models';
import {
  FONT_FAMILIES,
  THEME_KEYS,
  THEME_LABELS
} from '../common/Constants';
import {
  clamp,
  cloneReaderSettings,
  fontFamilyLabel,
  pageAnimationLabel,
  paletteForTheme,
  sanitizeHexColor,
  textAlignLabel
} from '../common/Util';
import { defaultReaderSettings } from '../services/AppService';

@Component
export struct ReaderSettingsPanel {
  @Prop visible: boolean = false;
  @Prop settings: ReaderSettings = defaultReaderSettings();
  onChange: (settings: ReaderSettings) => void = () => {
  };
  onClose: () => void = () => {
  };
  @State customBackground: string = '#F5EFE7';
  @State customTextColor: string = '#302722';
  @State showCustom: boolean = false;

  aboutToAppear(): void {
    this.customBackground = this.settings.customBackground;
    this.customTextColor = this.settings.customTextColor;
  }

  private cloneSettings(): ReaderSettings {
    return cloneReaderSettings(this.settings);
  }

  private changeFontSize(delta: number): void {
    const next = this.cloneSettings();
    next.fontSize = clamp(next.fontSize + delta, 12, 40);
    this.onChange(next);
  }

  private changeLineHeight(delta: number): void {
    const next = this.cloneSettings();
    next.lineHeight = Math.round(clamp(next.lineHeight + delta, 1.2, 2.4) * 10) / 10;
    this.onChange(next);
  }

  private changeMargin(delta: number): void {
    const next = this.cloneSettings();
    next.pageMargin = clamp(next.pageMargin + delta, 10, 48);
    this.onChange(next);
  }

  private setTheme(theme: string): void {
    const next = this.cloneSettings();
    next.theme = theme;
    if (theme === 'custom') {
      this.showCustom = true;
    }
    this.onChange(next);
  }

  private applyCustomColors(): void {
    const next = this.cloneSettings();
    next.customBackground = sanitizeHexColor(this.customBackground, next.customBackground);
    next.customTextColor = sanitizeHexColor(this.customTextColor, next.customTextColor);
    next.theme = 'custom';
    this.onChange(next);
  }

  private cycleFont(): void {
    const next = this.cloneSettings();
    const index = FONT_FAMILIES.indexOf(fontFamilyLabel(next.fontFamily));
    next.fontFamily = FONT_FAMILIES[(index + 1) % FONT_FAMILIES.length];
    this.onChange(next);
  }

  private cycleAlign(): void {
    const next = this.cloneSettings();
    if (next.textAlign === 'left') {
      next.textAlign = 'center';
    } else if (next.textAlign === 'center') {
      next.textAlign = 'right';
    } else {
      next.textAlign = 'left';
    }
    this.onChange(next);
  }

  private cycleAnimation(): void {
    const next = this.cloneSettings();
    if (next.pageAnimation === 'none') {
      next.pageAnimation = 'fade';
    } else if (next.pageAnimation === 'fade') {
      next.pageAnimation = 'slide';
    } else {
      next.pageAnimation = 'none';
    }
    this.onChange(next);
  }

  private cycleSwipeSensitivity(): void {
    const next = this.cloneSettings();
    if (next.swipePageSensitivity === 'high') {
      next.swipePageSensitivity = 'normal';
    } else if (next.swipePageSensitivity === 'normal') {
      next.swipePageSensitivity = 'low';
    } else {
      next.swipePageSensitivity = 'high';
    }
    this.onChange(next);
  }

  private cycleIdleTimeout(): void {
    const options: number[] = [0, 15, 30, 60, 120, 300, 600];
    const next = this.cloneSettings();
    let index = 0;
    for (let i = 0; i < options.length; i++) {
      if (options[i] === next.idleTimeoutSeconds) {
        index = i;
        break;
      }
    }
    next.idleTimeoutSeconds = options[(index + 1) % options.length];
    this.onChange(next);
  }

  private changeInlineImageMax(delta: number): void {
    const next = this.cloneSettings();
    const values: number[] = [0, 32, 48, 64, 96, 128, 192, 256];
    let index = 0;
    let best = 1000000;
    for (let i = 0; i < values.length; i++) {
      const distance = Math.abs(values[i] - next.inlineImageMaxPx);
      if (distance < best) {
        best = distance;
        index = i;
      }
    }
    next.inlineImageMaxPx = values[clamp(index + delta, 0, values.length - 1)];
    this.onChange(next);
  }

  private cycleBlankLineCleanupMode(): void {
    const next = this.cloneSettings();
    if (next.blankLineCleanupMode === 'keep') {
      next.blankLineCleanupMode = 'limit';
    } else if (next.blankLineCleanupMode === 'limit') {
      next.blankLineCleanupMode = 'all';
    } else {
      next.blankLineCleanupMode = 'keep';
    }
    this.onChange(next);
  }

  private changeBlankLineLimit(delta: number): void {
    const next = this.cloneSettings();
    next.blankLineMaxConsecutive = clamp(next.blankLineMaxConsecutive + delta, 0, 10);
    this.onChange(next);
  }

  private swipeSensitivityLabel(): string {
    if (this.settings.swipePageSensitivity === 'low') {
      return '低（需更长滑动）';
    }
    if (this.settings.swipePageSensitivity === 'high') {
      return '高（默认，短滑即翻页）';
    }
    return '标准';
  }

  private cleanupModeLabel(): string {
    if (this.settings.blankLineCleanupMode === 'all') {
      return '删除所有空行';
    }
    if (this.settings.blankLineCleanupMode === 'limit') {
      return `限制连续空行：最多 ${this.settings.blankLineMaxConsecutive} 行`;
    }
    return '保留原文空行';
  }

  private themeLabel(key: string): string {
    const index = THEME_KEYS.indexOf(key);
    return index >= 0 ? THEME_LABELS[index] : key;
  }

  @Builder
  private compactButton(label: string, action: () => void) {
    Button(label)
      .height(34)
      .fontSize(13)
      .fontColor('#6E4E4F')
      .backgroundColor('#F5E8E2')
      .margin({ right: 8, bottom: 8 })
      .onClick(() => action())
  }

  // These labels depend on @Prop settings. A label passed as a @Builder
  // parameter is frozen by ArkUI's partial update; compute it inside the
  // Button observer so its text changes together with the real settings.
  private cycleLabel(kind: number): string {
    if (kind === 0) {
      return `字体：${fontFamilyLabel(this.settings.fontFamily)}`;
    }
    return `对齐：${textAlignLabel(this.settings.textAlign)}`;
  }

  @Builder
  private cycleCompactButton(kind: number) {
    Button(this.cycleLabel(kind))
      .height(34)
      .fontSize(13)
      .fontColor('#6E4E4F')
      .backgroundColor('#F5E8E2')
      .margin({ right: 8, bottom: 8 })
      .onClick(() => {
        if (kind === 0) {
          this.cycleFont();
        } else {
          this.cycleAlign();
        }
      })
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
            Text('阅读设置')
              .fontSize(19)
              .fontWeight(FontWeight.Bold)
              .fontColor('#302722')
              .layoutWeight(1)
            Button('完成')
              .height(34)
              .fontSize(13)
              .backgroundColor('#A96068')
              .fontColor('#FFFFFF')
              .onClick(() => this.onClose())
          }
          .width('100%')
          .margin({ bottom: 8 })

          Scroll() {
            Column() {
              Text(`字号 ${this.settings.fontSize} · 行距 ${this.settings.lineHeight.toFixed(1)} · 页边距 ${this.settings.pageMargin}`)
                .fontSize(13)
                .fontColor('#75675F')
                .width('100%')
                .margin({ bottom: 8 })
              Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start, alignItems: ItemAlign.Center }) {
                this.compactButton('字号 －', () => this.changeFontSize(-1))
                this.compactButton('字号 ＋', () => this.changeFontSize(1))
                this.compactButton('行距 －', () => this.changeLineHeight(-0.1))
                this.compactButton('行距 ＋', () => this.changeLineHeight(0.1))
              }
              .width('100%')
              Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start, alignItems: ItemAlign.Center }) {
                this.compactButton('边距 －', () => this.changeMargin(-2))
                this.compactButton('边距 ＋', () => this.changeMargin(2))
                this.cycleCompactButton(0)
                this.cycleCompactButton(1)
              }
              .width('100%')

              Text('背景与主题')
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor('#302722')
                .width('100%')
                .margin({ top: 8, bottom: 8 })
              Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start, alignItems: ItemAlign.Center }) {
                ForEach(THEME_KEYS.slice(0, 3), (key: string) => {
                  Button(this.themeLabel(key))
                    .height(34)
                    .fontSize(12)
                    .fontColor(this.settings.theme === key ? '#FFFFFF' : '#6E4E4F')
                    .backgroundColor(this.settings.theme === key ? '#A96068' : '#F5E8E2')
                    .margin({ right: 8, bottom: 10 })
                    .onClick(() => this.setTheme(key))
                }, (key: string) => key)
              }
              .width('100%')
              Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.Start, alignItems: ItemAlign.Center }) {
                ForEach(THEME_KEYS.slice(3), (key: string) => {
                  Button(this.themeLabel(key))
                    .height(34)
                    .fontSize(12)
                    .fontColor(this.settings.theme === key ? '#FFFFFF' : '#6E4E4F')
                    .backgroundColor(this.settings.theme === key ? '#A96068' : '#F5E8E2')
                    .margin({ right: 8, bottom: 10 })
                    .onClick(() => this.setTheme(key))
                }, (key: string) => key)
                Button('自定义颜色')
                  .height(34)
                  .fontSize(12)
                  .fontColor('#6E4E4F')
                  .backgroundColor('#F5E8E2')
                  .margin({ right: 8, bottom: 10 })
                  .onClick(() => {
                    this.showCustom = !this.showCustom;
                  })
              }
              .width('100%')

              if (this.showCustom) {
                Column() {
                  Text(`当前使用：背景 ${this.settings.customBackground}，文字 ${this.settings.customTextColor}`)
                    .fontSize(11)
                    .fontColor('#85766D')
                    .width('100%')
                    .margin({ bottom: 6 })
                  Row({ space: 8 }) {
                    TextInput({ text: this.customBackground, placeholder: '#F5EFE7' })
                      .height(36)
                      .fontSize(12)
                      .layoutWeight(1)
                      .onChange((value: string) => {
                        this.customBackground = value;
                      })
                    TextInput({ text: this.customTextColor, placeholder: '#302722' })
                      .height(36)
                      .fontSize(12)
                      .layoutWeight(1)
                      .onChange((value: string) => {
                        this.customTextColor = value;
                      })
                  }
                  .width('100%')
                  Button('应用自定义颜色')
                    .height(34)
                    .fontSize(12)
                    .backgroundColor('#A96068')
                    .fontColor('#FFFFFF')
                    .margin({ top: 6 })
                    .onClick(() => this.applyCustomColors())
                }
                .width('100%')
                .padding(10)
                .backgroundColor('#FBF3EE')
                .borderRadius(10)
                .margin({ top: 6 })
              }

              Text('版式')
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor('#302722')
                .width('100%')
                .margin({ top: 12, bottom: 4 })
              Row() {
                Text('首行缩进')
                  .fontSize(14)
                  .fontColor('#3A302B')
                  .layoutWeight(1)
                Toggle({ type: ToggleType.Switch, isOn: this.settings.firstLineIndent })
                  .onChange((isOn: boolean) => {
                    const next = this.cloneSettings();
                    next.firstLineIndent = isOn;
                    this.onChange(next);
                  })
              }
              .width('100%')
              .height(44)
              Row() {
                Text('双栏（宽屏/横屏时生效）')
                  .fontSize(14)
                  .fontColor('#3A302B')
                  .layoutWeight(1)
                Toggle({ type: ToggleType.Switch, isOn: this.settings.twoColumn })
                  .onChange((isOn: boolean) => {
                    const next = this.cloneSettings();
                    next.twoColumn = isOn;
                    this.onChange(next);
                  })
              }
              .width('100%')
              .height(44)
              Row() {
                Text(`翻页动画：${pageAnimationLabel(this.settings.pageAnimation)}`)
                  .fontSize(14)
                  .fontColor('#3A302B')
                  .layoutWeight(1)
                Button('切换')
                  .height(32)
                  .fontSize(12)
                  .backgroundColor('#F5E8E2')
                  .fontColor('#6E4E4F')
                  .onClick(() => this.cycleAnimation())
              }
              .width('100%')
              .height(44)
              Text(`当前主题：${this.themeLabel(this.settings.theme)} · 夜间/护眼也可在阅读器顶部快捷切换`)
                .fontSize(11)
                .fontColor('#95857C')
                .width('100%')
                .margin({ top: 4, bottom: 12 })

              Text('翻页与阅读计时')
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor('#302722')
                .width('100%')
                .margin({ top: 10, bottom: 4 })
              Row() {
                Text('左右滑动翻页')
                  .fontSize(14)
                  .fontColor('#3A302B')
                  .layoutWeight(1)
                Toggle({ type: ToggleType.Switch, isOn: this.settings.swipePageEnabled })
                  .onChange((isOn: boolean) => {
                    const next = this.cloneSettings();
                    next.swipePageEnabled = isOn;
                    this.onChange(next);
                  })
              }
              .width('100%')
              .height(44)
              Row() {
                Text(`滑动灵敏度：${this.swipeSensitivityLabel()}`)
                  .fontSize(14)
                  .fontColor('#3A302B')
                  .layoutWeight(1)
                Button('切换')
                  .height(32)
                  .fontSize(12)
                  .backgroundColor('#F5E8E2')
                  .fontColor('#6E4E4F')
                  .onClick(() => this.cycleSwipeSensitivity())
              }
              .width('100%')
              .height(44)
              Row() {
                Text(this.settings.idleTimeoutSeconds <= 0 ? '空闲判定：关闭' :
                  `空闲判定：${this.settings.idleTimeoutSeconds} 秒无操作`)
                  .fontSize(14)
                  .fontColor('#3A302B')
                  .layoutWeight(1)
                Button('切换')
                  .height(32)
                  .fontSize(12)
                  .backgroundColor('#F5E8E2')
                  .fontColor('#6E4E4F')
                  .onClick(() => this.cycleIdleTimeout())
              }
              .width('100%')
              .height(44)
              Text('只有应用在前台、阅读页可见且未超过空闲阈值时才计入阅读时间；滑动或触摸正文会重新开始计时。')
                .fontSize(11)
                .fontColor('#95857C')
                .width('100%')
                .margin({ bottom: 8 })

              Text('图片显示')
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor('#302722')
                .width('100%')
                .margin({ top: 8, bottom: 4 })
              Row() {
                Text(this.settings.inlineImageMaxPx <= 0 ? '小图内联：关闭' :
                  `小图内联阈值：≤ ${this.settings.inlineImageMaxPx}px`)
                  .fontSize(14)
                  .fontColor('#3A302B')
                  .layoutWeight(1)
                Button('－')
                  .height(32)
                  .fontSize(12)
                  .backgroundColor('#F5E8E2')
                  .fontColor('#6E4E4F')
                  .margin({ right: 6 })
                  .onClick(() => this.changeInlineImageMax(-1))
                Button('＋')
                  .height(32)
                  .fontSize(12)
                  .backgroundColor('#F5E8E2')
                  .fontColor('#6E4E4F')
                  .onClick(() => this.changeInlineImageMax(1))
              }
              .width('100%')
              .height(44)
              Row() {
                Text('尝试去除图片纯色/透明边框')
                  .fontSize(14)
                  .fontColor('#3A302B')
                  .layoutWeight(1)
                Toggle({ type: ToggleType.Switch, isOn: this.settings.trimImageBorders })
                  .onChange((isOn: boolean) => {
                    const next = this.cloneSettings();
                    next.trimImageBorders = isOn;
                    this.onChange(next);
                  })
              }
              .width('100%')
              .height(44)
              Text('大图保持等比例缩小以适应阅读宽度和高度；无法读取尺寸的图片会安全回退到默认显示尺寸。')
                .fontSize(11)
                .fontColor('#95857C')
                .width('100%')
                .margin({ bottom: 8 })

              Text('空行清理')
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor('#302722')
                .width('100%')
                .margin({ top: 8, bottom: 4 })
              Row() {
                Text(this.cleanupModeLabel())
                  .fontSize(14)
                  .fontColor('#3A302B')
                  .layoutWeight(1)
                Button('切换')
                  .height(32)
                  .fontSize(12)
                  .backgroundColor('#F5E8E2')
                  .fontColor('#6E4E4F')
                  .onClick(() => this.cycleBlankLineCleanupMode())
              }
              .width('100%')
              .height(44)
              if (this.settings.blankLineCleanupMode === 'limit') {
                Row() {
                  Text(`每处最多保留 ${this.settings.blankLineMaxConsecutive} 行空行`)
                    .fontSize(14)
                    .fontColor('#3A302B')
                    .layoutWeight(1)
                  Button('－')
                    .height(32)
                    .fontSize(12)
                    .backgroundColor('#F5E8E2')
                    .fontColor('#6E4E4F')
                    .margin({ right: 6 })
                    .onClick(() => this.changeBlankLineLimit(-1))
                  Button('＋')
                    .height(32)
                    .fontSize(12)
                    .backgroundColor('#F5E8E2')
                    .fontColor('#6E4E4F')
                    .onClick(() => this.changeBlankLineLimit(1))
                }
                .width('100%')
                .height(44)
              }
              Text('空行清理只作用于阅读/转换的派生文本，不修改原书文件；预览确认后再应用。')
                .fontSize(11)
                .fontColor('#95857C')
                .width('100%')
                .margin({ bottom: 8 })
            }
            .width('100%')
          }
          .layoutWeight(1)
          .scrollBar(BarState.Auto)
        }
        .width('100%')
        .height('84%')
        .padding({ left: 18, right: 18, top: 18, bottom: 20 })
        .backgroundColor('#FFFBF7')
        .borderRadius({ topLeft: 22, topRight: 22 })
      }
      .width('100%')
      .height('100%')
    }
  }
}
