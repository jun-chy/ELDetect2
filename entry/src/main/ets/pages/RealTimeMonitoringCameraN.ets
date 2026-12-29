import { abilityAccessCtrl, common } from '@kit.AbilityKit';
import { camera } from '@kit.CameraKit';
import { image } from '@kit.ImageKit';
import { fileIo } from '@kit.CoreFileKit';
import { BusinessError } from '@ohos.base';
import { picker } from '@kit.CoreFileKit';
import photoAccessHelper from '@ohos.file.photoAccessHelper'
import { media } from '@kit.MediaKit';
import {
  detectOneImage as detectYolov8OneImage,
  DetectOneImageOptions as Yolov8DetectOneImageOptions,
  DetectionResult as Yolov8DetectionResult
} from '../util/Yolov8DetectFunction';

import {
  detectOneImage as detectYolo26OneImage,
  DetectOneImageOptions as Yolo26DetectOneImageOptions,
  DetectionResult as Yolo26DetectionResult
} from '../util/Yolo26DetectFunction';

import {
  DetectionModelId,
  getDetectionModelConfig
} from '../util/DetectionTypes';

import {
  DetectionRecord,
  DetectionParam,
  SimpleDetectionResult
} from '../util/DetectionRecord';
import { DetectionRecordStorage } from '../util/DetectionRecordStorage';
import { checkLabelPosition } from '../util/lablePositionCheck';
import {
  QualityDataHub,
  DetectionIngestPayload,
  DetectionIngestBox,
  DetectionIngestModel,
  DetectionIngestLabelCheck
} from '../util/QualityDataHub';
import DetectionDataService from '../util/DetectionDataService'
import { MorandiGreenTheme } from '../common/MorandiGreenTheme'


let GLOBAL_DETECT_BUSY: boolean = false;

type SourceType = 'camera' | 'videoPicker' | 'videoFile';

interface Device {
  id: string;
  name: string;
  sourceType: SourceType;
  cameraId: string;
  videoUri: string;
}

interface GridCell {
  deviceId: string | null;
  sourceType: SourceType;
  videoUri: string;
  videoName: string;
  detectEnabled: boolean;
  selectedProfileKey: string;
}

interface PickedVideo {
  uri: string;
  name: string;
}

interface SelectOption {
  value: string;
}

interface VideoDetectionResult {
  x: number
  y: number
  w: number
  h: number
  class: number
  conf: number
}

@Observed
class WindowDetectionInfo {
  detections: VideoDetectionResult[] = []
  statusText: string = ''
}

@Component
export struct LocalCameraView {
  @Prop index: number = 0;

  @Watch('onSelectedCameraIdChanged')
  @Prop selectedCameraId: string = '';

  @Watch('onEnableDetectChanged')
  @Prop enableDetect: boolean = false;

  @Watch('onSelectedProfileKeyChanged')
  @Prop selectedProfileKey: string = '';

  @Prop currentModelId: DetectionModelId = DetectionModelId.YOLO26NC1C2;
  @ObjectLink detectInfo: WindowDetectionInfo

  @State detections: VideoDetectionResult[] = [];
  @State statusText: string = '等待启动';
  @State previewImageWidth: number = 640;
  @State previewImageHeight: number = 640;
  @State currentTempFileUri: string = '';


  private xComponentController: XComponentController = new XComponentController();

  private surfaceId: string = '';
  private surfaceReady: boolean = false;
  private hasCameraPermission: boolean = false;
  private isStarting: boolean = false;
  private isReleased: boolean = false;

  private cameraManager: camera.CameraManager | undefined = undefined;
  private cameras: Array<camera.CameraDevice> | undefined = undefined;
  private cameraInput: camera.CameraInput | undefined = undefined;
  private previewOutput: camera.PreviewOutput | undefined = undefined;
  private receiverOutput: camera.PreviewOutput | undefined = undefined;
  private session: camera.PhotoSession | undefined = undefined;
  private imageReceiver: image.ImageReceiver | undefined = undefined;

  private isDetecting: boolean = false;
  private lastDetectTime: number = 0;

  onSelectedCameraIdChanged() {
    this.restartCameraIfNeeded();
  }

  onSelectedProfileKeyChanged() {
    this.restartCameraIfNeeded();
  }

  onEnableDetectChanged() {
    this.restartCameraIfNeeded();
  }

  private isUsingYolo26(): boolean {
    return this.currentModelId === DetectionModelId.YOLO26NC1 ||
      this.currentModelId === DetectionModelId.YOLO26NC1_FP16 ||
      this.currentModelId === DetectionModelId.YOLO26NC1_INT8 ||
      this.currentModelId === DetectionModelId.YOLO26NC1C2 ||
      this.currentModelId === DetectionModelId.YOLO26NC1C2_FP16 ||
      this.currentModelId === DetectionModelId.YOLO26NC1C2_INT8 ||
      this.currentModelId === DetectionModelId.YOLO26SC1C2C3 ||
      this.currentModelId === DetectionModelId.YOLO26SC1C2C3_FP16 ||
      this.currentModelId === DetectionModelId.YOLO26SC1C2C3_INT8;
  }

  private getCurrentModelConfig() {
    return getDetectionModelConfig(this.currentModelId);
  }

  private getCurrentModelDisplayName(): string {
    return this.getCurrentModelConfig().displayName;
  }

  private getCurrentModelFileName(): string {
    return this.getCurrentModelConfig().modelFileName;
  }

  private getCurrentModelInputWidth(): number {
    return this.getCurrentModelConfig().inputWidth;
  }

  private getCurrentModelInputHeight(): number {
    return this.getCurrentModelConfig().inputHeight;
  }

  private getCurrentModelConfThreshold(): number {
    return this.getCurrentModelConfig().confThreshold;
  }

  private restartCameraIfNeeded() {
    if (this.surfaceReady && this.surfaceId && !this.isReleased) {
      this.releaseCamera().then(() => {
        this.tryStartCamera();
      });
    }
  }

