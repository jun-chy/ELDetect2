import { common } from '@kit.AbilityKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { importOneModelToSandbox } from '../util/ModelImportUtils';
import { warmUpAllRuntimeModels } from '../util/ModelRuntimeCache';
import {
  DetectionModelId,
  YOLOV8N_CONFIG,
  YOLOV8N_FP16_CONFIG,
  YOLOV8N_INT8_CONFIG,
  getYolo26ModelConfig
} from '../util/DetectionTypes';

const DOMAIN: number = 0xFF00;
const TAG: string = 'ModelManagement';

const YOLO26_NC1_NAME: string = getYolo26ModelConfig(DetectionModelId.YOLO26NC1).modelFileName;
const YOLO26_NC1_FP16_NAME: string = getYolo26ModelConfig(DetectionModelId.YOLO26NC1_FP16).modelFileName;
const YOLO26_NC1_INT8_NAME: string = getYolo26ModelConfig(DetectionModelId.YOLO26NC1_INT8).modelFileName;

const YOLO26_NC1C2_NAME: string = getYolo26ModelConfig(DetectionModelId.YOLO26NC1C2).modelFileName;
const YOLO26_NC1C2_FP16_NAME: string = getYolo26ModelConfig(DetectionModelId.YOLO26NC1C2_FP16).modelFileName;
const YOLO26_NC1C2_INT8_NAME: string = getYolo26ModelConfig(DetectionModelId.YOLO26NC1C2_INT8).modelFileName;

const YOLO26_SC1C2C3_NAME: string = getYolo26ModelConfig(DetectionModelId.YOLO26SC1C2C3).modelFileName;
const YOLO26_SC1C2C3_FP16_NAME: string = getYolo26ModelConfig(DetectionModelId.YOLO26SC1C2C3_FP16).modelFileName;
const YOLO26_SC1C2C3_INT8_NAME: string = getYolo26ModelConfig(DetectionModelId.YOLO26SC1C2C3_INT8).modelFileName;

@Component
export struct ModelManagement {
  @State modelImportStatus: string = '请先把模型放到系统 Documents 文件夹中，再点击下方按钮导入到应用沙箱';
  @State isModelBusy: boolean = false;

  getHostAbilityContext(): common.UIAbilityContext | null {
    const hostContext = this.getUIContext().getHostContext();
    if (!hostContext) {
      return null;
    }
    return hostContext as common.UIAbilityContext;
  }

  async importModel(modelName: string): Promise<void> {
    if (this.isModelBusy) {
      return;
    }

    const context: common.UIAbilityContext | null = this.getHostAbilityContext();
    if (context === null) {
      this.modelImportStatus = '获取 UIAbilityContext 失败，无法导入模型';
      hilog.error(DOMAIN, TAG, 'host context is null');
      return;
    }

    this.isModelBusy = true;
    this.modelImportStatus = '正在导入模型：' + modelName;

    try {
      const savedPath: string | null = await importOneModelToSandbox(context, modelName);
      if (savedPath !== null) {
        this.modelImportStatus = '导入成功：' + modelName + '\n保存位置：' + savedPath;
        hilog.info(DOMAIN, TAG, 'model import success: %{public}s', savedPath);
      } else {
        this.modelImportStatus = '已取消导入：' + modelName;
        hilog.info(DOMAIN, TAG, 'user canceled import: %{public}s', modelName);
      }
    } catch (error) {
      const errText: string = JSON.stringify(error);
      this.modelImportStatus = '导入失败：' + modelName + '\n错误：' + errText;
      hilog.error(DOMAIN, TAG, 'import model failed: %{public}s', errText);
    } finally {
      this.isModelBusy = false;
    }
  }

  async warmUpModelsAgain(): Promise<void> {
    if (this.isModelBusy) {
      return;
    }

    const context: common.UIAbilityContext | null = this.getHostAbilityContext();
    if (context === null) {
      this.modelImportStatus = '获取 UIAbilityContext 失败，无法重新预热';
      hilog.error(DOMAIN, TAG, 'host context is null');
      return;
    }

    this.isModelBusy = true;
    this.modelImportStatus = '正在重新预热全部运行时模型...';

    try {
      await warmUpAllRuntimeModels(context);
      this.modelImportStatus = '全部运行时模型预热成功';
      hilog.info(DOMAIN, TAG, 'warm up all runtime models success');
    } catch (error) {
      const errText: string = JSON.stringify(error);
      this.modelImportStatus = '重新预热失败：' + errText;
      hilog.error(DOMAIN, TAG, 'warm up all runtime models failed: %{public}s', errText);
    } finally {
      this.isModelBusy = false;
    }
  }

  @Builder
  private pageTitle() {
    Row() {
      Column({ space: 6 }) {
        Text('模型管理')
          .fontSize('28vp')
          .fontWeight(FontWeight.Bold)
          .fontColor('#0F172A');

        Text('导入模型、管理沙箱文件，并重新预热运行时模型')
          .fontSize('13vp')
          .fontColor('#64748B');
      }
      .alignItems(HorizontalAlign.Start)

      Blank()

      Button(this.isModelBusy ? '处理中...' : '重新预热全部模型')
        .height('42vp')
        .fontSize('13vp')
        .enabled(!this.isModelBusy)
        .backgroundColor(this.isModelBusy ? '#94A3B8' : '#2563EB')
        .fontColor(Color.White)
        .borderRadius(12)
        .padding({ left: 18, right: 18 })
        .onClick(async () => {
          await this.warmUpModelsAgain();
        });
    }
    .width('100%')
    .padding(18)
    .backgroundColor('#FFFFFF')
    .borderRadius(18);
  }

