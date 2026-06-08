import { abilityAccessCtrl, common } from '@kit.AbilityKit';
import { camera } from '@kit.CameraKit';
import { image } from '@kit.ImageKit';
import { fileIo } from '@kit.CoreFileKit';
import { BusinessError } from '@ohos.base';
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


let GLOBAL_DETECT_BUSY: boolean = false;

interface Device {
  id: string;
  name: string;
  cameraId: string;
}

interface GridCell {
  deviceId: string | null;
  detectEnabled: boolean;
  selectedProfileKey: string;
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
@Component
export struct LocalCameraView {
  @Prop index: number = 0;

  @Watch('onSelectedCameraIdChanged')
  @Prop selectedCameraId: string = '';

  @Watch('onEnableDetectChanged')
  @Prop enableDetect: boolean = false;

  @Watch('onSelectedProfileKeyChanged')
  @Prop selectedProfileKey: string = '';

  @Prop currentModelId: DetectionModelId = DetectionModelId.YOLOV8N_FP16;

  @State detections: VideoDetectionResult[] = [];
  @State statusText: string = '等待启动';
  @State previewImageWidth: number = 640;
  @State previewImageHeight: number = 640;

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
          this.statusText = `等待检测: ${selectedCamera.cameraId} / ${this.getCurrentModelDisplayName()} / ${previewProfile.size.width}x${previewProfile.size.height}`;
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