  private getAbilityContext(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  private toIngestBoxes(detections: VideoDetectionResult[]): DetectionIngestBox[] {
    const boxes: DetectionIngestBox[] = [];
    for (let i = 0; i < detections.length; i++) {
      const det = detections[i];
      boxes.push({
        x: det.x,
        y: det.y,
        w: det.w,
        h: det.h,
        class: det.class,
        conf: det.conf
      });
    }
    return boxes;
  }

  private buildLabelCheckForIngest(detections: VideoDetectionResult[]) {
    const packageBox = detections.find((r: VideoDetectionResult) => r.class === 0) || null;
    const labelBox = detections.find((r: VideoDetectionResult) => r.class === 1) || null;
    return checkLabelPosition(
      packageBox ? { x1: packageBox.x, y1: packageBox.y, x2: packageBox.x + packageBox.w, y2: packageBox.y + packageBox.h, classId: 0, label: '', confidence: 0 } : null,
      labelBox ? { x1: labelBox.x, y1: labelBox.y, x2: labelBox.x + labelBox.w, y2: labelBox.y + labelBox.h, classId: 1, label: '', confidence: 0 } : null
    );
  }

  private async autoIngestFrame(frameUri: string, detections: VideoDetectionResult[]): Promise<void> {
    const checkResult = this.buildLabelCheckForIngest(detections);
    const ingestModel: DetectionIngestModel = {
      modelName: this.getCurrentModelFileName(),
      modelInputHeight: this.getCurrentModelInputHeight(),
      modelInputWidth: this.getCurrentModelInputWidth(),
      confThreshold: this.getCurrentModelConfThreshold(),
      maxResults: 10,
      nmsThreshold: 0.45
    };
    const ingestLabelCheck: DetectionIngestLabelCheck = {
      message: checkResult.message,
      ok: checkResult.ok,
      xOffsetRatio: checkResult.detail ? checkResult.detail.xOffsetRatio : null,
      yOffsetRatio: checkResult.detail ? checkResult.detail.yOffsetRatio : null
    };

    const dataService = DetectionDataService.getInstance()
    const hostContext = this.getUIContext().getHostContext()
    if (hostContext) {
      dataService.setContext(hostContext)
    }

    const resp = await dataService.ingestCameraStreamV2({
      streamUrl: `rtsp://local-camera/${this.index}`,
      protocol: 'RTSP',
      deviceId: `camera_${this.index}`,
      frameUri: frameUri,
      timestamp: Date.now(),
      model: ingestModel,
      boxes: this.toIngestBoxes(detections),
      labelCheck: ingestLabelCheck
    })

    if (resp.code !== 0) {
      this.statusText = `自动入库失败: ${resp.message}`
    }
  }

  aboutToAppear() {
    this.isReleased = false;
  }

  private scheduleRestartCamera(): void {
    if (!this.surfaceReady || !this.surfaceId || this.isReleased) {
      return;
    }

    setTimeout(async () => {
      await this.tryStartCamera();
    }, 150);
  }

  private async ensureCameraPermission(): Promise<boolean> {
    try {
      const atManager = abilityAccessCtrl.createAtManager();
      const result = await atManager.requestPermissionsFromUser(
        this.getAbilityContext(),
        ['ohos.permission.CAMERA']
      );

      let granted = true;
      if (!result || !result.authResults || result.authResults.length === 0) {
        granted = false;
      } else {
        for (let i = 0; i < result.authResults.length; i++) {
          if (result.authResults[i] !== abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED) {
            granted = false;
            break;
          }
        }
      }

      this.hasCameraPermission = granted;
      return granted;
    } catch (error) {
      const err = error as BusinessError;
      this.statusText = `权限失败: ${err.code}`;
      this.hasCameraPermission = false;
      return false;
    }
  }

  private findSelectedCamera(): camera.CameraDevice {
    if (!this.cameras || this.cameras.length === 0) {
      throw new Error('没有可用摄像头');
    }

    if (this.selectedCameraId) {
      const matched = this.cameras.find((cam: camera.CameraDevice) => cam.cameraId === this.selectedCameraId);
      if (matched) {
        return matched;
      }
    }

    return this.cameras[0];
  }

  private pickBestPreviewProfile(profiles: Array<camera.Profile>): camera.Profile {
    if (this.selectedProfileKey) {
      const matched = profiles.find((profile: camera.Profile) => {
        return `${profile.size.width}x${profile.size.height}` === this.selectedProfileKey;
      });
      if (matched) {
        return matched;
      }
    }

    const prefer640 = profiles.find((profile: camera.Profile) => {
      return profile.size.width === 640 && profile.size.height === 640;
    });
    if (prefer640) {
      return prefer640;
    }

    return profiles[0];
  }

  private async tryStartCamera(): Promise<void> {
    if (this.isReleased || this.isStarting) {
      return;
    }

    if (!this.surfaceReady || !this.surfaceId) {
      this.statusText = '等待 Surface';
      return;
    }

    if (!this.hasCameraPermission) {
      const granted = await this.ensureCameraPermission();
      if (!granted) {
        this.statusText = '没有相机权限';
        return;
      }
    }

    await this.startCameraInternal();
  }

  private async startCameraInternal(): Promise<void> {
    if (this.isStarting) {
      return;
    }

    this.isStarting = true;
    this.statusText = '启动中...';

    try {
      await this.releaseCamera();

      const context = this.getAbilityContext();
      this.cameraManager = camera.getCameraManager(context);
      if (!this.cameraManager) {
        this.statusText = '获取 CameraManager 失败';
        return;
      }

      this.cameras = this.cameraManager.getSupportedCameras();
      if (!this.cameras || this.cameras.length === 0) {
        this.statusText = '未发现摄像头';
        return;
      }

      const selectedCamera = this.findSelectedCamera();

      const sceneModes = this.cameraManager.getSupportedSceneModes(selectedCamera);
      const supportPhoto = sceneModes.indexOf(camera.SceneMode.NORMAL_PHOTO) >= 0;
      if (!supportPhoto) {
        this.statusText = '当前摄像头不支持 NORMAL_PHOTO';
        return;
      }

      const capability = this.cameraManager.getSupportedOutputCapability(
        selectedCamera,
        camera.SceneMode.NORMAL_PHOTO
      );
      if (!capability.previewProfiles || capability.previewProfiles.length === 0) {
        this.statusText = '没有可用预览能力';
        return;
      }

      const previewProfile = this.pickBestPreviewProfile(capability.previewProfiles);
      this.previewImageWidth = previewProfile.size.width;
      this.previewImageHeight = previewProfile.size.height;

      this.cameraInput = this.cameraManager.createCameraInput(selectedCamera);
      await this.cameraInput.open();

      this.previewOutput = await this.cameraManager.createPreviewOutput(previewProfile, this.surfaceId);
      this.previewOutput.on('frameStart', () => {
        if (!this.enableDetect) {
          this.statusText = `预览中: ${selectedCamera.cameraId} (${previewProfile.size.width}x${previewProfile.size.height})`;
          return;
        }

        if (!this.isDetecting && this.detections.length === 0) {
          // this.statusText = `等待检测: ${selectedCamera.cameraId} / ${this.getCurrentModelDisplayName()} / ${previewProfile.size.width}x${previewProfile.size.height}`;
        }
      });
      this.previewOutput.on('error', (err: BusinessError) => {
        this.statusText = `预览异常: ${err.code}`;
      });

      this.session = this.cameraManager.createSession(
        camera.SceneMode.NORMAL_PHOTO
      ) as camera.PhotoSession;

      this.session.beginConfig();
      this.session.addInput(this.cameraInput);
      this.session.addOutput(this.previewOutput);

      if (this.enableDetect) {
        this.imageReceiver = image.createImageReceiver(
          previewProfile.size,
          image.ImageFormat.JPEG,
          2
        );

        const receiverSurfaceId = await this.imageReceiver.getReceivingSurfaceId();
        this.receiverOutput = await this.cameraManager.createPreviewOutput(previewProfile, receiverSurfaceId);
        this.session.addOutput(this.receiverOutput);
      }

      await this.session.commitConfig();
      await this.session.start();

      if (this.enableDetect) {
        this.registerDetectionLoop();
      } else {
        this.detections = [];
      }
    } catch (error) {
      const err = error as BusinessError;
      this.statusText = `启动失败: ${err.code} ${err.message ?? ''}`;
      await this.releaseCamera();
    } finally {
      this.isStarting = false;
    }
  }

  private registerDetectionLoop(): void {
    if (!this.enableDetect || !this.imageReceiver) {
      this.statusText = '检测未启用或接收器未初始化';
      return;
    }

    this.statusText = `等待首帧检测: ${this.getCurrentModelDisplayName()}`;

    this.imageReceiver.on('imageArrival', async () => {
      const now = Date.now();

      if (this.isDetecting || GLOBAL_DETECT_BUSY) {
        return;
      }

      if (now - this.lastDetectTime < 800) {
        return;
      }

      this.isDetecting = true;
      GLOBAL_DETECT_BUSY = true;
      this.lastDetectTime = now;
      this.statusText = `收到图像帧，开始检测: ${this.getCurrentModelDisplayName()}`;

      let tempFile: string = '';
      let img: image.Image | undefined = undefined;

      try {
        img = await this.imageReceiver?.readNextImage();
        if (!img) {
          this.statusText = '收到 imageArrival，但未读取到图像';
          return;
        }

        const component = await img.getComponent(image.ComponentType.JPEG);
        const buffer = component.byteBuffer;

        const context = this.getAbilityContext();
        tempFile = `${context.cacheDir}/temp_frame_${this.index}_${Date.now()}.jpg`;

        const file = fileIo.openSync(
          tempFile,
          fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC
        );
        fileIo.writeSync(file.fd, buffer);
        fileIo.closeSync(file);

        const modelName: string = this.getCurrentModelFileName();
        const modelInputHeight: number = this.getCurrentModelInputHeight();
        const modelInputWidth: number = this.getCurrentModelInputWidth();
        const confThreshold: number = this.getCurrentModelConfThreshold();
        const maxResults: number = 10;

        let frameDetections: VideoDetectionResult[] = [];

        if (this.isUsingYolo26()) {
          const detectOptions: Yolo26DetectOneImageOptions = {
            uri: tempFile,
            modelId: this.currentModelId,
            modelName: modelName,
            modelInputHeight: modelInputHeight,
            modelInputWidth: modelInputWidth,
            confThreshold: confThreshold,
            maxResults: maxResults
          };

          const results: Yolo26DetectionResult[] = await detectYolo26OneImage(detectOptions);
          const mapped: VideoDetectionResult[] = [];
          for (let i = 0; i < results.length; i++) {
            const item = results[i];
            mapped.push({
              x: item.x,
              y: item.y,
              w: item.w,
              h: item.h,
              class: item.class,
              conf: item.conf
            });
          }
          frameDetections = mapped;
        } else {
          const detectOptions: Yolov8DetectOneImageOptions = {
            uri: tempFile,
            modelName: modelName,
            modelInputHeight: modelInputHeight,
            modelInputWidth: modelInputWidth,
            confThreshold: confThreshold,
            maxResults: maxResults
          };

          const results: Yolov8DetectionResult[] = await detectYolov8OneImage(detectOptions);
          const mapped: VideoDetectionResult[] = [];
          for (let i = 0; i < results.length; i++) {
            const item = results[i];
            mapped.push({
              x: item.x,
              y: item.y,
              w: item.w,
              h: item.h,
              class: item.class,
              conf: item.conf
            });
          }
          frameDetections = mapped;
        }

        this.detections = [...frameDetections]
        this.detectInfo.detections = [...frameDetections]
        this.detectInfo.statusText = frameDetections.length > 0
          ? `检测到 ${frameDetections.length} 个目标`
          : '未检测到目标'

        if (tempFile) {
          try {
            const context = this.getAbilityContext();
            const persistentFile = `${context.filesDir}/camera_frame_${this.index}_${Date.now()}.jpg`;
            fileIo.copyFileSync(tempFile, persistentFile);
            this.currentTempFileUri = `file://${persistentFile}`;
            await this.autoIngestFrame(this.currentTempFileUri, frameDetections);
          } catch (_) {}
        }
      } catch (error) {
        const errText = JSON.stringify(error);
        this.statusText = `检测异常: ${errText}`;
        this.detectInfo.detections = []
        this.detectInfo.statusText = '检测异常'
      } finally {
        try {
          if (img) {
            img.release();
          }
        } catch (_) {}

        try {
          if (tempFile) {
            fileIo.unlinkSync(tempFile);
          }
        } catch (_) {}

        this.isDetecting = false;
        GLOBAL_DETECT_BUSY = false;
      }
    });
  }

  async saveCurrentFrameDetection(): Promise<void> {
    if (this.detections.length === 0) {
      this.statusText = '⚠️ 当前没有检测结果可保存';
      return;
    }

    if (!this.currentTempFileUri) {
      this.statusText = '⚠️ 当前没有可保存的图像文件';
      return;
    }

    try {
      const startTime: number = Date.now();
      this.statusText = '🚀 正在保存当前帧检测结果...';

      const originalImageUri: string = this.currentTempFileUri;
      const renderedImageUri: string = this.currentTempFileUri;

      const detectionParams: DetectionParam = new DetectionParam(
        this.getCurrentModelFileName(),
        this.getCurrentModelInputHeight(),
        this.getCurrentModelInputWidth(),
        this.getCurrentModelConfThreshold(),
        10,
        0.45
      );

      const simpleResults: SimpleDetectionResult[] = [];
      for (const det of this.detections) {
        simpleResults.push(new SimpleDetectionResult(
          det.x,
          det.y,
          det.w,
          det.h,
          det.class,
          det.conf
        ));
      }

      const packageBox = simpleResults.find(r => r.class === 0) || null;
      const labelBox = simpleResults.find(r => r.class === 1) || null;
      const checkResult = checkLabelPosition(
        packageBox ? { x1: packageBox.x, y1: packageBox.y, x2: packageBox.x + packageBox.w, y2: packageBox.y + packageBox.h, classId: 0, label: '', confidence: 0 } : null,
        labelBox ? { x1: labelBox.x, y1: labelBox.y, x2: labelBox.x + labelBox.w, y2: labelBox.y + labelBox.h, classId: 1, label: '', confidence: 0 } : null
      );

      const id: string = `camera_record_${Date.now()}_${Math.random().toString(36).substr(2, 9)}`;
      const deviceId: string = `camera_${this.index}`;

      const record: DetectionRecord = new DetectionRecord(
        id,
        Date.now(),
        deviceId,
        originalImageUri,
        renderedImageUri,
        detectionParams,
        simpleResults,
        checkResult.message,
        checkResult.ok,
        checkResult.detail ? checkResult.detail.xOffsetRatio : null,
        checkResult.detail ? checkResult.detail.yOffsetRatio : null,
        'CAMERA'
      );

      const storage = DetectionRecordStorage.getInstance();
      await storage.saveRecord(record);

      try {
        const payload: DetectionIngestPayload = this.buildIngestPayloadFromRecord(record);
        await QualityDataHub.getInstance().ingestDetectionResult(payload);
        console.log('[LocalCameraView] 数据已推送到数据中心');
      } catch (hubError) {
        console.error('[LocalCameraView] 推送数据到数据中心失败:', hubError);
      }

      const duration: number = Date.now() - startTime;
      this.statusText = `✅ 保存成功 (${duration}ms) - ${simpleResults.length}个目标`;
    } catch (error) {
      const errText = JSON.stringify(error);
      this.statusText = `❌ 保存失败: ${errText}`;
    }
  }

  async releaseCamera(): Promise<void> {
    try {
      if (this.session) {
        await this.session.stop();
      }
    } catch (_) {}

    try {
      if (this.previewOutput) {
        await this.previewOutput.release();
      }
    } catch (_) {}

    try {
      if (this.receiverOutput) {
        await this.receiverOutput.release();
      }
    } catch (_) {}

    try {
      if (this.cameraInput) {
        await this.cameraInput.close();
      }
    } catch (_) {}

    try {
      if (this.session) {
        await this.session.release();
      }
    } catch (_) {}

    try {
      if (this.imageReceiver) {
        await this.imageReceiver.release();
      }
    } catch (_) {}
    this.session = undefined;
    this.previewOutput = undefined;
    this.receiverOutput = undefined;
    this.cameraInput = undefined;
    this.imageReceiver = undefined;
    this.cameraManager = undefined;
    this.cameras = undefined;
    this.detections = [];
    this.isDetecting = false;
    this.lastDetectTime = 0;
    this.detectInfo.detections = [];
    this.detectInfo.statusText = '';
  }

  private buildIngestPayloadFromRecord(record: DetectionRecord): DetectionIngestPayload {
    const model: DetectionIngestModel = {
      modelName: record.detectionParams.modelName,
      modelInputHeight: record.detectionParams.modelInputHeight,
      modelInputWidth: record.detectionParams.modelInputWidth,
      confThreshold: record.detectionParams.confThreshold,
      maxResults: record.detectionParams.maxResults,
      nmsThreshold: record.detectionParams.nmsThreshold
    }

    const boxes: DetectionIngestBox[] = []
    for (let i = 0; i < record.detectionResults.length; i++) {
      const r = record.detectionResults[i]
      boxes.push({
        x: r.x,
        y: r.y,
        w: r.w,
        h: r.h,
        class: r.class,
        conf: r.conf
      })
    }

    const labelCheck: DetectionIngestLabelCheck = {
      message: record.labelPosition || '--',
      ok: record.labelPositionOk,
      xOffsetRatio: record.labelOffsetXRatio,
      yOffsetRatio: record.labelOffsetYRatio
    }

    return {
      sourceType: record.dataSource as 'CAMERA' | 'VIDEO' | 'IMAGE',
      timestamp: record.timestamp,
      deviceId: record.deviceId,
      model: model,
      imageUri: record.originalImageUri,
      renderedUri: record.renderedImageUri,
      boxes: boxes,
      labelCheck: labelCheck
    }
  }

  onPageShow() {
    this.scheduleRestartCamera();
  }

  onPageHide() {
    this.releaseCamera();
  }

  aboutToDisappear() {
    this.isReleased = true;
    this.releaseCamera();
  }

  build() {
    Stack() {
      XComponent({
        id: `camera_preview_${this.index}_${this.selectedCameraId}_${this.selectedProfileKey}_${this.enableDetect ? 'detect' : 'preview'}`,
        type: XComponentType.SURFACE,
        controller: this.xComponentController
      })
        .onLoad(() => {
          this.surfaceId = this.xComponentController.getXComponentSurfaceId();
          this.surfaceReady = true;
          this.scheduleRestartCamera();
        })
        .width('100%')
        .height('100%')
        .backgroundColor(Color.Black);

      // FIXME: 画框有问题，先去掉
      // ForEach(this.detections, (det: VideoDetectionResult) => {
      //   Rect()
      //     .position({
      //       x: `${(det.x / this.previewImageWidth) * 100}%`,
      //       y: `${(det.y / this.previewImageHeight) * 100}%`
      //     })
      //     .width(`${(det.w / this.previewImageWidth) * 100}%`)
      //     .height(`${(det.h / this.previewImageHeight) * 100}%`)
      //     .fill(Color.Transparent)
      //     .stroke(MorandiGreenTheme.danger)
      //     .strokeWidth(3);
      // });

      Row({ space: 8 }) {
        Text(this.statusText)
          .fontSize(12)
          .fontColor(MorandiGreenTheme.white)
          .backgroundColor('rgba(0,0,0,0.5)')
          .padding({ left: 8, right: 8, top: 4, bottom: 4 })
          .borderRadius(6)
          .layoutWeight(1);

        Button('保存')
          .fontSize(12)
          .fontColor(MorandiGreenTheme.white)
          .backgroundColor(MorandiGreenTheme.brandPrimaryDeep)
          .height(24)
          .padding({ left: 12, right: 12 })
          .borderRadius(6)
          .onClick(() => {
            this.saveCurrentFrameDetection();
          });
      }
      .position({ x: 8, y: 8 })
      .width('calc(100% - 16px)');

    }
    .width('100%')
    .height('100%');
  }
}

@Component
export struct LocalVideoView {
  @Prop index: number = 0;

