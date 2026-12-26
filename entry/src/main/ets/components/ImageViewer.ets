import { clamp } from '../common/Util';
import { uriForPath } from '../services/FileService';

@Component
export struct ImageViewer {
  @Prop visible: boolean = false;
  @Prop imagePath: string = '';
  @Prop fileName: string = '';
  onClose: () => void = () => {
  };
  @State zoomScale: number = 1;
  @State dragOffsetX: number = 0;
  @State dragOffsetY: number = 0;
  @State private dragStartX: number = 0;
  @State private dragStartY: number = 0;

  private zoomBy(delta: number): void {
    this.zoomScale = clamp(this.zoomScale + delta, 0.5, 4);
  }

  private resetView(): void {
    this.zoomScale = 1;
    this.dragOffsetX = 0;
    this.dragOffsetY = 0;
  }

  build() {
    if (this.visible) {
      Stack({ alignContent: Alignment.Center }) {
        Image(uriForPath(this.imagePath))
          .width('100%')
          .height('100%')
          .objectFit(ImageFit.Contain)
          .scale({ x: this.zoomScale, y: this.zoomScale })
          .translate({ x: this.dragOffsetX, y: this.dragOffsetY })
          .gesture(
            PanGesture()
              .onActionStart(() => {
                this.dragStartX = this.dragOffsetX;
                this.dragStartY = this.dragOffsetY;
              })
              .onActionUpdate((event: GestureEvent) => {
                this.dragOffsetX = clamp(this.dragStartX + event.offsetX, -600, 600);
                this.dragOffsetY = clamp(this.dragStartY + event.offsetY, -900, 900);
              })
          )
        Column() {
          Row() {
            Text(this.fileName.length > 0 ? this.fileName : '查看大图')
              .fontSize(14)
              .fontColor('#FFFFFF')
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .layoutWeight(1)
            Button('关闭')
              .height(36)
              .backgroundColor('#66FFFFFF')
              .fontColor('#FFFFFF')
              .onClick(() => this.onClose())
          }
          .width('100%')

          Blank()

          Row({ space: 12 }) {
            Button('－')
              .height(38)
              .backgroundColor('#66FFFFFF')
              .fontColor('#FFFFFF')
              .onClick(() => this.zoomBy(-0.25))
            Button('适应')
              .height(38)
              .backgroundColor('#66FFFFFF')
              .fontColor('#FFFFFF')
              .onClick(() => this.resetView())
            Button('＋')
              .height(38)
              .backgroundColor('#66FFFFFF')
              .fontColor('#FFFFFF')
              .onClick(() => this.zoomBy(0.25))
            Text(`${Math.round(this.zoomScale * 100)}%`)
              .fontSize(12)
              .fontColor('#FFFFFF')
          }
          .width('100%')
          .justifyContent(FlexAlign.Center)
        }
        .width('100%')
        .height('100%')
        .padding(14)
        .hitTestBehavior(HitTestMode.Transparent)
      }
      .width('100%')
      .height('100%')
      .backgroundColor('#000000')
    }
  }
}