        this.detections = frameDetections;
        this.statusText = `检测完成: ${this.getCurrentModelDisplayName()} / ${frameDetections.length} 个目标`;
      } catch (error) {
        const errText = JSON.stringify(error);
        this.statusText = `检测异常: ${errText}`;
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

      ForEach(this.detections, (det: VideoDetectionResult) => {
        Rect()
          .position({
            x: `${(det.x / this.previewImageWidth) * 100}%`,
            y: `${(det.y / this.previewImageHeight) * 100}%`
          })
          .width(`${(det.w / this.previewImageWidth) * 100}%`)
          .height(`${(det.h / this.previewImageHeight) * 100}%`)
          .fill(Color.Transparent)
          .stroke('#EF4444')
          .strokeWidth(3);
      });

      Text(this.statusText)
        .fontSize(12)
        .fontColor('#FFFFFF')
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
export struct RealTimeMonitoringCamera {

  @Link @Watch('onCurrentLayoutChanged') currentLayout: number
  @Link onlineCount: number
  @Link @Watch('onClearSignalChanged') clearSignal: number

  @State gridCells: GridCell[] = [];
  @State devices: Device[] = [];
  @State logList: string[] = [];
  @State currentModelId: DetectionModelId = DetectionModelId.YOLOV8N_FP16

  private previewProfilesMap: Map<string, Array<camera.Profile>> = new Map();
  private cameraManagerForProfiles: camera.CameraManager | undefined = undefined;
  private logScroller: Scroller = new Scroller();

  private getAbilityContext(): common.UIAbilityContext {
    return this.getUIContext().getHostContext() as common.UIAbilityContext;
  }

  aboutToAppear() {
    this.syncGridCellsByLayout();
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
    DetectionModelId.YOLO26NC1C2_INT8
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
    this.addLog('请从下拉框选择具体摄像头开始实时检测');
  }

  private onClearSignalChanged(): void {
    let newCells: GridCell[] = [];

    for (let i = 0; i < this.currentLayout; i++) {
      newCells.push({
        deviceId: null,
        detectEnabled: i === 0,
        selectedProfileKey: ''
      } as GridCell);
    }

    this.gridCells = newCells;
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
    for (let i = 0; i < layout; i++) {
      if (i < this.gridCells.length) {
        newCells.push({
          deviceId: this.gridCells[i].deviceId,
          detectEnabled: this.gridCells[i].detectEnabled
        } as GridCell);
      } else {
        newCells.push({
          deviceId: null,
          detectEnabled: i === 0 && !this.gridCells.some((c: GridCell) => c.detectEnabled)
        } as GridCell);
      }
    }

    if (!newCells.some((c: GridCell) => c.detectEnabled) && newCells.length > 0) {
      newCells[0].detectEnabled = true;
    }

    this.gridCells = newCells;
    this.addLog(`切换布局: ${layout === 1 ? '单画面' : layout === 4 ? '四画面' : '九画面'}`);
  }

  private syncGridCellsByLayout(): void {
    const oldCells: GridCell[] = this.gridCells.slice();
    let newCells: GridCell[] = [];

    for (let i = 0; i < this.currentLayout; i++) {
      if (i < oldCells.length) {
        newCells.push({
          deviceId: oldCells[i].deviceId,
          detectEnabled: oldCells[i].detectEnabled,
          selectedProfileKey: oldCells[i].selectedProfileKey ?? ''
        } as GridCell);
      } else {
        newCells.push({
          deviceId: null,
          detectEnabled: false,
          selectedProfileKey: ''
        } as GridCell);
      }
    }

    if (!newCells.some((cell: GridCell) => cell.detectEnabled) && newCells.length > 0) {
      newCells[0].detectEnabled = true;
    }

    this.gridCells = newCells;
  }

  private onCurrentLayoutChanged(): void {
    this.syncGridCellsByLayout();
    this.addLog(`切换布局: ${this.currentLayout === 1 ? '单画面' : this.currentLayout === 4 ? '四画面' : '九画面'}`);
  }

  private setDetectWindow(index: number): void {
    let newCells: GridCell[] = this.gridCells.map((cell: GridCell, i: number) => {
      return {
        deviceId: cell.deviceId,
        detectEnabled: i === index,
        selectedProfileKey: cell.selectedProfileKey
      } as GridCell;
    });

    this.gridCells = newCells;
    this.addLog(`已将窗口 ${index + 1} 设置为检测窗口`);
  }

  private getDeviceName(id: string | null): string {
    if (!id) {
      return '未知摄像头';
    }

    const dev = this.devices.find((d: Device) => d.id === id);
    return dev ? dev.name : '未知摄像头';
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

      if (!cameras || cameras.length === 0) {
        this.devices = [];
        this.onlineCount = 0;
        this.addLog('未枚举到本地摄像头');
        return;
      }

      const localCameraDevices: Device[] = cameras.map((cam: camera.CameraDevice, index: number) => {
        const isUsb = this.isUsbCameraDevice(cam);
        const name = `${isUsb ? 'UVC USB摄像头' : '本地摄像头'} ${index + 1} (${this.getCameraPositionName(cam.cameraPosition)})`;

        this.addLog(
          `[${index}] id=${cam.cameraId}, position=${cam.cameraPosition}, connectionType=${cam.connectionType}, cameraType=${cam.cameraType}`
        );
        return {
          id: `local:${cam.cameraId}`,
          name: name,
          cameraId: cam.cameraId
        } as Device;
      });

      this.devices = localCameraDevices;
      this.onlineCount = localCameraDevices.length;
      this.addLog(`已加载 ${localCameraDevices.length} 个本地摄像头`);
    } catch (error) {
      this.devices = [];
      this.onlineCount = 0;
      this.addLog(`枚举本地摄像头失败: ${JSON.stringify(error)}`);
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
      detectEnabled: newCells[index].detectEnabled,
      selectedProfileKey: options[selIndex].value
    } as GridCell;
    this.gridCells = newCells;

    this.addLog(`窗口 ${index + 1} 分辨率切换为 ${options[selIndex].value}`);
  }

  private getSelectableDevices(index: number): Device[] {
    return this.devices.filter((dev: Device) => {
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
      detectEnabled: newCells[index].detectEnabled,
      selectedProfileKey: defaultProfileKey
    } as GridCell;
    this.gridCells = newCells;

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
          .backgroundColor(this.currentLayout === 1 ? '#1677FF' : '#F3F4F6')
          .fontColor(this.currentLayout === 1 ? '#FFFFFF' : '#4B5563')
          .height(32)
          .fontSize(14);

        Button('四画面')
          .onClick(() => this.changeLayout(4))
          .type(ButtonType.Capsule)
          .backgroundColor(this.currentLayout === 4 ? '#1677FF' : '#F3F4F6')
          .fontColor(this.currentLayout === 4 ? '#FFFFFF' : '#4B5563')
          .height(32)
          .fontSize(14);

        Button('九画面')
          .onClick(() => this.changeLayout(9))
          .type(ButtonType.Capsule)
          .backgroundColor(this.currentLayout === 9 ? '#1677FF' : '#F3F4F6')
          .fontColor(this.currentLayout === 9 ? '#FFFFFF' : '#4B5563')
          .height(32)
          .fontSize(14);
      }

      Blank();

      Row({ space: 16 }) {
        Row({ space: 4 }) {
          Circle({ width: 8, height: 8 }).fill('#10B981');
          Text(`${this.devices.length} 在线`)
            .fontColor('#10B981')
            .fontSize(14)
            .fontWeight(FontWeight.Bold);
        }
        .padding({ left: 12, right: 12, top: 6, bottom: 6 })
        .backgroundColor('rgba(16, 185, 129, 0.1)')
        .borderRadius(16);

        Button('清空窗口')
          .backgroundColor('#EF4444')
          .type(ButtonType.Capsule)
          .height(32)
          .fontSize(14)
          .onClick(() => {
            let newCells: GridCell[] = [];
            for (let i = 0; i < this.gridCells.length; i++) {
              newCells.push({
                deviceId: null,
                detectEnabled: i === 0
              } as GridCell);
            }
            this.gridCells = newCells;
            this.addLog('已清空所有窗口');
          });
      }
    }
    .width('100%')
    .padding(12)
    .backgroundColor('#FFFFFF')
    .borderRadius(12)
    .shadow({ radius: 8, color: 'rgba(0,0,0,0.05)', offsetY: 2 });
  }