  @Watch('onVideoUriChanged')
  @Prop videoUri: string = '';

  @Watch('onEnableDetectChanged')
  @Prop enableDetect: boolean = false;

  @Prop videoName: string = '';
  @Prop currentModelId: DetectionModelId = DetectionModelId.YOLOV8N_FP16;
  @ObjectLink detectInfo: WindowDetectionInfo

  @State detections: VideoDetectionResult[] = [];
  @State statusText: string = '';
  @State previewImageWidth: number = 640;
  @State previewImageHeight: number = 640;
  @State currentTempFileUri: string = '';

  private controller: VideoController = new VideoController();
  private isReleased: boolean = false;
  private isDetecting: boolean = false;
  private lastDetectTime: number = 0;
  private detectTimerId: number = -1;
  private currentFrameTimeUs: number = 0;
  private frameStepUs: number = 800000;

  onVideoUriChanged(): void {
    this.currentFrameTimeUs = 0;
    this.detections = [];
    this.detectInfo.detections = [];
    this.detectInfo.statusText = '';
    this.startVideoDetectLoop();
  }

  onEnableDetectChanged(): void {
    this.startVideoDetectLoop();
  }

  private isUsingYolo26(): boolean {
    return this.currentModelId === DetectionModelId.YOLO26NC1 ||
      this.currentModelId === DetectionModelId.YOLO26NC1_FP16 ||
      this.currentModelId === DetectionModelId.YOLO26NC1_INT8 ||
      this.currentModelId === DetectionModelId.YOLO26NC1C2 ||
      this.currentModelId === DetectionModelId.YOLO26NC1C2_FP16 ||
      this.currentModelId === DetectionModelId.YOLO26NC1C2_INT8;
  }

  private getCurrentModelConfig() {
    return getDetectionModelConfig(this.currentModelId);
  }

  private getCurrentModelDisplayName(): string {
    return this.getCurrentModelConfig().displayName;
  }

  private getCurrentModelFileName(): string {
    return this.getCurrentModelConfig().modelFileName;
  }

  private getCurrentModelInputWidth(): number {
    return this.getCurrentModelConfig().inputWidth;
  }

  private getCurrentModelInputHeight(): number {
    return this.getCurrentModelConfig().inputHeight;
  }

  private getCurrentModelConfThreshold(): number {
    return this.getCurrentModelConfig().confThreshold;
  }

