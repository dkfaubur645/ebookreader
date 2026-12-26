import { AppService } from '../services/AppService';
import {
  BgmImportResult,
  BgmListener,
  BgmService,
  BgmStatus
} from '../services/BgmService';
import { BgmTrack } from '../model/Models';
import { describeError } from '../common/Errors';

@Component
export struct BgmPanel {
  @Prop visible: boolean = false;
  onClose: () => void = () => {
  };
  @State tracks: BgmTrack[] = [];
  @State status: BgmStatus = BgmService.get().getStatus();
  @State message: string = '';
  @State importing: boolean = false;
  @State busy: boolean = false;
  private listener: BgmListener | undefined = undefined;

  aboutToAppear(): void {
    this.listener = (): void => {
      this.refresh();
    };
    BgmService.get().addListener(this.listener);
    this.refresh();
  }

  aboutToDisappear(): void {
    if (this.listener !== undefined) {
      BgmService.get().removeListener(this.listener);
      this.listener = undefined;
    }
  }

  private refresh(): void {
    this.tracks = BgmService.get().getTracks();
    this.status = BgmService.get().getStatus();
  }

  private errorMessage(error: Object): string {
    return describeError(error);
  }

  private async importMore(): Promise<void> {
    if (this.importing) {
      return;
    }
    this.importing = true;
    this.message = '';
    try {
      const result: BgmImportResult = await BgmService.get().importTracks();
      if (!result.cancelled) {
        this.message = `已导入 ${result.added.length} 首` +
          (result.failures.length > 0 ? `，跳过 ${result.failures.length} 个文件` : '');
      }
      this.refresh();
    } catch (error) {
      this.message = `导入音频失败：${this.errorMessage(error as Object)}`;
    } finally {
      this.importing = false;
    }
  }

  private playOrPause(track: BgmTrack): void {
    if (this.status.trackId === track.id && this.status.playing) {
      BgmService.get().pause().then(() => this.refresh())
        .catch((error: Object) => {
          this.message = this.errorMessage(error);
        });
      return;
    }
    this.message = '';
    BgmService.get().playTrack(track.id).then(() => this.refresh())
      .catch((error: Object) => {
        this.message = this.errorMessage(error);
      });
  }

  private simpleAction(action: () => Promise<void>): void {
    action().then(() => this.refresh())
      .catch((error: Object) => {
        this.message = this.errorMessage(error);
      });
  }

  private confirmDelete(track: BgmTrack): void {
    AlertDialog.show({
      title: '删除背景音乐',
      message: `将从曲库和本地沙箱中删除《${track.title}》。`,
      primaryButton: {
        value: '取消',
        action: () => {
        }
      },
      secondaryButton: {
        value: '删除',
        fontColor: '#A96068',
        action: () => {
          BgmService.get().deleteTrack(track.id).then(() => this.refresh())
            .catch((error: Object) => {
              this.message = this.errorMessage(error);
            });
        }
      }
    });
  }

  private cycleRepeatMode(): void {
    const current = this.status.repeatMode;
    BgmService.get().setRepeatMode(current === 'list' ? 'single' :
      (current === 'single' ? 'sequence' : 'list'));
    this.refresh();
  }

  private repeatLabel(): string {
    if (this.status.repeatMode === 'single') {
      return '单曲循环';
    }
    if (this.status.repeatMode === 'sequence') {
      return '顺序播放';
    }
    return '列表循环';
  }

  private changeVolume(delta: number): void {
    BgmService.get().setVolume(this.status.volume + delta);
    this.refresh();
  }

  private pauseInBackgroundOn(): boolean {
    const bgm = AppService.get().getSettings().bgm;
    return bgm !== undefined ? bgm.pauseInBackground : true;
  }

  private formatTime(ms: number): string {
    const seconds = Math.max(0, Math.floor(ms / 1000));
    const minutes = Math.floor(seconds / 60);
    const rest = seconds % 60;
    return `${minutes}:${rest < 10 ? '0' : ''}${rest}`;
  }

