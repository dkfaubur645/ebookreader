import { Annotation, AnnotationKind } from '../model/Models';
import { formatDateTime, snippet } from '../common/Util';
import {
  ANNOTATION_COLOR_OPTIONS,
  AnnotationColorOption,
  annotationBackground,
  annotationColor
} from '../common/AnnotationStyle';

function annotationKindLabel(kind: AnnotationKind): string {
  if (kind === AnnotationKind.UNDERLINE) {
    return '下划线';
  }
  if (kind === AnnotationKind.NOTE) {
    return '笔记';
  }
  return '高亮';
}

@Component
export struct AnnotationPanel {
  @Prop annotations: Annotation[] = [];
  onSelect: (annotation: Annotation) => void = () => {
  };
  onDelete: (annotationId: string) => void = () => {
  };
  onRecolor: (annotationId: string, color: string) => void = () => {
  };
  onExport: () => void = () => {
  };
  onImport: () => void = () => {
  };

  build() {
    Column() {
      Row({ space: 8 }) {
        Text('批注')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor('#302722')
          .layoutWeight(1)
        Button('导出 JSON')
          .height(30)
          .fontSize(11)
          .backgroundColor('#F1E4DE')
          .fontColor('#7A5558')
          .onClick(() => this.onExport())
        Button('导入 JSON')
          .height(30)
          .fontSize(11)
          .backgroundColor('#F1E4DE')
          .fontColor('#7A5558')
          .onClick(() => this.onImport())
      }
      .width('100%')
      .margin({ bottom: 8 })

      if (this.annotations.length === 0) {
        Text('还没有批注。长按正文段落或选中文字后，可添加高亮、下划线和笔记。')
          .fontSize(14)
          .fontColor('#8A7B72')
          .lineHeight(22)
          .margin({ top: 24 })
      } else {
        List({ space: 10 }) {
          ForEach(this.annotations, (annotation: Annotation) => {
            ListItem() {
              Column() {
                Row() {
                  Row()
                    .width(13)
                    .height(13)
                    .borderRadius(7)
                    .backgroundColor(annotationColor(annotation))
                    .margin({ right: 6 })
                  Text(`${annotationKindLabel(annotation.kind)} · 第 ${annotation.chapterIndex + 1} 章`)
                    .fontSize(12)
                    .fontColor('#8A5C65')
                    .layoutWeight(1)
                  Text(formatDateTime(annotation.createdAt))
                    .fontSize(11)
                    .fontColor('#9A8C84')
                }
                .width('100%')
                Text(snippet(annotation.selectedText, 110))
                  .fontSize(13)
                  .fontColor('#3A302B')
                  .lineHeight(20)
                  .margin({ top: 8 })
                  .width('100%')
                  .padding({ left: 6, right: 6, top: 4, bottom: 4 })
                  .borderRadius(6)
                  .backgroundColor(annotationBackground(annotationColor(annotation)))
                if (annotation.note.length > 0) {
                  Text(`笔记：${snippet(annotation.note, 130)}`)
                    .fontSize(12)
                    .fontColor('#75675F')
                    .lineHeight(19)
                    .margin({ top: 5 })
                    .width('100%')
                }
                Row() {
                  Text('颜色')
                    .fontSize(11)
                    .fontColor('#8A7B72')
                    .margin({ right: 7 })
                  ForEach(ANNOTATION_COLOR_OPTIONS, (option: AnnotationColorOption) => {
                    Row()
                      .width(24)
                      .height(24)
                      .borderRadius(12)
                      .backgroundColor(option.hex)
                      .border({
                        width: annotationColor(annotation).toUpperCase() === option.hex ? 3 : 0,
                        color: '#3A2B27'
                      })
                      .margin({ right: 7 })
                      .onClick(() => this.onRecolor(annotation.id, option.hex))
                  }, (option: AnnotationColorOption) => option.hex)
                }
                .width('100%')
                .margin({ top: 7 })
                Row({ space: 10 }) {
                  Button('跳转')
                    .height(30)
                    .fontSize(11)
                    .backgroundColor('#A96068')
                    .fontColor('#FFFFFF')
                    .onClick(() => this.onSelect(annotation))
                  Button('删除')
                    .height(30)
                    .fontSize(11)
                    .backgroundColor('#F4E8E3')
                    .fontColor('#7C585B')
                    .onClick(() => this.onDelete(annotation.id))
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
          }, (annotation: Annotation) => `${annotation.id}_${annotation.color !== undefined ? annotation.color : ''}`)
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