  private getAbilityContext(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  private toIngestBoxes(detections: VideoDetectionResult[]): DetectionIngestBox[] {
    const boxes: DetectionIngestBox[] = [];
    for (let i = 0; i < detections.length; i++) {
      const det = detections[i];
      boxes.push({
        x: det.x,
        y: det.y,
        w: det.w,
        h: det.h,
        class: det.class,
        conf: det.conf
      });
    }
    return boxes;
  }

  private async autoIngestFrame(frameUri: string, detections: VideoDetectionResult[]): Promise<void> {
    const ingestModel: DetectionIngestModel = {
      modelName: this.getCurrentModelFileName(),
      modelInputHeight: this.getCurrentModelInputHeight(),
      modelInputWidth: this.getCurrentModelInputWidth(),
      confThreshold: this.getCurrentModelConfThreshold(),
      maxResults: 10,
      nmsThreshold: 0.45
    };
    const ingestLabelCheck: DetectionIngestLabelCheck = {
      message: '--',
      ok: null,
      xOffsetRatio: null,
      yOffsetRatio: null
    };

    const dataService = DetectionDataService.getInstance()
    const hostContext = this.getUIContext().getHostContext()
    if (hostContext) {
      dataService.setContext(hostContext)
    }

    const videoName = this.videoName || (this.videoUri.split('/').pop() || 'video.mp4')
    const resp = await dataService.parseLocalVideoV2({
      videoUri: this.videoUri,
      fileName: videoName,
      durationSec: this.currentFrameTimeUs / 1000000,
      fps: 25,
      frameUris: frameUri ? [frameUri] : [],
      timestamp: Date.now(),
      deviceId: `video_device_${this.index}`,
      model: ingestModel,
      boxes: this.toIngestBoxes(detections),
      labelCheck: ingestLabelCheck
    })

    if (resp.code !== 0) {
      this.statusText = `自动入库失败: ${resp.message}`
    }
  }

  aboutToAppear() {
    this.isReleased = false;
    this.startVideoDetectLoop();
  }

  aboutToDisappear() {
    this.isReleased = true;
    this.stopVideoDetectLoop();
  }

  private startVideoDetectLoop(): void {
    this.stopVideoDetectLoop();

    if (!this.videoUri) {
      this.statusText = '通道未就绪';
      return;
    }

    // this.statusText = this.enableDetect
    //   ? `视频播放中，等待检测: ${this.getCurrentModelDisplayName()}`
    //   : '视频播放中';

    const timerId: number = setInterval((): void => {
      if (this.isReleased || !this.enableDetect || !this.videoUri) {
        return;
      }

      const now: number = Date.now();
      if (this.isDetecting || GLOBAL_DETECT_BUSY) {
        return;
      }
      if (now - this.lastDetectTime < 800) {
        return;
      }

      this.detectCurrentVideoFrame();
    }, 300);

    this.detectTimerId = timerId;
  }

  private stopVideoDetectLoop(): void {
    if (this.detectTimerId >= 0) {
      clearInterval(this.detectTimerId);
      this.detectTimerId = -1;
    }
    this.isDetecting = false;
    this.detectInfo.detections = [];
    this.detectInfo.statusText = '';
  }

  private async detectCurrentVideoFrame(): Promise<void> {
    this.isDetecting = true;
    GLOBAL_DETECT_BUSY = true;
    this.lastDetectTime = Date.now();

    let tempFile: string = '';
    let openedFile: fileIo.File | undefined = undefined;
    let avImageGenerator: media.AVImageGenerator | undefined = undefined;
    let pixelMap: image.PixelMap | undefined = undefined;

    try {
      const context = this.getAbilityContext();

      const uri: string = this.videoUri;
      openedFile = await fileIo.open(uri, fileIo.OpenMode.READ_ONLY);
      if (this.isReleased || !this.enableDetect || this.videoUri !== uri) {
        return;
      }

      const avFileDescriptor: media.AVFileDescriptor = {
        fd: openedFile.fd,
        offset: 0,
        length: -1
      };

      avImageGenerator = await media.createAVImageGenerator();
      avImageGenerator.fdSrc = avFileDescriptor;

      tempFile = `${context.cacheDir}/temp_video_frame_${this.index}_${Date.now()}.jpg`;

      const timeUs: number = this.currentFrameTimeUs;
      const queryOption: media.AVImageQueryOptions = media.AVImageQueryOptions.AV_IMAGE_QUERY_NEXT_SYNC;
      const param: media.PixelMapParams = {
        width: 640,
        height: 640
      };

      pixelMap = await avImageGenerator.fetchFrameByTime(timeUs, queryOption, param);

      const packOpts: image.PackingOption = {
        format: 'image/jpeg',
        quality: 92
      };

      const imagePackerApi: image.ImagePacker = image.createImagePacker();
      const arrayBuffer: ArrayBuffer = await imagePackerApi.packing(pixelMap, packOpts);

      const outFile = fileIo.openSync(
        tempFile,
        fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC
      );
      fileIo.writeSync(outFile.fd, arrayBuffer);
      fileIo.closeSync(outFile);

      const imageInfo: image.ImageInfo = await pixelMap.getImageInfo();
      this.previewImageWidth = imageInfo.size.width;
      this.previewImageHeight = imageInfo.size.height;

      const modelName: string = this.getCurrentModelFileName();
      const modelInputHeight: number = this.getCurrentModelInputHeight();
      const modelInputWidth: number = this.getCurrentModelInputWidth();
      const confThreshold: number = this.getCurrentModelConfThreshold();
      const maxResults: number = 10;

      let frameDetections: VideoDetectionResult[] = [];

      if (this.isUsingYolo26()) {
        const detectOptions: Yolo26DetectOneImageOptions = {
          uri: tempFile,
          modelId: this.currentModelId,
          modelName: modelName,
          modelInputHeight: modelInputHeight,
          modelInputWidth: modelInputWidth,
          confThreshold: confThreshold,
          maxResults: maxResults
        };

        const results: Yolo26DetectionResult[] = await detectYolo26OneImage(detectOptions);
        const mapped: VideoDetectionResult[] = [];
        for (let i = 0; i < results.length; i++) {
          const item = results[i];
          mapped.push({
            x: item.x,
            y: item.y,
            w: item.w,
            h: item.h,
            class: item.class,
            conf: item.conf
          });
        }
        frameDetections = mapped;
      } else {
        const detectOptions: Yolov8DetectOneImageOptions = {
          uri: tempFile,
          modelName: modelName,
          modelInputHeight: modelInputHeight,
          modelInputWidth: modelInputWidth,
          confThreshold: confThreshold,
          maxResults: maxResults
        };

        const results: Yolov8DetectionResult[] = await detectYolov8OneImage(detectOptions);
        const mapped: VideoDetectionResult[] = [];
        for (let i = 0; i < results.length; i++) {
          const item = results[i];
          mapped.push({
            x: item.x,
            y: item.y,
            w: item.w,
            h: item.h,
            class: item.class,
            conf: item.conf
          });
        }
        frameDetections = mapped;
      }

      this.detections = [...frameDetections]
      this.detectInfo.detections = [...frameDetections]
      this.detectInfo.statusText = frameDetections.length > 0
        ? `检测到 ${frameDetections.length} 个目标`
        : '未检测到目标'

      if (tempFile) {
        try {
          const context = this.getAbilityContext();
          const persistentFile = `${context.filesDir}/video_frame_${this.index}_${Date.now()}.jpg`;
          fileIo.copyFileSync(tempFile, persistentFile);
          this.currentTempFileUri = persistentFile;
          await this.autoIngestFrame(this.currentTempFileUri, frameDetections);
        } catch (copyError) {
          console.error(`[LocalVideoView] 保存临时文件失败: ${JSON.stringify(copyError)}`);
        }
      }

      this.currentFrameTimeUs += this.frameStepUs;
    } catch (error) {
      const err: BusinessError = error as BusinessError;
      this.statusText = `视频检测异常: ${err.code} ${err.message ?? ''}`;
      this.detectInfo.detections = []
      this.detectInfo.statusText = '检测异常'
    } finally {
      try {
        await pixelMap?.release();
      } catch (_) {}
      try {
        await avImageGenerator?.release();
      } catch (_) {}
      try {
        if (openedFile) {
          await fileIo.close(openedFile);
        }
      } catch (_) {}
      try {
        if (tempFile) {
          fileIo.unlinkSync(tempFile);
        }
      } catch (_) {}

      this.isDetecting = false;
      GLOBAL_DETECT_BUSY = false;
    }
  }

  private buildIngestPayloadFromRecord(record: DetectionRecord): DetectionIngestPayload {
    const model: DetectionIngestModel = {
      modelName: record.detectionParams.modelName,
      modelInputHeight: record.detectionParams.modelInputHeight,
      modelInputWidth: record.detectionParams.modelInputWidth,
      confThreshold: record.detectionParams.confThreshold,
      maxResults: record.detectionParams.maxResults,
      nmsThreshold: record.detectionParams.nmsThreshold
    }
    const boxes: DetectionIngestBox[] = []
    for (let i = 0; i < record.detectionResults.length; i++) {
      const r = record.detectionResults[i]
      boxes.push({
        x: r.x,
        y: r.y,
        w: r.w,
        h: r.h,
        class: r.class,
        conf: r.conf
      })
    }

    const labelCheck: DetectionIngestLabelCheck = {
      message: record.labelPosition || '--',
      ok: record.labelPositionOk,
      xOffsetRatio: record.labelOffsetXRatio,
      yOffsetRatio: record.labelOffsetYRatio
    }

    return {
      sourceType: record.dataSource as 'CAMERA' | 'VIDEO' | 'IMAGE',
      timestamp: record.timestamp,
      deviceId: record.deviceId,
      model: model,
      imageUri: record.originalImageUri,
      renderedUri: record.renderedImageUri,
      boxes: boxes,
      labelCheck: labelCheck
    }
  }

  private async saveCurrentVideoFrameDetection(): Promise<void> {
    if (!this.currentTempFileUri || this.detections.length === 0) {
      this.statusText = '无检测结果可保存';
      return;
    }

    try {
      this.statusText = '正在保存检测结果...';

      const originalImageUri: string = this.currentTempFileUri;
      const renderedImageUri: string = this.currentTempFileUri;

      const detectionParams: DetectionParam = new DetectionParam(
        this.getCurrentModelFileName(),
        this.getCurrentModelInputHeight(),
        this.getCurrentModelInputWidth(),
        this.getCurrentModelConfThreshold(),
        10,
        0.45
      );

      const simpleResults: SimpleDetectionResult[] = [];
      for (let i = 0; i < this.detections.length; i++) {
        const det = this.detections[i];
        simpleResults.push(new SimpleDetectionResult(
          det.x,
          det.y,
          det.w,
          det.h,
          det.class,
          det.conf
        ));
      }

      let labelPosition: string = '--';
      let labelPositionOk: boolean | null = null;
      let labelOffsetXRatio: number | null = null;
      let labelOffsetYRatio: number | null = null;

      try {
        const checkResult = checkLabelPosition(null, null);
        labelPosition = checkResult.message;
        labelPositionOk = checkResult.ok;
        if (checkResult.detail) {
          labelOffsetXRatio = checkResult.detail.xOffsetRatio;
          labelOffsetYRatio = checkResult.detail.yOffsetRatio;
        }
      } catch (_) {}

      const id: string = `record_${Date.now()}_${Math.random().toString(36).substr(2, 9)}`;
      const deviceId: string = `video_device_${this.index}`;

      const record: DetectionRecord = new DetectionRecord(
        id,
        Date.now(),
        deviceId,
        originalImageUri,
        renderedImageUri,
        detectionParams,
        simpleResults,
        labelPosition,
        labelPositionOk,
        labelOffsetXRatio,
        labelOffsetYRatio,
        'VIDEO'
      );
      const storage = DetectionRecordStorage.getInstance();
      storage.setContext(this.getAbilityContext());
      await storage.saveRecord(record);

      try {
        const payload: DetectionIngestPayload = this.buildIngestPayloadFromRecord(record);
        await QualityDataHub.getInstance().ingestDetectionResult(payload);
        console.log('[LocalVideoView] 数据已推送到数据中心');
      } catch (hubError) {
        console.error('[LocalVideoView] 推送数据到数据中心失败:', hubError);
      }

      this.statusText = `✅ 检测结果已保存 (${simpleResults.length} 个目标)`;
      console.log(`[LocalVideoView] 检测结果保存成功: ${id}, 目标数: ${simpleResults.length}`);
    } catch (error) {
      const errText = JSON.stringify(error);
      this.statusText = `保存失败: ${errText}`;
      console.error(`[LocalVideoView] 保存检测结果失败: ${errText}`);
    }
  }

  build() {
    Stack() {
      Video({
        src: this.videoUri,
        controller: this.controller
      })
        .width('100%')
        .height('100%')
        .autoPlay(true)
        .controls(false)
        .loop(true)
        .objectFit(ImageFit.Contain)
        // .onPrepared(() => {
        //   this.statusText = this.enableDetect
        //     ? `本地视频已就绪: ${this.videoName} / ${this.getCurrentModelDisplayName()}`
        //     : `本地视频已就绪: ${this.videoName}`;
        // })
        .onStart(() => {
          if (!this.enableDetect) {
            // this.statusText = `实时流已连接: ${this.videoName}`;
          }
        })
        .onError(() => {
          this.statusText = '实时流连接失败';
        });

      // FIXME: 画框有问题，先去掉
      // ForEach(this.detections, (det: VideoDetectionResult) => {
      //   Rect()
      //     .position({
      //       x: `${(det.x / this.previewImageWidth) * 100}%`,
      //       y: `${(det.y / this.previewImageHeight) * 100}%`
      //     })
      //     .width(`${(det.w / this.previewImageWidth) * 100}%`)
      //     .height(`${(det.h / this.previewImageHeight) * 100}%`)
      //     .fill(Color.Transparent)
      //     .stroke(MorandiGreenTheme.danger)
      //     .strokeWidth(3);
      // });

      Text(this.statusText)
        .fontSize(12)
        .fontColor(MorandiGreenTheme.white)
        .backgroundColor('rgba(0,0,0,0.5)')
        .padding({ left: 8, right: 8, top: 4, bottom: 4 })
        .borderRadius(6)
        .position({ x: 8, y: 8 });
    }
    .width('100%')
    .height('100%');
  }
}

@Component
struct DetectionResultItem {
  @Prop index: number = 0
  @Prop title: string = ''
  @ObjectLink info: WindowDetectionInfo

