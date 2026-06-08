import { AbilityConstant, ConfigurationConstant, UIAbility, Want } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { window } from '@kit.ArkUI';
import { DetectionRecordStorage } from '../util/DetectionRecordStorage';
import { BusinessError } from '@kit.BasicServicesKit';
import { warmUpAllRuntimeModels } from '../util/ModelRuntimeCache';
import { QualityDataHub } from '../util/QualityDataHub';
const DOMAIN = 0x0000;
const TAG = 'EntryAbility';

export default class EntryAbility extends UIAbility {
  private hasStartedModelWarmup: boolean = false;
  onCreate(want: Want, launchParam: AbilityConstant.LaunchParam): void {
    try {
      this.context.getApplicationContext().setColorMode(ConfigurationConstant.ColorMode.COLOR_MODE_NOT_SET);
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'Failed to set colorMode. Cause: %{public}s', JSON.stringify(err));
    }

    try {
      const storage = DetectionRecordStorage.getInstance();
      storage.setContext(this.context);
      hilog.info(DOMAIN, TAG, 'DetectionRecordStorage context set successfully');
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'Failed to set DetectionRecordStorage context. Cause: %{public}s', JSON.stringify(err));
    }

    try {
      const qualityHub = QualityDataHub.getInstance();
      qualityHub.setContext(this.context);
      hilog.info(DOMAIN, TAG, 'QualityDataHub context set successfully');
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'Failed to set QualityDataHub context. Cause: %{public}s', JSON.stringify(err));
    }

    try {
      // 给后续模型导入 / 调试用，方便页面层或工具类读取
      AppStorage.setOrCreate('appFilesDir', this.context.filesDir);
      AppStorage.setOrCreate('appCacheDir', this.context.cacheDir);
      hilog.info(
        DOMAIN,
        TAG,
        'App dirs ready. filesDir=%{public}s, cacheDir=%{public}s',
        this.context.filesDir,
        this.context.cacheDir
      );
    } catch (err) {
      hilog.error(DOMAIN, TAG, 'Failed to cache app dirs. Cause: %{public}s', JSON.stringify(err));
    }
    AppStorage.setOrCreate('runtimeModelsWarmupStarted', false);
    AppStorage.setOrCreate('runtimeModelsWarmupReady', false);
    AppStorage.setOrCreate('runtimeModelsWarmupFailed', false);
    AppStorage.setOrCreate('qualityDataRefresh', 0);
    AppStorage.setOrCreate('detectionRecordsRefresh', 0);
    AppStorage.setOrCreate('mainTabIndex', 0);
    hilog.info(DOMAIN, TAG, '%{public}s', 'Ability onCreate');
  }

  onDestroy(): void {
    hilog.info(DOMAIN, TAG, '%{public}s', 'Ability onDestroy');
  }

  onWindowStageCreate(windowStage: window.WindowStage): void {
    // Main window is created, set main page for this ability
    hilog.info(DOMAIN, TAG, '%{public}s', 'Ability onWindowStageCreate');

    windowStage.loadContent('pages/Index', (err) => {
      if (err.code) {
        hilog.error(DOMAIN, TAG, 'Failed to load the content. Cause: %{public}s', JSON.stringify(err));
        return;
      }
      hilog.info(DOMAIN, TAG, 'Succeeded in loading the content.');

      // ====================== 隐藏状态栏核心代码 ======================
      try {
        // 获取窗口
        const mainWindow = windowStage.getMainWindowSync();

        // 存入全局缓存，方便页面随时调用
        AppStorage.setOrCreate('mainWindow', mainWindow);

        // 开启全屏布局（内容延伸到状态栏区域）
        mainWindow.setWindowLayoutFullScreen(true)
          .then(() => {
            // 隐藏状态栏（只保留底部导航）
            // [] = 完全全屏（状态栏+导航都隐藏）
            // ['navigation'] = 只隐藏顶部状态栏
            // return mainWindow.setWindowSystemBarEnable(['navigation']);
            return mainWindow.setWindowSystemBarEnable([]);
          })
          // 2. 核心：设置屏幕常亮（不自动息屏）
          .then(() => {
            return mainWindow.setWindowKeepScreenOn(true);
          })
          .catch((error: BusinessError) => {
            hilog.error(DOMAIN, 'window', 'Set window flags failed: %{public}s', error.message);
          });
      } catch (exception) {
        hilog.error(DOMAIN, 'window', 'Get main window failed: %{public}s', JSON.stringify(exception));
      }

      this.startModelWarmupOnce();
    });
  }

  private startModelWarmupOnce(): void {
    if (this.hasStartedModelWarmup) {
      return;
    }
    this.hasStartedModelWarmup = true;
    AppStorage.setOrCreate('runtimeModelsWarmupStarted', true);
    AppStorage.setOrCreate('runtimeModelsWarmupReady', false);
    AppStorage.setOrCreate('runtimeModelsWarmupFailed', false);

    setTimeout(async () => {
      try {
        hilog.info(DOMAIN, 'ModelWarmup', '%{public}s', 'Start warming up all runtime models');
        await warmUpAllRuntimeModels(this.context);
        AppStorage.setOrCreate('runtimeModelsWarmupReady', true);
        AppStorage.setOrCreate('runtimeModelsWarmupFailed', false);
        hilog.info(DOMAIN, 'ModelWarmup', '%{public}s', 'All runtime models warmed up successfully');
      } catch (error) {
        AppStorage.setOrCreate('runtimeModelsWarmupReady', false);
        AppStorage.setOrCreate('runtimeModelsWarmupFailed', true);
        hilog.error(DOMAIN, 'ModelWarmup', 'Warm up runtime models failed: %{public}s', JSON.stringify(error));
      }
    }, 300);
  }

  onWindowStageDestroy(): void {
    // Main window is destroyed, release UI related resources
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onWindowStageDestroy');
  }

  onForeground(): void {
    // Ability has brought to foreground
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onForeground');
  }

  onBackground(): void {
    // Ability has back to background
    hilog.info(DOMAIN, 'testTag', '%{public}s', 'Ability onBackground');
  }
}