  @Builder
  buildGridCell(cell: GridCell, index: number): void {
    Stack() {
      if (cell.deviceId) {
        LocalCameraView({
          index: index,
          selectedCameraId: this.getCameraIdFromDeviceId(cell.deviceId),
          enableDetect: cell.detectEnabled,
          selectedProfileKey: cell.selectedProfileKey,
          currentModelId: this.currentModelId
        });

        Column({ space: 8 }) {
          Row() {
            Row({ space: 4 }) {
              Circle({ width: 6, height: 6 }).fill(cell.detectEnabled ? '#10B981' : '#3B82F6');
              Text(this.getDeviceName(cell.deviceId))
                .fontColor('#FFFFFF')
                .fontSize(12);
            }
            .backgroundColor('rgba(0,0,0,0.6)')
            .padding({ left: 8, right: 8, top: 4, bottom: 4 })
            .borderRadius(4);

            Blank();

            Row({ space: 8 }) {
              Text(cell.detectEnabled ? '检测中' : '设为检测')
                .fontColor(cell.detectEnabled ? '#10B981' : '#F59E0B')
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
                .fontColor('#EF4444')
                .fontSize(12)
                .backgroundColor('rgba(0,0,0,0.6)')
                .padding({ left: 8, right: 8, top: 4, bottom: 4 })
                .borderRadius(4)
                .onClick(() => {
                  const newCells = this.gridCells.slice();
                  newCells[index] = {
                    deviceId: null,
                    detectEnabled: false,
                    selectedProfileKey: ''
                  } as GridCell;
                  this.gridCells = newCells;
                  this.addLog(`关闭窗口 ${index + 1} 视频流`);
                });
            }
          }
          .width('100%');

          Row() {
            Select(this.getProfileOptions(cell.deviceId))
              .value(cell.selectedProfileKey ? cell.selectedProfileKey : '选择分辨率')
              .font({ size: 12 })
              .fontColor('#FFFFFF')
              .selectedOptionFont({ size: 12 })
              .optionFont({ size: 12 })
              .backgroundColor('#374151')
              .onSelect((selIndex: number) => {
                this.handleSelectProfile(index, selIndex);
              });
          }
          .width('100%');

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
            .fillColor('#9CA3AF')
            .opacity(0.5);

          Text('无信号输入')
            .fontColor('#9CA3AF')
            .fontSize(14);

          Select(this.getSelectableOptions(index))
            .value('选择摄像头')
            .font({ size: 14 })
            .fontColor('#4B5563')
            .selectedOptionFont({ size: 14 })
            .optionFont({ size: 14 })
            .onSelect((selIndex: number) => {
              this.handleSelectDevice(index, selIndex);
            })
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
        .backgroundColor('#18181B');
      }
    }
    .width('100%')
    .height('100%')
    .clip(true)
    .borderRadius(8)
    .borderWidth(1)
    .borderColor('#27272A');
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
    .backgroundColor('#0A0A0C')
    .borderRadius(12)
    .shadow({ radius: 8, color: 'rgba(0,0,0,0.1)', offsetY: 4 });
  }

  @Builder buildPTZControl(): void {
    Column({ space: 12 }) {
      Text('云台控制')
        .fontColor('#1F2937')
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .width('100%')

      Grid() {
        GridItem() {
          Button('↖').type(ButtonType.Normal).borderRadius(8).width('100%').backgroundColor('#F3F4F6').fontColor('#4B5563')
            .onClick(() => this.addLog('云台：左上'))
        }
        GridItem() {
          Button('↑').type(ButtonType.Normal).borderRadius(8).width('100%').backgroundColor('#E5E7EB').fontColor('#1F2937')
            .onClick(() => this.addLog('云台：上'))
        }
        GridItem() {
          Button('↗').type(ButtonType.Normal).borderRadius(8).width('100%').backgroundColor('#F3F4F6').fontColor('#4B5563')
            .onClick(() => this.addLog('云台：右上'))
        }
        GridItem() {
          Button('←').type(ButtonType.Normal).borderRadius(8).width('100%').backgroundColor('#E5E7EB').fontColor('#1F2937')
            .onClick(() => this.addLog('云台：左'))
        }
        GridItem() {
          Button('复位').type(ButtonType.Normal).borderRadius(8).width('100%').backgroundColor('#1677FF').fontColor('#FFFFFF')
            .onClick(() => this.addLog('云台：复位'))
        }
        GridItem() {
          Button('→').type(ButtonType.Normal).borderRadius(8).width('100%').backgroundColor('#E5E7EB').fontColor('#1F2937')
            .onClick(() => this.addLog('云台：右'))
        }
        GridItem() {
          Button('↙').type(ButtonType.Normal).borderRadius(8).width('100%').backgroundColor('#F3F4F6').fontColor('#4B5563')
            .onClick(() => this.addLog('云台：左下'))
        }
        GridItem() {
          Button('↓').type(ButtonType.Normal).borderRadius(8).width('100%').backgroundColor('#E5E7EB').fontColor('#1F2937')
            .onClick(() => this.addLog('云台：下'))
        }
        GridItem() {
          Button('↘').type(ButtonType.Normal).borderRadius(8).width('100%').backgroundColor('#F3F4F6').fontColor('#4B5563')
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
          .backgroundColor('#F3F4F6')
          .fontColor('#1F2937')
          .onClick(() => this.addLog('云台：放大'))
        Button('缩小')
          .layoutWeight(1)
          .type(ButtonType.Capsule)
          .backgroundColor('#F3F4F6')
          .fontColor('#1F2937')
          .onClick(() => this.addLog('云台：缩小'))
      }
      .width('100%')
    }
    .padding(16)
    .backgroundColor('#FFFFFF')
    .borderRadius(12)
    .shadow({ radius: 8, color: 'rgba(0,0,0,0.05)', offsetY: 2 })
  }

  @Builder
  buildDetectionInfo(): void {
    Column({ space: 10 }) {
      Row({ space: 8 }) {
        Text('检测模型')
          .fontColor('#6B7280')
          .fontSize(13)

        Blank()

        this.buildModelDropdown()
      }
      .width('100%')

      Text('实时检测说明')
        .fontColor('#1F2937')
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .width('100%')
        .margin({ bottom: 4 });

      Row() {
        Text('检测模式:').fontColor('#6B7280').fontSize(14);
        Blank();
        Text('本地摄像头实时检测').fontColor('#1677FF').fontSize(14).fontWeight(FontWeight.Bold);
      }
      .width('100%');

      Row() {
        Text('当前布局:').fontColor('#6B7280').fontSize(14);
        Blank();
        Text(this.currentLayout === 1 ? '单画面' : this.currentLayout === 4 ? '四画面' : '九画面')
          .fontColor('#10B981')
          .fontSize(14)
          .fontWeight(FontWeight.Medium);
      }
      .width('100%');

      Row() {
        Text('摄像头数量:').fontColor('#6B7280').fontSize(14);
        Blank();
        Text(`${this.devices.length}`).fontColor('#1F2937').fontSize(14).fontWeight(FontWeight.Medium);
      }
      .width('100%');

      Text('提示：同一个摄像头不会重复分配到多个窗口。')
        .fontColor('#6B7280')
        .fontSize(13)
        .width('100%')
        .margin({ top: 8 });
    }
    .padding(16)
    .backgroundColor('#FFFFFF')
    .borderRadius(12)
    .shadow({ radius: 8, color: 'rgba(0,0,0,0.05)', offsetY: 2 });
  }

  @Builder
  buildLogCard(): void {
    Column() {
      Text('控制台日志')
        .fontColor('#1F2937')
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .width('100%')
        .margin({ bottom: 12 });

      Scroll(this.logScroller) {
        Column() {
          ForEach(this.logList, (item: string) => {
            Text(item)
              .fontSize(12)
              .fontColor('#4B5563')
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
    .backgroundColor('#FFFFFF')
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
      { value: 'YOLO26 NC1C2 INT8' }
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