  private labelsNameMap: Record<number, string> = {
    0: '家电外包装纸盒',
    1: '能效标签完整外框',
    2: '标签破损缺陷',
    3: '标签污渍缺陷',
    4: '标签褶皱缺陷',
    5: '能效等级核心区域'
  }


  build() {
    Column({ space: 8 }) {
      Row() {
        Text(this.title)
          .fontColor(MorandiGreenTheme.brandPrimary)
          .fontSize(14)
          .fontWeight(FontWeight.Medium)

        Blank()

        Text(this.info.statusText ? this.info.statusText : '等待检测')
          .fontColor(this.info.detections.length > 0 ? MorandiGreenTheme.success : MorandiGreenTheme.textSecondary)
          .fontSize(12)
      }
      .width('100%')

      if (this.info.detections.length > 0) {
        Divider()
          .color(MorandiGreenTheme.divider)
          .strokeWidth(1)
          .margin({ top: 2, bottom: 2 })

        ForEach(this.info.detections, (det: VideoDetectionResult, detIndex: number) => {
          Row() {
            Text(this.labelsNameMap[det.class] || `目标${detIndex + 1}`)
              .fontColor(MorandiGreenTheme.brandPrimary)
              .fontSize(13)

            Blank()

            Text(`${(det.conf * 100).toFixed(1)}%`)
              .fontColor(MorandiGreenTheme.danger)
              .fontSize(13)
              .fontWeight(FontWeight.Bold)
          }
          .width('100%')
        })
      } else {
        Text('暂无检测目标')
          .fontColor(MorandiGreenTheme.textMuted)
          .fontSize(12)
          .width('100%')
      }
    }
    .width('100%')
    .padding(10)
    .backgroundColor(MorandiGreenTheme.bgLayer3)
    .borderRadius(10)
  }
}

@Component
export struct RealTimeMonitoringCamera {

  @Link @Watch('onCurrentLayoutChanged') currentLayout: number
  @Link onlineCount: number
  @Link @Watch('onClearSignalChanged') clearSignal: number

  @State gridCells: GridCell[] = [];
  @State devices: Device[] = [];
  @State logList: string[] = [];
  @State currentModelId: DetectionModelId = DetectionModelId.YOLOV8N_FP16
  @State detectionInfos: WindowDetectionInfo[] = [];

  private previewProfilesMap: Map<string, Array<camera.Profile>> = new Map();
  private cameraManagerForProfiles: camera.CameraManager | undefined = undefined;
  private logScroller: Scroller = new Scroller();

  @State windowDetectionInfos: WindowDetectionInfo[] = [];
  @State labelsNameMap: string[] = [
    '家电外包装纸盒',
    '能效标签完整外框',
    '标签破损缺陷',
    '标签污渍缺陷',
    '标签褶皱缺陷',
    '能效等级核心区域'
  ]

  private ensureDetectionInfos(): void {
    const infos: WindowDetectionInfo[] = []

    for (let i = 0; i < this.currentLayout; i++) {
      if (i < this.windowDetectionInfos.length) {
        infos.push(this.windowDetectionInfos[i])
      } else {
        infos.push(new WindowDetectionInfo())
      }
    }

    this.windowDetectionInfos = infos
  }