  @Builder
  private infoCard() {
    Column({ space: 10 }) {
      Text('使用说明')
        .fontSize('16vp')
        .fontWeight(FontWeight.Bold)
        .fontColor('#111827')
        .width('100%');

      Text('1. 先把 .ms 模型文件放到系统 Documents 文件夹')
        .fontSize('13vp')
        .fontColor('#475569')
        .width('100%');

      Text('2. 点击下方对应按钮，从 Documents 中选择模型文件')
        .fontSize('13vp')
        .fontColor('#475569')
        .width('100%');

      Text('3. 导入完成后，模型会复制到应用沙箱 filesDir 中')
        .fontSize('13vp')
        .fontColor('#475569')
        .width('100%');

      Text('4. 导入完成后，再点击“重新预热全部模型”')
        .fontSize('13vp')
        .fontColor('#475569')
        .width('100%');
    }
    .width('100%')
    .padding(16)
    .backgroundColor('#FFFFFF')
    .borderRadius(18);
  }

  @Builder
  private statusCard() {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        Text('当前状态')
          .fontSize('16vp')
          .fontWeight(FontWeight.Bold)
          .fontColor('#111827');

        Text(this.isModelBusy ? '忙碌中' : '空闲')
          .fontSize('12vp')
          .fontColor(this.isModelBusy ? '#B45309' : '#166534')
          .padding({ left: 10, right: 10, top: 4, bottom: 4 })
          .backgroundColor(this.isModelBusy ? '#FEF3C7' : '#DCFCE7')
          .borderRadius(12);
      }
      .width('100%')

      Text(this.modelImportStatus)
        .fontSize('13vp')
        .fontColor('#334155')
        .width('100%')
        .padding(14)
        .backgroundColor('#F8FAFC')
        .borderRadius(14);
    }
    .width('100%')
    .padding(16)
    .backgroundColor('#FFFFFF')
    .borderRadius(18);
  }

  @Builder
  private sectionTitle(title: string, subtitle: string) {
    Column({ space: 4 }) {
      Text(title)
        .fontSize('17vp')
        .fontWeight(FontWeight.Bold)
        .fontColor('#111827')
        .width('100%');

      Text(subtitle)
        .fontSize('12vp')
        .fontColor('#64748B')
        .width('100%');
    }
    .width('100%');
  }

  @Builder
  private modelButton(title: string, modelName: string) {
    Button(title)
      .height('42vp')
      .fontSize('13vp')
      .enabled(!this.isModelBusy)
      .backgroundColor(this.isModelBusy ? '#CBD5E1' : '#16A34A')
      .fontColor(Color.White)
      .borderRadius(12)
      .layoutWeight(1)
      .onClick(async () => {
        await this.importModel(modelName);
      });
  }

  @Builder
  private modelGroupCard(title: string, subtitle: string, fp32Name: string, fp16Name: string, int8Name: string) {
    Column({ space: 14 }) {
      this.sectionTitle(title, subtitle)

      Row({ space: 10 }) {
        this.modelButton('导入 FP32', fp32Name)
        this.modelButton('导入 FP16', fp16Name)
        this.modelButton('导入 INT8', int8Name)
      }
      .width('100%')
    }
    .width('100%')
    .padding(16)
    .backgroundColor('#FFFFFF')
    .borderRadius(18);
  }

  build() {
    Scroll() {
      Column({ space: 16 }) {
        this.pageTitle()

        Row({ space: 16 }) {
          Column() {
            this.infoCard()
          }
          .layoutWeight(1)

          Column() {
            this.statusCard()
          }
          .layoutWeight(1)
        }
        .width('100%')

        this.modelGroupCard(
          'YOLOv8 系列',
          '通用 YOLOv8 模型导入',
          YOLOV8N_CONFIG.modelFileName,
          YOLOV8N_FP16_CONFIG.modelFileName,
          YOLOV8N_INT8_CONFIG.modelFileName
        )

        this.modelGroupCard(
          'YOLO26 NC1 系列',
          '基础 NC1 版本模型',
          YOLO26_NC1_NAME,
          YOLO26_NC1_FP16_NAME,
          YOLO26_NC1_INT8_NAME
        )

        this.modelGroupCard(
          'YOLO26 NC1C2 系列',
          '扩展 NC1C2 版本模型',
          YOLO26_NC1C2_NAME,
          YOLO26_NC1C2_FP16_NAME,
          YOLO26_NC1C2_INT8_NAME
        )

        this.modelGroupCard(
          'YOLO26 SC1C2C3 系列',
          '扩展 SC1C2C3 版本模型',
          YOLO26_SC1C2C3_NAME,
          YOLO26_SC1C2C3_FP16_NAME,
          YOLO26_SC1C2C3_INT8_NAME
        )
      }
      .width('100%')
      .padding(20)
      .alignItems(HorizontalAlign.Start);
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F1F5F9');
  }
}