import { AbilityConstant, UIAbility, Want } from '@kit.AbilityKit';
import { BusinessError } from '@kit.BasicServicesKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { AppService } from '../services/AppService';

const LOG_DOMAIN: number = 0x0000;
const LOG_TAG: string = 'MyaneReader';

export default class EntryAbility extends UIAbility {
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    hilog.info(LOG_DOMAIN, LOG_TAG, 'EntryAbility onCreate');
  }

  onForeground(): void {
    AppService.get().setAppForeground(true);
  }

  onBackground(): void {
    AppService.get().setAppForeground(false);
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    AppService.get().init(this.context).then(() => {
      windowStage.loadContent('pages/Index', (err: BusinessError) => {
        if (err.code) {
          hilog.error(LOG_DOMAIN, LOG_TAG, 'Failed to load Index: %{public}s', JSON.stringify(err));
          return;
        }
        hilog.info(LOG_DOMAIN, LOG_TAG, 'Index loaded');
      });
    }).catch((error: Error) => {
      hilog.error(LOG_DOMAIN, LOG_TAG, 'AppService init failed: %{public}s', error.message);
      AppService.get().init(this.context).then(() => {
        windowStage.loadContent('pages/Index');
      }).catch(() => {
        windowStage.loadContent('pages/Index');
      });
    });
  }
}