  private getAbilityContext(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  aboutToAppear() {
    this.syncGridCellsByLayout();
    this.ensureDetectionInfos();
    this.initPage();
  }

  private readonly modelOptions: DetectionModelId[] = [
    DetectionModelId.YOLOV8N,
    DetectionModelId.YOLOV8N_FP16,
    DetectionModelId.YOLOV8N_INT8,
    DetectionModelId.YOLO26NC1,
    DetectionModelId.YOLO26NC1_FP16,
    DetectionModelId.YOLO26NC1_INT8,
    DetectionModelId.YOLO26NC1C2,
    DetectionModelId.YOLO26NC1C2_FP16,
    DetectionModelId.YOLO26NC1C2_INT8,
    DetectionModelId.YOLO26SC1C2C3,
    DetectionModelId.YOLO26SC1C2C3_FP16,
    DetectionModelId.YOLO26SC1C2C3_INT8
  ]


  private getCurrentModelConfig() {
    return getDetectionModelConfig(this.currentModelId)
  }

  private getCurrentModelDisplayName(): string {
    return this.getCurrentModelConfig().displayName
  }

  private getCurrentModelSelectIndex(): number {
    for (let i = 0; i < this.modelOptions.length; i++) {
      if (this.modelOptions[i] === this.currentModelId) {
        return i
      }
    }
    return 0
  }

  private onModelSelect(index: number): void {
    if (index < 0 || index >= this.modelOptions.length) {
      return
    }

    this.currentModelId = this.modelOptions[index]
    this.addLog(`已切换到 ${this.getCurrentModelDisplayName()} 模型`)
  }

  private async initPage(): Promise<void> {
    this.addLog('系统初始化完成，准备接入本地摄像头。');

    const granted = await this.requestCameraPermission();
    if (!granted) {
      this.addLog('❌ 摄像头权限申请失败，无法使用摄像头功能');
      return;
    }

    this.addLog('✅ 摄像头权限申请成功');
    await this.loadLocalCameraDevices();
    this.addLog('请从下拉框选择具体输入源开始实时检测');
  }

  private createEmptyCell(enableDetect: boolean = false): GridCell {
    return {
      deviceId: null,
      sourceType: 'camera',
      videoUri: '',
      videoName: '',
      detectEnabled: enableDetect,
      selectedProfileKey: ''
    } as GridCell;
  }

  private onClearSignalChanged(): void {
    let newCells: GridCell[] = [];
    this.ensureDetectionInfos();
    for (let i = 0; i < this.detectionInfos.length; i++) {
      this.detectionInfos[i].detections = [];
      this.detectionInfos[i].statusText = '';
    }

    for (let i = 0; i < this.currentLayout; i++) {
      newCells.push(this.createEmptyCell(i === 0));
    }

    this.gridCells = newCells;
    this.ensureDetectionInfos();

    for (let i = 0; i < this.windowDetectionInfos.length; i++) {
      this.windowDetectionInfos[i].detections = []
      this.windowDetectionInfos[i].statusText = ''
    }

    this.addLog('已清空所有窗口');
  }

  private async requestCameraPermission(): Promise<boolean> {
    try {
      const atManager = abilityAccessCtrl.createAtManager();
      const result = await atManager.requestPermissionsFromUser(
        this.getAbilityContext(),
        ['ohos.permission.CAMERA']
      );

      if (!result || !result.authResults || result.authResults.length === 0) {
        return false;
      }

      for (let i = 0; i < result.authResults.length; i++) {
        if (result.authResults[i] !== abilityAccessCtrl.GrantStatus.PERMISSION_GRANTED) {
          return false;
        }
      }

      return true;
    } catch (error) {
      const err = error as BusinessError;
      this.addLog(`权限申请异常: ${err.code} ${err.message}`);
      return false;
    }
  }

  private changeLayout(layout: number): void {
    this.currentLayout = layout;

    let newCells: GridCell[] = [];
    this.ensureDetectionInfos();
    for (let i = 0; i < layout; i++) {
      if (i < this.gridCells.length) {
        newCells.push({
          deviceId: this.gridCells[i].deviceId,
          sourceType: this.gridCells[i].sourceType,
          videoUri: this.gridCells[i].videoUri,
          videoName: this.gridCells[i].videoName,
          detectEnabled: this.gridCells[i].detectEnabled,
          selectedProfileKey: this.gridCells[i].selectedProfileKey
        } as GridCell);
      } else {
        newCells.push(this.createEmptyCell(i === 0 && !this.gridCells.some((c: GridCell) => c.detectEnabled)));
      }
    }

    if (!newCells.some((c: GridCell) => c.detectEnabled) && newCells.length > 0) {
      newCells[0].detectEnabled = true;
    }

    this.gridCells = newCells;
    this.ensureDetectionInfos();
    this.addLog(`切换布局: ${layout === 1 ? '单画面' : layout === 4 ? '四画面' : '九画面'}`);
  }

  private syncGridCellsByLayout(): void {
    const oldCells: GridCell[] = this.gridCells.slice();
    let newCells: GridCell[] = [];
    this.ensureDetectionInfos();

    for (let i = 0; i < this.currentLayout; i++) {
      if (i < oldCells.length) {
        newCells.push({
          deviceId: oldCells[i].deviceId,
          sourceType: oldCells[i].sourceType,
          videoUri: oldCells[i].videoUri,
          videoName: oldCells[i].videoName,
          detectEnabled: oldCells[i].detectEnabled,
          selectedProfileKey: oldCells[i].selectedProfileKey
        } as GridCell);
      } else {
        newCells.push(this.createEmptyCell(false));
      }
    }

    if (!newCells.some((cell: GridCell) => cell.detectEnabled) && newCells.length > 0) {
      newCells[0].detectEnabled = true;
    }

    this.gridCells = newCells;
    this.ensureDetectionInfos();
  }

  private onCurrentLayoutChanged(): void {
    this.syncGridCellsByLayout();
    this.addLog(`切换布局: ${this.currentLayout === 1 ? '单画面' : this.currentLayout === 4 ? '四画面' : '九画面'}`);
  }

  private setDetectWindow(index: number): void {
    let newCells: GridCell[] = this.gridCells.map((cell: GridCell, i: number) => {
      return {
        deviceId: cell.deviceId,
        sourceType: cell.sourceType,
        videoUri: cell.videoUri,
        videoName: cell.videoName,
        detectEnabled: i === index,
        selectedProfileKey: cell.selectedProfileKey
      } as GridCell;
    });

    this.gridCells = newCells;
    this.addLog(`已将窗口 ${index + 1} 设置为检测窗口`);
  }

  private getDeviceName(id: string | null): string {
    if (!id) {
      return '未知输入源';
    }

    if (id.startsWith('video:')) {
      return '实时检测';
    }

    const dev = this.devices.find((d: Device) => d.id === id);
    return dev ? dev.name : '未知输入源';
  }

  private getCameraPositionName(position: camera.CameraPosition): string {
    switch (position) {
      case camera.CameraPosition.CAMERA_POSITION_FRONT:
        return '前置';
      case camera.CameraPosition.CAMERA_POSITION_BACK:
        return '后置';
      case camera.CameraPosition.CAMERA_POSITION_UNSPECIFIED:
        return '未指定';
      default:
        return `其他(${position})`;
    }
  }

  private isUsbCameraDevice(cam: camera.CameraDevice): boolean {
    const connText: string = String(cam.connectionType ?? '').toLowerCase();
    const idText: string = String(cam.cameraId ?? '').toLowerCase();

    if (connText.includes('usb')) {
      return true;
    }
    if (idText.includes('usb') || idText.includes('external')) {
      return true;
    }
    return false;
  }

  private async loadLocalCameraDevices(): Promise<void> {
    try {
      const context = this.getAbilityContext();
      const cameraManager = camera.getCameraManager(context);
      const cameras = cameraManager.getSupportedCameras();

      let localCameraDevices: Device[] = [];

      if (cameras && cameras.length > 0) {
        localCameraDevices = cameras.map((cam: camera.CameraDevice, index: number) => {
          const isUsb = this.isUsbCameraDevice(cam);
          const name = `${isUsb ? 'UVC USB摄像头' : '本地摄像头'} ${index + 1} (${this.getCameraPositionName(cam.cameraPosition)})`;

          this.addLog(
            `[${index}] id=${cam.cameraId}, position=${cam.cameraPosition}, connectionType=${cam.connectionType}, cameraType=${cam.cameraType}`
          );

          return {
            id: `local:${cam.cameraId}`,
            name: name,
            sourceType: 'camera',
            cameraId: cam.cameraId,
            videoUri: ''
          } as Device;
        });
      }

      const pseudoVideoDevice: Device = {
        id: 'video:picker',
        name: '实时检测',
        sourceType: 'videoPicker',
        cameraId: '',
        videoUri: ''
      };

      this.devices = [...localCameraDevices, pseudoVideoDevice];
      this.onlineCount = localCameraDevices.length;
      this.addLog(`已加载 ${localCameraDevices.length} 个本地摄像头，附加 1 个本地视频入口`);
    } catch (error) {
      this.devices = [{
        id: 'video:picker',
        name: '实时检测',
        sourceType: 'videoPicker',
        cameraId: '',
        videoUri: ''
      } as Device];
      this.onlineCount = 0;
      this.addLog(`枚举本地摄像头失败: ${JSON.stringify(error)}`);
    }
  }

  // private async pickLocalVideo(): Promise<PickedVideo | null> {
  //   try {
  //     const documentPicker = new picker.DocumentViewPicker(this.getAbilityContext());
  //     const uris = await documentPicker.select();
  //
  //     if (!uris || uris.length === 0) {
  //       this.addLog('未选择视频文件');
  //       return null;
  //     }
  //
  //     const uri = uris[0];
  //     let fileName = '本地视频';
  //
  //     const lastSlash = uri.lastIndexOf('/');
  //     if (lastSlash >= 0 && lastSlash < uri.length - 1) {
  //       fileName = uri.substring(lastSlash + 1);
  //     }
  //
  //     this.addLog(`模拟监控通道接入成功: ${uri}`);
  //     return {
  //       uri: uri,
  //       name: fileName
  //     } as PickedVideo;
  //   } catch (error) {
  //     this.addLog(`选择本地视频失败: ${JSON.stringify(error)}`);
  //     return null;
  //   }
  // }

  private async pickLocalVideo(): Promise<PickedVideo | null> {
    try {
      const photoPicker = new photoAccessHelper.PhotoViewPicker()
      const options = new photoAccessHelper.PhotoSelectOptions()

      options.MIMEType = photoAccessHelper.PhotoViewMIMETypes.VIDEO_TYPE
      options.maxSelectNumber = 1

      const result = await photoPicker.select(options)
      const uris: Array<string> = result.photoUris

      if (!uris || uris.length === 0) {
        this.addLog('未选择视频文件')
        return null
      }

      const uri = uris[0]
      let fileName = '本地视频'

      const lastSlash = uri.lastIndexOf('/')
      if (lastSlash >= 0 && lastSlash < uri.length - 1) {
        fileName = uri.substring(lastSlash + 1)
      }

      this.addLog(`模拟监控通道接入成功: ${uri}`)
      return {
        uri: uri,
        name: fileName
      } as PickedVideo
    } catch (error) {
      this.addLog(`打开相册选择视频失败: ${JSON.stringify(error)}`)
      return null
    }
  }

  private getCameraIdFromDeviceId(deviceId: string | null): string {
    if (!deviceId) {
      return '';
    }
    if (deviceId.startsWith('local:')) {
      return deviceId.substring(6);
    }
    return '';
  }

  private async loadProfilesForCamera(cameraId: string): Promise<void> {
    try {
      const context = this.getAbilityContext();
      if (!this.cameraManagerForProfiles) {
        this.cameraManagerForProfiles = camera.getCameraManager(context);
      }

      const cameras = this.cameraManagerForProfiles.getSupportedCameras();
      const cam = cameras.find((item: camera.CameraDevice) => item.cameraId === cameraId);
      if (!cam) {
        this.previewProfilesMap.set(cameraId, []);
        return;
      }

      const capability = this.cameraManagerForProfiles.getSupportedOutputCapability(
        cam,
        camera.SceneMode.NORMAL_PHOTO
      );

      const profiles = capability.previewProfiles ? capability.previewProfiles : [];
      this.previewProfilesMap.set(cameraId, profiles);
    } catch (_) {
      this.previewProfilesMap.set(cameraId, []);
    }
  }

  private getProfileKey(profile: camera.Profile): string {
    return `${profile.size.width}x${profile.size.height}`;
  }

  private getProfileOptions(deviceId: string | null): SelectOption[] {
    const cameraId = this.getCameraIdFromDeviceId(deviceId);
    if (!cameraId) {
      return [];
    }

    const profiles = this.previewProfilesMap.get(cameraId);
    if (!profiles || profiles.length === 0) {
      return [];
    }

    const options: SelectOption[] = [];
    for (let i = 0; i < profiles.length; i++) {
      options.push({
        value: this.getProfileKey(profiles[i])
      } as SelectOption);
    }
    return options;
  }

  private ensureCellProfileSelected(index: number): void {
    const cell = this.gridCells[index];
    const cameraId = this.getCameraIdFromDeviceId(cell.deviceId);
    if (!cameraId) {
      return;
    }

    const profiles = this.previewProfilesMap.get(cameraId);
    if (!profiles || profiles.length === 0) {
      return;
    }

    const currentKey = cell.selectedProfileKey;
    const exists = profiles.some((profile: camera.Profile) => this.getProfileKey(profile) === currentKey);
    if (exists) {
      return;
    }

    const prefer640 = profiles.find((profile: camera.Profile) => {
      return profile.size.width === 640 && profile.size.height === 640;
    });

    const firstProfile = prefer640 ? prefer640 : profiles[0];

    const newCells = this.gridCells.slice();
    newCells[index] = {
      deviceId: newCells[index].deviceId,
      sourceType: newCells[index].sourceType,
      videoUri: newCells[index].videoUri,
      videoName: newCells[index].videoName,
      detectEnabled: newCells[index].detectEnabled,
      selectedProfileKey: this.getProfileKey(firstProfile)
    } as GridCell;
    this.gridCells = newCells;
  }

  private handleSelectProfile(index: number, selIndex: number): void {
    const cell = this.gridCells[index];
    const options = this.getProfileOptions(cell.deviceId);
    if (selIndex < 0 || selIndex >= options.length) {
      return;
    }

    const newCells = this.gridCells.slice();
    newCells[index] = {
      deviceId: newCells[index].deviceId,
      sourceType: newCells[index].sourceType,
      videoUri: newCells[index].videoUri,
      videoName: newCells[index].videoName,
      detectEnabled: newCells[index].detectEnabled,
      selectedProfileKey: options[selIndex].value
    } as GridCell;
    this.gridCells = newCells;

    this.addLog(`窗口 ${index + 1} 分辨率切换为 ${options[selIndex].value}`);
  }

  private getSelectableDevices(index: number): Device[] {
    return this.devices.filter((dev: Device) => {
      if (dev.sourceType === 'videoPicker') {
        return true;
      }

      for (let i = 0; i < this.gridCells.length; i++) {
        if (i !== index && this.gridCells[i].deviceId === dev.id) {
          return false;
        }
      }
      return true;
    });
  }

  private getSelectableOptions(index: number): SelectOption[] {
    return this.getSelectableDevices(index).map((dev: Device) => {
      return { value: dev.name } as SelectOption;
    });
  }

  private async handleSelectDevice(index: number, selIndex: number): Promise<void> {
    const available = this.getSelectableDevices(index);
    if (selIndex < 0 || selIndex >= available.length) {
      return;
    }

    const dev = available[selIndex];

    if (dev.sourceType === 'videoPicker') {
      const picked = await this.pickLocalVideo();
      if (!picked) {
        return;
      }

      const newCells = this.gridCells.slice();
      newCells[index] = {
        deviceId: `video:${index}`,
        sourceType: 'videoFile',
        videoUri: picked.uri,
        videoName: picked.name,
        detectEnabled: newCells[index].detectEnabled,
        selectedProfileKey: 'video'
      } as GridCell;
      this.gridCells = newCells;

      this.addLog(`✅ 窗口 ${index + 1} 接入模拟监控通道`);
      return;
    }

    await this.loadProfilesForCamera(dev.cameraId);

    const profiles = this.previewProfilesMap.get(dev.cameraId);
    let defaultProfileKey = '';
    if (profiles && profiles.length > 0) {
      const prefer640 = profiles.find((profile: camera.Profile) => {
        return profile.size.width === 640 && profile.size.height === 640;
      });
      defaultProfileKey = this.getProfileKey(prefer640 ? prefer640 : profiles[0]);
    }

    const newCells = this.gridCells.slice();
    newCells[index] = {
      deviceId: dev.id,
      sourceType: 'camera',
      videoUri: '',
      videoName: '',
      detectEnabled: newCells[index].detectEnabled,
      selectedProfileKey: defaultProfileKey
    } as GridCell;
    this.gridCells = newCells;

    this.ensureCellProfileSelected(index);
    this.addLog(`✅ 窗口 ${index + 1} 接入摄像头: ${dev.name}`);
  }

  private addLog(msg: string): void {
    const time = new Date().toLocaleTimeString();
    this.logList.push(`[${time}] ${msg}`);
    this.logList = [...this.logList];

    setTimeout(() => {
      this.logScroller.scrollTo({ xOffset: 0, yOffset: 99999, animation: true });
    }, 50);
  }

  @Builder
  buildTopBar(): void {
    Row() {
      Row({ space: 8 }) {
        Button('单画面')
          .onClick(() => this.changeLayout(1))
          .type(ButtonType.Capsule)
          .backgroundColor(this.currentLayout === 1 ? MorandiGreenTheme.brandPrimaryDeep : MorandiGreenTheme.surfaceTag)
          .fontColor(this.currentLayout === 1 ? MorandiGreenTheme.white : MorandiGreenTheme.textSecondary)
          .height(32)
          .fontSize(14);

        Button('四画面')
          .onClick(() => this.changeLayout(4))
          .type(ButtonType.Capsule)
          .backgroundColor(this.currentLayout === 4 ? MorandiGreenTheme.brandPrimaryDeep : MorandiGreenTheme.surfaceTag)
          .fontColor(this.currentLayout === 4 ? MorandiGreenTheme.white : MorandiGreenTheme.textSecondary)
          .height(32)
          .fontSize(14);

        Button('九画面')
          .onClick(() => this.changeLayout(9))
          .type(ButtonType.Capsule)
          .backgroundColor(this.currentLayout === 9 ? MorandiGreenTheme.brandPrimaryDeep : MorandiGreenTheme.surfaceTag)
          .fontColor(this.currentLayout === 9 ? MorandiGreenTheme.white : MorandiGreenTheme.textSecondary)
          .height(32)
          .fontSize(14);
      }

      Blank();

      Row({ space: 16 }) {
        Row({ space: 4 }) {
          Circle({ width: 8, height: 8 }).fill(MorandiGreenTheme.success);
          Text(`${this.onlineCount} 摄像头在线`)
            .fontColor(MorandiGreenTheme.success)
            .fontSize(14)
            .fontWeight(FontWeight.Bold);
        }
        .padding({ left: 12, right: 12, top: 6, bottom: 6 })
        .backgroundColor(MorandiGreenTheme.bgHighlight)
        .borderRadius(16);

        Button('清空窗口')
          .backgroundColor(MorandiGreenTheme.danger)
          .type(ButtonType.Capsule)
          .height(32)
          .fontSize(14)
          .onClick(() => {
            let newCells: GridCell[] = [];
            for (let i = 0; i < this.gridCells.length; i++) {
              newCells.push(this.createEmptyCell(i === 0));
            }
            this.gridCells = newCells;
            this.addLog('已清空所有窗口');
          });
      }
    }
    .width('100%')
    .padding(12)
    .backgroundColor(MorandiGreenTheme.white)
    .borderRadius(12)
    .shadow({ radius: 8, color: 'rgba(0,0,0,0.05)', offsetY: 2 });
  }

  @Builder
  buildGridCell(cell: GridCell, index: number): void {
    Stack() {
      if (cell.deviceId) {
        if (cell.sourceType === 'videoFile') {
          LocalCameraView({
            index: index,
            selectedCameraId: this.getCameraIdFromDeviceId(cell.deviceId),
            enableDetect: cell.detectEnabled,
            selectedProfileKey: cell.selectedProfileKey,
            currentModelId: this.currentModelId,
            detectInfo: this.windowDetectionInfos[index]
          });

          LocalVideoView({
            index: index,
            videoUri: cell.videoUri,
            videoName: cell.videoName,
            enableDetect: cell.detectEnabled,
            currentModelId: this.currentModelId,
            detectInfo: this.windowDetectionInfos[index]
          });
        }

        Column({ space: 8 }) {
          Row() {
            Row({ space: 4 }) {
              Circle({ width: 6, height: 6 }).fill(cell.detectEnabled ? MorandiGreenTheme.success : MorandiGreenTheme.brandPrimaryDeep);
              Text(this.getDeviceName(cell.deviceId))
                .fontColor(MorandiGreenTheme.white)
                .fontSize(12);
            }
            .backgroundColor('rgba(0,0,0,0.6)')
            .padding({ left: 8, right: 8, top: 4, bottom: 4 })
            .borderRadius(4);

            Blank();

            Row({ space: 8 }) {
              Text(cell.detectEnabled ? '检测中' : '设为检测')
                .fontColor(cell.detectEnabled ? MorandiGreenTheme.success : MorandiGreenTheme.warning)
                .fontSize(12)
                .backgroundColor('rgba(0,0,0,0.6)')
                .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                .borderRadius(4)
                .onClick(() => {
                  if (!cell.detectEnabled) {
                    this.setDetectWindow(index);
                  }
                });

              Text('关闭')
                .fontColor(MorandiGreenTheme.danger)
                .fontSize(12)
                .backgroundColor('rgba(0,0,0,0.6)')
                .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                .borderRadius(4)
                .onClick(() => {
                  const newCells = this.gridCells.slice();
                  newCells[index] = this.createEmptyCell(false);
                  this.gridCells = newCells;
                  this.addLog(`关闭窗口 ${index + 1} 视频流`);
                });
            }
          }
          .width('100%');

          if (cell.sourceType === 'camera') {
            Row() {
              Select(this.getProfileOptions(cell.deviceId))
                .value(cell.selectedProfileKey ? cell.selectedProfileKey : '选择分辨率')
                .font({ size: 12 })
                .fontColor(MorandiGreenTheme.white)
                .selectedOptionFont({ size: 12 })
                .optionFont({ size: 12 })
                .backgroundColor(MorandiGreenTheme.brandPrimaryDeep)
                .onSelect((selIndex: number) => {
                  this.handleSelectProfile(index, selIndex);
                });
            }
            .width('100%');
          }

          Blank();
        }
        .width('100%')
        .height('100%')
        .padding(8);
      } else {
        Column({ space: 16 }) {
          Image($r('app.media.noImage'))
            .width(48)
            .height(48)
            .fillColor(MorandiGreenTheme.textMuted)
            .opacity(0.5);

          Text('无信号输入')
            .fontColor(MorandiGreenTheme.textMuted)
            .fontSize(14);

          Select(this.getSelectableOptions(index))
            .value('选择输入源')
            .font({ size: 14 })
            .fontColor(MorandiGreenTheme.textSecondary)
            .selectedOptionFont({ size: 14 })
            .optionFont({ size: 14 })
            .onSelect((selIndex: number) => {
              this.handleSelectDevice(index, selIndex);
            })
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor(MorandiGreenTheme.bgLayer3);
      }
    }
    .width('100%')
    .height('100%')
    .clip(true)
    .borderRadius(8)
    .borderWidth(1)
    .borderColor(MorandiGreenTheme.surfaceCardBorder);
  }

  @Builder
  buildGridArea(): void {
    Grid() {
      ForEach(this.gridCells, (cell: GridCell, index: number) => {
        GridItem() {
          this.buildGridCell(cell, index);
        }
      });
    }
    .columnsTemplate(this.currentLayout === 1 ? '1fr' : this.currentLayout === 4 ? '1fr 1fr' : '1fr 1fr 1fr')
    .rowsTemplate(this.currentLayout === 1 ? '1fr' : this.currentLayout === 4 ? '1fr 1fr' : '1fr 1fr 1fr')
    .columnsGap(8)
    .rowsGap(8)
    .width('100%')
    .height('100%')
    .padding(8)
    .backgroundColor(MorandiGreenTheme.bgLayer2)
    .borderRadius(12)
    .shadow({ radius: 8, color: 'rgba(0,0,0,0.1)', offsetY: 4 });
  }

  @Builder buildPTZControl(): void {
    Column({ space: 12 }) {
      Text('云台控制')
        .fontColor(MorandiGreenTheme.brandPrimary)
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .width('100%')

      Grid() {
        GridItem() {
          Button('↖').type(ButtonType.Normal).borderRadius(8).width('100%').backgroundColor(MorandiGreenTheme.surfaceTag).fontColor(MorandiGreenTheme.textSecondary)
            .onClick(() => this.addLog('云台：左上'))
        }
        GridItem() {
          Button('↑').type(ButtonType.Normal).borderRadius(8).width('100%').backgroundColor(MorandiGreenTheme.divider).fontColor(MorandiGreenTheme.brandPrimary)
            .onClick(() => this.addLog('云台：上'))
        }
        GridItem() {
          Button('↗').type(ButtonType.Normal).borderRadius(8).width('100%').backgroundColor(MorandiGreenTheme.surfaceTag).fontColor(MorandiGreenTheme.textSecondary)
            .onClick(() => this.addLog('云台：右上'))
        }
        GridItem() {
          Button('←').type(ButtonType.Normal).borderRadius(8).width('100%').backgroundColor(MorandiGreenTheme.divider).fontColor(MorandiGreenTheme.brandPrimary)
            .onClick(() => this.addLog('云台：左'))
        }
        GridItem() {
          Button('复位').type(ButtonType.Normal).borderRadius(8).width('100%').backgroundColor(MorandiGreenTheme.brandPrimaryDeep).fontColor(MorandiGreenTheme.white)
            .onClick(() => this.addLog('云台：复位'))
        }
        GridItem() {
          Button('→').type(ButtonType.Normal).borderRadius(8).width('100%').backgroundColor(MorandiGreenTheme.divider).fontColor(MorandiGreenTheme.brandPrimary)
            .onClick(() => this.addLog('云台：右'))
        }
        GridItem() {
          Button('↙').type(ButtonType.Normal).borderRadius(8).width('100%').backgroundColor(MorandiGreenTheme.surfaceTag).fontColor(MorandiGreenTheme.textSecondary)
            .onClick(() => this.addLog('云台：左下'))
        }
        GridItem() {
          Button('↓').type(ButtonType.Normal).borderRadius(8).width('100%').backgroundColor(MorandiGreenTheme.divider).fontColor(MorandiGreenTheme.brandPrimary)
            .onClick(() => this.addLog('云台：下'))
        }
        GridItem() {
          Button('↘').type(ButtonType.Normal).borderRadius(8).width('100%').backgroundColor(MorandiGreenTheme.surfaceTag).fontColor(MorandiGreenTheme.textSecondary)
            .onClick(() => this.addLog('云台：右下'))
        }
      }
      .columnsTemplate('1fr 1fr 1fr')
      .rowsTemplate('1fr 1fr 1fr')
      .columnsGap(8)
      .rowsGap(8)
      .height(140)
      .width('100%')

      Row({ space: 8 }) {
        Button('放大')
          .layoutWeight(1)
          .type(ButtonType.Capsule)
          .backgroundColor(MorandiGreenTheme.surfaceTag)
          .fontColor(MorandiGreenTheme.brandPrimary)
          .onClick(() => this.addLog('云台：放大'))
        Button('缩小')
          .layoutWeight(1)
          .type(ButtonType.Capsule)
          .backgroundColor(MorandiGreenTheme.surfaceTag)
          .fontColor(MorandiGreenTheme.brandPrimary)
          .onClick(() => this.addLog('云台：缩小'))
      }
      .width('100%')
    }
    .padding(16)
    .backgroundColor(MorandiGreenTheme.white)
    .borderRadius(12)
    .shadow({ radius: 8, color: 'rgba(0,0,0,0.05)', offsetY: 2 })
  }

  @Builder
  buildDetectionInfo(): void {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        Text('检测模型')
          .fontColor(MorandiGreenTheme.textSecondary)
          .fontSize(13)

        Blank()

        this.buildModelDropdown()
      }
      .width('100%')

      Text('实时检测说明')
        .fontColor(MorandiGreenTheme.brandPrimary)
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .width('100%')
        .margin({ bottom: 4 });

      Row() {
        Text('检测模式:').fontColor(MorandiGreenTheme.textSecondary).fontSize(14);
        Blank();
        Text('多通道实时检测').fontColor(MorandiGreenTheme.brandPrimaryDeep).fontSize(14).fontWeight(FontWeight.Bold);
      }
      .width('100%');

      Row() {
        Text('当前布局:').fontColor(MorandiGreenTheme.textSecondary).fontSize(14);
        Blank();
        Text(this.currentLayout === 1 ? '单画面' : this.currentLayout === 4 ? '四画面' : '九画面')
          .fontColor(MorandiGreenTheme.success)
          .fontSize(14)
          .fontWeight(FontWeight.Medium);
      }
      .width('100%');

      Row() {
        Text('摄像头数量:').fontColor(MorandiGreenTheme.textSecondary).fontSize(14);
        Blank();
        Text(`${this.onlineCount}`).fontColor(MorandiGreenTheme.brandPrimary).fontSize(14).fontWeight(FontWeight.Medium);
      }
      .width('100%');

      Text('提示：同一个真实摄像头不会重复分配到多个窗口。')
        .fontColor(MorandiGreenTheme.textSecondary)
        .fontSize(13)
        .width('100%')
        .margin({ top: 8 });
    }
    .padding(16)
    .backgroundColor(MorandiGreenTheme.white)
    .borderRadius(12)
    .shadow({ radius: 8, color: 'rgba(0,0,0,0.05)', offsetY: 2 });
  }