  @Builder
  private transportButton(label: string, action: () => void) {
    Button(label)
      .height(36)
      .fontSize(12)
      .backgroundColor('#F1E4DE')
      .fontColor('#6E4E4F')
      .margin({ left: 4, right: 4 })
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
            Text('阅读背景音乐')
              .fontSize(18)
              .fontWeight(FontWeight.Bold)
              .fontColor('#302722')
              .layoutWeight(1)
            Button('完成')
              .height(32)
              .fontSize(12)
              .backgroundColor('#A96068')
              .fontColor('#FFFFFF')
              .onClick(() => this.onClose())
          }
          .width('100%')
          .margin({ bottom: 4 })
          Text('本地音频复制进应用沙箱，离线播放。离开阅读器或进入后台默认暂停，不申请后台音频权限。')
            .fontSize(11)
            .fontColor('#95857C')
            .width('100%')
            .margin({ bottom: 8 })
          if (this.status.trackId.length > 0) {
            Text(`当前：${this.status.title.length > 0 ? this.status.title : '未知曲目'} · ${this.formatTime(this.status.positionMs)} / ${this.formatTime(this.status.durationMs)}`)
              .fontSize(12)
              .fontColor('#8A5260')
              .width('100%')
              .maxLines(1)
              .textOverflow({ overflow: TextOverflow.Ellipsis })
              .margin({ bottom: 6 })
          }
          Row() {
            Button(this.status.playing ? '暂停' : '播放')
              .height(36)
              .fontSize(12)
              .backgroundColor('#A96068')
              .fontColor('#FFFFFF')
              .margin({ right: 6 })
              .onClick(() => {
                BgmService.get().togglePlay().then(() => this.refresh())
                  .catch((error: Object) => {
                    this.message = this.errorMessage(error);
                  });
              })
            this.transportButton('上一首', () => this.simpleAction(() => BgmService.get().previous()))
            this.transportButton('下一首', () => this.simpleAction(() => BgmService.get().next()))
            this.transportButton(this.repeatLabel(), () => this.cycleRepeatMode())
          }
          .width('100%')
          .margin({ bottom: 4 })
          Row() {
            this.transportButton('音量－', () => this.changeVolume(-0.1))
            this.transportButton('音量＋', () => this.changeVolume(0.1))
            Toggle({ type: ToggleType.Switch, isOn: this.status.fade })
              .onChange((isOn: boolean) => {
                BgmService.get().setFade(isOn);
                this.refresh();
              })
            Text('淡入淡出')
              .fontSize(12)
              .fontColor('#6E4E4F')
              .margin({ right: 8 })
            Toggle({ type: ToggleType.Switch, isOn: this.pauseInBackgroundOn() })
              .onChange((isOn: boolean) => {
                BgmService.get().setPauseInBackground(isOn);
                this.refresh();
              })
            Text('后台暂停')
              .fontSize(12)
              .fontColor('#6E4E4F')
          }
          .width('100%')
          .margin({ bottom: 6 })
          if (this.status.message.length > 0) {
            Text(this.status.message)
              .fontSize(12)
              .fontColor('#A44750')
              .width('100%')
              .margin({ bottom: 4 })
          }
          if (this.message.length > 0) {
            Text(this.message)
              .fontSize(12)
              .fontColor('#A44750')
              .width('100%')
              .margin({ bottom: 4 })
          }
          if (this.tracks.length === 0) {
            Text('还没有背景音乐。导入本地 MP3、M4A、AAC、WAV、OGG 或 FLAC 文件开始使用。')
              .fontSize(13)
              .fontColor('#75675F')
              .lineHeight(21)
              .width('100%')
              .margin({ top: 20, bottom: 16 })
          } else {
            List({ space: 6 }) {
              ForEach(this.tracks, (track: BgmTrack) => {
                ListItem() {
                  Row() {
                    Column() {
                      Text(track.title)
                        .fontSize(14)
                        .fontColor(this.status.trackId === track.id ? '#8A5260' : '#3A302B')
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                        .width('100%')
                      Text(track.fileName)
                        .fontSize(10)
                        .fontColor('#95857C')
                        .maxLines(1)
                        .textOverflow({ overflow: TextOverflow.Ellipsis })
                        .width('100%')
                    }
                    .alignItems(HorizontalAlign.Start)
                    .layoutWeight(1)
                    Button(this.status.trackId === track.id && this.status.playing ? '暂停' : '播放')
                      .height(30)
                      .fontSize(11)
                      .backgroundColor('#F1E4DE')
                      .fontColor('#6E4E4F')
                      .onClick(() => this.playOrPause(track))
                    Button('删除')
                      .height(30)
                      .fontSize(11)
                      .backgroundColor('#F7E1DD')
                      .fontColor('#A44750')
                      .margin({ left: 4 })
                      .onClick(() => this.confirmDelete(track))
                  }
                  .width('100%')
                  .padding(8)
                  .backgroundColor('#FFF8F3')
                  .borderRadius(10)
                }
              }, (track: BgmTrack) => track.id)
            }
            .layoutWeight(1)
            .width('100%')
            .scrollBar(BarState.Auto)
          }
          Button(this.importing ? '正在导入…' : '导入本地音频')
            .height(36)
            .fontSize(12)
            .backgroundColor('#F5E8E2')
            .fontColor('#6E4E4F')
            .enabled(!this.importing)
            .margin({ top: 8 })
            .onClick(() => {
              this.importMore();
            })
        }
        .width('100%')
        .height('76%')
        .padding({ left: 16, right: 16, top: 16, bottom: 18 })
        .backgroundColor('#FFFBF7')
        .borderRadius({ topLeft: 22, topRight: 22 })
      }
      .width('100%')
      .height('100%')
    }
  }
}