  @Builder
  buildResultCard(): void {
    Column({ space: 12 }) {
      Text('检测结果')
        .fontColor(MorandiGreenTheme.brandPrimary)
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .width('100%')

      if (this.gridCells.length === 0) {
        Text('暂无检测结果')
          .fontColor(MorandiGreenTheme.textMuted)
          .fontSize(13)
          .width('100%')
      } else {
        Scroll() {
          Column({ space: 10 }) {
            ForEach(this.gridCells, (cell: GridCell, index: number) => {
              if (cell.deviceId && index < this.windowDetectionInfos.length) {
                DetectionResultItem({
                  index: index,
                  title: `窗口 ${index + 1}`,
                  info: this.windowDetectionInfos[index]
                })
              }
            })
          }
          .width('100%')
        }
        .height(220)
        .scrollBar(BarState.Off)
      }
    }
    .padding(16)
    .backgroundColor(MorandiGreenTheme.white)
    .borderRadius(12)
    .shadow({ radius: 8, color: 'rgba(0,0,0,0.05)', offsetY: 2 })
  }

  @Builder
  buildLogCard(): void {
    Column() {
      Text('控制台日志')
        .fontColor(MorandiGreenTheme.brandPrimary)
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .width('100%')
        .margin({ bottom: 12 });

      Scroll(this.logScroller) {
        Column() {
          ForEach(this.logList, (item: string) => {
            Text(item)
              .fontSize(12)
              .fontColor(MorandiGreenTheme.textSecondary)
              .width('100%')
              .textAlign(TextAlign.Start)
              .margin({ bottom: 8 });
          });
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start);
      }
      .height(220);
    }
    .padding(16)
    .backgroundColor(MorandiGreenTheme.white)
    .borderRadius(12)
    .shadow({ radius: 8, color: 'rgba(0,0,0,0.05)', offsetY: 2 });
  }

  @Builder
  buildModelDropdown(): void {
    Select([
      { value: 'YOLOv8 NC1' },
      { value: 'YOLOv8 NC1 FP16' },
      { value: 'YOLOv8 NC1 INT8' },
      { value: 'YOLO26 NC1' },
      { value: 'YOLO26 NC1 FP16' },
      { value: 'YOLO26 NC1 INT8' },
      { value: 'YOLO26 NC1C2' },
      { value: 'YOLO26 NC1C2 FP16' },
      { value: 'YOLO26 NC1C2 INT8' },
      { value: 'YOLO26 SC1C2C3' },
      { value: 'YOLO26 SC1C2C3 FP16' },
      { value: 'YOLO26 SC1C2C3 INT8' }
    ])
      .selected(this.getCurrentModelSelectIndex())
      .value(this.getCurrentModelDisplayName())
      .height(36)
      .width(180)
      .selectedOptionFont({ size: 13 })
      .optionFont({ size: 13 })
      .onSelect((index: number) => {
        this.onModelSelect(index)
      })
  }

  build() {
    Row({ space: 12 }) {
      Column() {
        this.buildGridArea();
      }
      .layoutWeight(7)
      .height('100%');

      Column() {
        Scroll() {
          Column({ space: 12 }) {
            this.buildPTZControl()
            this.buildDetectionInfo();
            this.buildResultCard();
            this.buildLogCard();
          }
          .width('100%')
          .padding({ bottom: 20 });
        }
        .width('100%')
        .height('100%')
        .scrollBar(BarState.Off);
      }
      .layoutWeight(3)
      .height('100%');
    }
    .width('100%')
    .layoutWeight(1);
  }
}
