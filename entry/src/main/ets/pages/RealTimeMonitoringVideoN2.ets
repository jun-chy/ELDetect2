import { common } from '@kit.AbilityKit';
import { image } from '@kit.ImageKit';
import { picker, fileIo } from '@kit.CoreFileKit';
import { media } from '@kit.MediaKit';
import { BusinessError } from '@kit.BasicServicesKit';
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

interface VideoDetectionResult {
  x: number
  y: number
  w: number
  h: number
  class: number
  conf: number
}

interface CropRect {
  x: number
  y: number
  width: number
  height: number
}

interface SavedFrameInfo {
  width: number
  height: number
}

interface FullFrameDetectResult {
  detections: VideoDetectionResult[]
  frameWidth: number
  frameHeight: number
  framePath: string
}

interface CropSize {
  width: number
  height: number
}

interface CropOptions {
  x: number
  y: number
  size: CropSize
}

@Component
export struct RealTimeMonitoringVideo  {
  @State localVideoUri: string = ''
  @State videoDetections: VideoDetectionResult[] = []
  @State videoAspectRatio: number = 16 / 9
  @State latestFrameUri: string = ''
  @State leftAreaWidth: number = 0
  @State leftAreaHeight: number = 0
  @State logList: string[] = []
  @State currentVideoTime: number = 0
  @State currentModelId: DetectionModelId = DetectionModelId.YOLOV8N_FP16

  @Link isVideoDetecting: boolean
  @Link hasVideoLoaded: boolean

  private isModelWarmupReady: boolean = false

  @State labelsNameMap: string[] = [
    '家电外包装纸盒',
    '能效标签完整外框',
    '标签破损缺陷',
    '标签污渍缺陷',
    '标签褶皱缺陷',
    '能效等级核心区域'
  ]

  private videoController: VideoController = new VideoController()
  private videoTimerId: number = -1
  private avImageGenerator: media.AVImageGenerator | undefined = undefined
  private isProcessingFrame: boolean = false
  private logScroller: Scroller = new Scroller()

  @State previewImageWidth: number = 640
  @State previewImageHeight: number = 640
  @State detectPhaseText: string = '待机'

  private coarseTimerId: number = -1
  private burstTimerId: number = -1

  private lastTrackCenterX: number = -1
  private lastTrackTimeMs: number = -1
  private predictedHitTimeMs: number = -1
  private nextCoarseAllowedTimeMs: number = 0

  private pendingBurstTimesMs: number[] = []
  private previewFileToggle: boolean = false

  private readonly COARSE_INTERVAL_MS: number = 450
  private readonly BURST_POLL_INTERVAL_MS: number = 25
  private readonly BURST_OFFSETS_MS: number[] = [-70, 0, 70]
  private readonly PREDICT_MAX_LEAD_MS: number = 1500
  private readonly CENTER_TOLERANCE_PX: number = 80
  private readonly REDETECT_COOLDOWN_MS: number = 500

  aboutToAppear() {
    this.hasVideoLoaded = !!this.localVideoUri
    this.addLog('视频检测页面初始化完成')
    this.addLog('请先选择本地视频，再点击开始检测')
  }

  async aboutToDisappear() {
    this.stopLocalVideoDetection(false)

    if (this.avImageGenerator) {
      try {
        await this.avImageGenerator.release()
      } catch (_) {
      }
      this.avImageGenerator = undefined
    }

    this.deleteTempFrame(this.latestFrameUri)
    this.latestFrameUri = ''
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

  private isUsingYolo26(): boolean {
    return this.currentModelId === DetectionModelId.YOLO26NC1 ||
      this.currentModelId === DetectionModelId.YOLO26NC1_FP16 ||
      this.currentModelId === DetectionModelId.YOLO26NC1_INT8 ||
      this.currentModelId === DetectionModelId.YOLO26NC1C2 ||
      this.currentModelId === DetectionModelId.YOLO26NC1C2_FP16 ||
      this.currentModelId === DetectionModelId.YOLO26NC1C2_INT8
  }

  private getCurrentModelConfig() {
    return getDetectionModelConfig(this.currentModelId)
  }

  private getCurrentModelDisplayName(): string {
    return this.getCurrentModelConfig().displayName
  }

  private getCurrentModelFileName(): string {
    return this.getCurrentModelConfig().modelFileName
  }

  private getCurrentModelInputWidth(): number {
    return this.getCurrentModelConfig().inputWidth
  }

  private getCurrentModelInputHeight(): number {
    return this.getCurrentModelConfig().inputHeight
  }

  private getCurrentModelConfThreshold(): number {
    return this.getCurrentModelConfig().confThreshold
  }

  private getCurrentModelSelectIndex(): number {
    for (let i: number = 0; i < this.modelOptions.length; i++) {
      if (this.modelOptions[i] === this.currentModelId) {
        return i
      }
    }
    return 0
  }

  private onModelSelect(index: number): void {
    if (this.isVideoDetecting) {
      this.addLog('请先停止检测，再切换模型')
      return
    }

    if (index < 0 || index >= this.modelOptions.length) {
      return
    }

    this.currentModelId = this.modelOptions[index]
    this.addLog(`已切换到 ${this.getCurrentModelDisplayName()} 模型（复用常驻缓存）`)
  }


  addLog(msg: string) {
    const time = new Date().toLocaleTimeString()
    this.logList.push(`[${time}] ${msg}`)
    this.logList = [...this.logList]

    setTimeout(() => {
      this.logScroller.scrollTo({ xOffset: 0, yOffset: 99999, animation: true })
    }, 50)
  }

  private deleteTempFrame(fileUri: string) {
    if (!fileUri) {
      return
    }

    try {
      const realPath = fileUri.startsWith('file://') ? fileUri.replace('file://', '') : fileUri
      fileIo.unlinkSync(realPath)
    } catch (_) {
    }
  }

  private clearAllDetectTimers(): void {
    clearInterval(this.videoTimerId)
    clearInterval(this.coarseTimerId)
    clearInterval(this.burstTimerId)
    this.videoTimerId = -1
    this.coarseTimerId = -1
    this.burstTimerId = -1
  }

  private nextPreviewFilePath(context: common.UIAbilityContext, isRoi: boolean): string {
    this.previewFileToggle = !this.previewFileToggle
    const suffix = this.previewFileToggle ? 'a' : 'b'
    if (isRoi) {
      return `${context.cacheDir}/video_roi_${suffix}.jpg`
    }
    return `${context.cacheDir}/video_full_${suffix}.jpg`
  }

  private updateLatestFrame(framePath: string, width: number, height: number): void {
    const oldFrameUri: string = this.latestFrameUri
    this.latestFrameUri = 'file://' + framePath
    this.previewImageWidth = width > 0 ? width : 640
    this.previewImageHeight = height > 0 ? height : 640
    this.videoAspectRatio = this.previewImageWidth / this.previewImageHeight

    if (oldFrameUri && oldFrameUri !== this.latestFrameUri) {
      this.deleteTempFrame(oldFrameUri)
    }
  }

  private getBoxCenterX(det: VideoDetectionResult): number {
    return det.x + det.w / 2
  }

  private getBoxCenterY(det: VideoDetectionResult): number {
    return det.y + det.h / 2
  }

  private pickTrackingTarget(detections: VideoDetectionResult[]): VideoDetectionResult | null {
    let class0Best: VideoDetectionResult | null = null
    let class1Best: VideoDetectionResult | null = null
    let fallback: VideoDetectionResult | null = null

    for (let i: number = 0; i < detections.length; i++) {
      const det = detections[i]

      if (!fallback || det.conf > fallback.conf) {
        fallback = det
      }

      if (det.class === 0) {
        if (!class0Best || det.conf > class0Best.conf) {
          class0Best = det
        }
      } else if (det.class === 1) {
        if (!class1Best || det.conf > class1Best.conf) {
          class1Best = det
        }
      }
    }

    if (class0Best) {
      return class0Best
    }
    if (class1Best) {
      return class1Best
    }
    return fallback
  }

  private getTargetCropRect(
    det: VideoDetectionResult,
    frameWidth: number,
    frameHeight: number
  ): CropRect {
    const cropSize: number = 640
    const targetCx: number = this.getBoxCenterX(det)
    const targetCy: number = this.getBoxCenterY(det)

    const realCropWidth: number = Math.min(cropSize, frameWidth)
    const realCropHeight: number = Math.min(cropSize, frameHeight)

    let cropX: number = Math.round(targetCx - realCropWidth / 2)
    let cropY: number = Math.round(targetCy - realCropHeight / 2)

    if (cropX < 0) {
      cropX = 0
    }
    if (cropY < 0) {
      cropY = 0
    }
    if (cropX + realCropWidth > frameWidth) {
      cropX = frameWidth - realCropWidth
    }
    if (cropY + realCropHeight > frameHeight) {
      cropY = frameHeight - realCropHeight
    }

    if (cropX < 0) {
      cropX = 0
    }
    if (cropY < 0) {
      cropY = 0
    }

    const rect: CropRect = {
      x: cropX,
      y: cropY,
      width: realCropWidth,
      height: realCropHeight
    }
    return rect
  }

  private async fetchFramePixelMapAt(timeSec: number): Promise<image.PixelMap | null> {
    if (!this.avImageGenerator) {
      return null
    }

    const timeUs: number = timeSec * 1000000
    const queryOption = media.AVImageQueryOptions.AV_IMAGE_QUERY_CLOSEST_SYNC
    const pixelMap = await this.avImageGenerator.fetchFrameByTime(timeUs, queryOption, {})
    if (!pixelMap) {
      return null
    }
    return pixelMap
  }

  private async savePixelMapToFile(pixelMap: image.PixelMap, filePath: string): Promise<SavedFrameInfo> {
    const imgInfo = await pixelMap.getImageInfo()

    const imagePacker = image.createImagePacker()
    const packOpts: image.PackingOption = {
      format: 'image/jpeg',
      quality: 90
    }

    const buffer = await new Promise<ArrayBuffer>((resolve, reject) => {
      imagePacker.packing(pixelMap, packOpts, (err: BusinessError, data: ArrayBuffer) => {
        if (err) {
          reject(err)
        } else {
          resolve(data)
        }
      })
    })

    const file = fileIo.openSync(
      filePath,
      fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC
    )
    fileIo.writeSync(file.fd, buffer)
    fileIo.closeSync(file)

    const result: SavedFrameInfo = {
      width: imgInfo.size.width,
      height: imgInfo.size.height
    }
    return result
  }

  private async detectByImageUri(
    imageUri: string,
    modelName: string,
    modelInputHeight: number,
    modelInputWidth: number,
    confThreshold: number,
    maxResults: number
  ): Promise<VideoDetectionResult[]> {
    const startMs: number = new Date().getTime()
    let frameDetections: VideoDetectionResult[] = []

    try {
      if (this.isUsingYolo26()) {
        const detectOptions: Yolo26DetectOneImageOptions = {
          uri: imageUri,
          modelId: this.currentModelId,
          modelName: modelName,
          modelInputHeight: modelInputHeight,
          modelInputWidth: modelInputWidth,
          confThreshold: confThreshold,
          maxResults: maxResults
        }

        const results: Yolo26DetectionResult[] = await detectYolo26OneImage(detectOptions)
        const mapped: VideoDetectionResult[] = []
        for (let i: number = 0; i < results.length; i++) {
          const item: Yolo26DetectionResult = results[i]
          mapped.push({
            x: item.x,
            y: item.y,
            w: item.w,
            h: item.h,
            class: item.class,
            conf: item.conf
          })
        }
        frameDetections = mapped
      } else {
        const detectOptions: Yolov8DetectOneImageOptions = {
          uri: imageUri,
          modelName: modelName,
          modelInputHeight: modelInputHeight,
          modelInputWidth: modelInputWidth,
          confThreshold: confThreshold,
          maxResults: maxResults
        }

        const results: Yolov8DetectionResult[] = await detectYolov8OneImage(detectOptions)
        const mapped: VideoDetectionResult[] = []
        for (let i: number = 0; i < results.length; i++) {
          const item: Yolov8DetectionResult = results[i]
          mapped.push({
            x: item.x,
            y: item.y,
            w: item.w,
            h: item.h,
            class: item.class,
            conf: item.conf
          })
        }
        frameDetections = mapped
      }

      const endMs: number = new Date().getTime()
      this.addLog(`模型检测耗时：${endMs - startMs} ms，结果数=${frameDetections.length}`)
    } catch (err) {
      const endMs: number = new Date().getTime()
      const errText: string = JSON.stringify(err)
      this.addLog(`模型检测失败，耗时：${endMs - startMs} ms，错误：${errText}`)
      throw new Error(`detectByImageUri failed: ${errText}`)
    }

    return frameDetections
  }

  private async runFullFrameDetectAt(timeSec: number, updatePreview: boolean): Promise<FullFrameDetectResult | null> {
    const context = getContext(this) as common.UIAbilityContext
    const modelName: string = this.getCurrentModelFileName()
    const modelInputHeight: number = this.getCurrentModelInputHeight()
    const modelInputWidth: number = this.getCurrentModelInputWidth()
    const confThreshold: number = this.getCurrentModelConfThreshold()
    const maxResults: number = 10

    const pixelMap = await this.fetchFramePixelMapAt(timeSec)
    if (!pixelMap) {
      return null
    }

    const fullFramePath: string = this.nextPreviewFilePath(context, false)
    const saveResult: SavedFrameInfo = await this.savePixelMapToFile(pixelMap, fullFramePath)
    const detections: VideoDetectionResult[] = await this.detectByImageUri(
      fullFramePath,
      modelName,
      modelInputHeight,
      modelInputWidth,
      confThreshold,
      maxResults
    )

    if (updatePreview) {
      this.updateLatestFrame(fullFramePath, saveResult.width, saveResult.height)
    }

    const result: FullFrameDetectResult = {
      detections: detections,
      frameWidth: saveResult.width,
      frameHeight: saveResult.height,
      framePath: fullFramePath
    }
    return result
  }

  private async runRoiDetectAt(timeSec: number, target: VideoDetectionResult, frameWidth: number, frameHeight: number): Promise<boolean> {
    const context = getContext(this) as common.UIAbilityContext
    const modelName: string = this.getCurrentModelFileName()
    const modelInputHeight: number = this.getCurrentModelInputHeight()
    const modelInputWidth: number = this.getCurrentModelInputWidth()
    const confThreshold: number = this.getCurrentModelConfThreshold()
    const maxResults: number = 10

    const pixelMap = await this.fetchFramePixelMapAt(timeSec)
    if (!pixelMap) {
      return false
    }

    const cropRect: CropRect = this.getTargetCropRect(target, frameWidth, frameHeight)

    const cropSize: CropSize = {
      width: cropRect.width,
      height: cropRect.height
    }

    const cropOptions: CropOptions = {
      x: cropRect.x,
      y: cropRect.y,
      size: cropSize
    }

    pixelMap.cropSync(cropOptions)

    const roiPath: string = this.nextPreviewFilePath(context, true)
    const saveResult = await this.savePixelMapToFile(pixelMap, roiPath)

    const roiDetections = await this.detectByImageUri(
      roiPath,
      modelName,
      modelInputHeight,
      modelInputWidth,
      confThreshold,
      maxResults
    )

    this.videoDetections = roiDetections
    this.updateLatestFrame(roiPath, saveResult.width, saveResult.height)
    this.detectPhaseText = 'ROI检测'
    this.addLog(`ROI检测完成：${roiDetections.length} 个目标，时间 ${timeSec.toFixed(3)}s`)

    return true
  }

  private startCoarseDetectLoop(): void {
    clearInterval(this.coarseTimerId)

    this.coarseTimerId = setInterval(async () => {
      if (!this.isVideoDetecting || this.isProcessingFrame) {
        return
      }

      const nowMs: number = this.currentVideoTime * 1000
      if (nowMs < this.nextCoarseAllowedTimeMs) {
        return
      }

      this.isProcessingFrame = true
      try {
        this.detectPhaseText = '粗检中'

        const fullResult = await this.runFullFrameDetectAt(this.currentVideoTime, true)
        if (!fullResult) {
          return
        }

        this.videoDetections = fullResult.detections

        if (fullResult.detections.length === 0) {
          this.lastTrackCenterX = -1
          this.lastTrackTimeMs = -1
          return
        }

        const target = this.pickTrackingTarget(fullResult.detections)
        if (!target) {
          return
        }

        const centerX: number = this.getBoxCenterX(target)
        const frameCenterX: number = fullResult.frameWidth / 2
        const distanceToCenter: number = Math.abs(centerX - frameCenterX)

        if (distanceToCenter <= this.CENTER_TOLERANCE_PX) {
          this.addLog(`粗检已命中中心附近，直接进入ROI检测，时间 ${this.currentVideoTime.toFixed(3)}s`)
          await this.runRoiDetectAt(this.currentVideoTime, target, fullResult.frameWidth, fullResult.frameHeight)
          this.nextCoarseAllowedTimeMs = nowMs + this.REDETECT_COOLDOWN_MS
          this.lastTrackCenterX = -1
          this.lastTrackTimeMs = -1
          return
        }

        if (this.lastTrackCenterX >= 0 && this.lastTrackTimeMs >= 0 && nowMs > this.lastTrackTimeMs) {
          const deltaX: number = centerX - this.lastTrackCenterX
          const deltaT: number = nowMs - this.lastTrackTimeMs
          const vx: number = deltaX / deltaT

          if (Math.abs(vx) > 0.03) {
            const predictHitMs: number = nowMs + (frameCenterX - centerX) / vx

            if (predictHitMs > nowMs + 40 && predictHitMs < nowMs + this.PREDICT_MAX_LEAD_MS) {
              this.predictedHitTimeMs = predictHitMs
              this.addLog(`预测目标将在 ${(predictHitMs / 1000).toFixed(3)}s 到达中心`)
              this.startBurstDetectLoop()
              return
            }
          }
        }

        this.lastTrackCenterX = centerX
        this.lastTrackTimeMs = nowMs
      } catch (e) {
        this.addLog(`粗检异常: ${JSON.stringify(e)}`)
      } finally {
        this.isProcessingFrame = false
      }
    }, this.COARSE_INTERVAL_MS)
  }

  private startBurstDetectLoop(): void {
    clearInterval(this.coarseTimerId)
    clearInterval(this.burstTimerId)

    const burstTimes: number[] = []
    for (let i: number = 0; i < this.BURST_OFFSETS_MS.length; i++) {
      burstTimes.push(this.predictedHitTimeMs + this.BURST_OFFSETS_MS[i])
    }
    this.pendingBurstTimesMs = burstTimes
    this.detectPhaseText = '突发检测'

    this.burstTimerId = setInterval(async () => {
      if (!this.isVideoDetecting || this.isProcessingFrame) {
        return
      }

      if (this.pendingBurstTimesMs.length === 0) {
        clearInterval(this.burstTimerId)
        this.burstTimerId = -1
        this.detectPhaseText = '粗检中'
        this.startCoarseDetectLoop()
        return
      }

      const nowMs: number = this.currentVideoTime * 1000
      const targetMs: number = this.pendingBurstTimesMs[0]

      if (nowMs + 10 < targetMs) {
        return
      }

      this.isProcessingFrame = true
      try {
        const fullResult = await this.runFullFrameDetectAt(targetMs / 1000, true)
        if (!fullResult || fullResult.detections.length === 0) {
          this.addLog(`突发点 ${(targetMs / 1000).toFixed(3)}s 未检测到目标`)
          this.pendingBurstTimesMs = this.pendingBurstTimesMs.slice(1)
          return
        }

        const target = this.pickTrackingTarget(fullResult.detections)
        if (!target) {
          this.pendingBurstTimesMs = this.pendingBurstTimesMs.slice(1)
          return
        }

        const centerX: number = this.getBoxCenterX(target)
        const frameCenterX: number = fullResult.frameWidth / 2
        const distanceToCenter: number = Math.abs(centerX - frameCenterX)

        if (distanceToCenter <= this.CENTER_TOLERANCE_PX * 1.5) {
          this.addLog(`命中预测窗口，开始ROI检测，时间 ${(targetMs / 1000).toFixed(3)}s`)
          await this.runRoiDetectAt(targetMs / 1000, target, fullResult.frameWidth, fullResult.frameHeight)

          this.nextCoarseAllowedTimeMs = targetMs + this.REDETECT_COOLDOWN_MS
          this.lastTrackCenterX = -1
          this.lastTrackTimeMs = -1
          this.pendingBurstTimesMs = []

          clearInterval(this.burstTimerId)
          this.burstTimerId = -1
          this.detectPhaseText = '粗检中'
          this.startCoarseDetectLoop()
          return
        }

        this.addLog(`突发点 ${(targetMs / 1000).toFixed(3)}s 目标仍未进入中心`)
        this.pendingBurstTimesMs = this.pendingBurstTimesMs.slice(1)
      } catch (e) {
        this.addLog(`突发检测异常: ${JSON.stringify(e)}`)
        this.pendingBurstTimesMs = this.pendingBurstTimesMs.slice(1)
      } finally {
        this.isProcessingFrame = false
      }
    }, this.BURST_POLL_INTERVAL_MS)
  }

  // async openVideoGallery() {
  //   try {
  //     const photoSelectOptions = new photoAccessHelper.PhotoSelectOptions()
  //     photoSelectOptions.MIMEType = photoAccessHelper.PhotoViewMIMETypes.VIDEO_TYPE
  //     photoSelectOptions.maxSelectNumber = 1
  //
  //     const photoPicker = new photoAccessHelper.PhotoViewPicker()
  //     const photoSelectResult = await photoPicker.select(photoSelectOptions)
  //
  //     if (!photoSelectResult || !photoSelectResult.photoUris || photoSelectResult.photoUris.length === 0) {
  //       this.addLog('未选择任何视频')
  //       this.hasVideoLoaded = false
  //       return
  //     }
  //
  //     this.stopLocalVideoDetection(false)
  //
  //     this.localVideoUri = photoSelectResult.photoUris[0]
  //     this.videoDetections = []
  //     this.currentVideoTime = 0
  //     this.videoAspectRatio = 16 / 9
  //
  //     this.deleteTempFrame(this.latestFrameUri)
  //     this.latestFrameUri = ''
  //
  //     try {
  //       if (this.avImageGenerator) {
  //         await this.avImageGenerator.release()
  //         this.avImageGenerator = undefined
  //       }
  //
  //       this.avImageGenerator = await media.createAVImageGenerator()
  //
  //       const file = fileIo.openSync(this.localVideoUri, fileIo.OpenMode.READ_ONLY)
  //       this.avImageGenerator.fdSrc = { fd: file.fd }
  //
  //       this.addLog('成功加载本地视频')
  //       this.hasVideoLoaded = true
  //     } catch (e) {
  //       this.addLog(`AVImageGenerator 初始化失败: ${JSON.stringify(e)}`)
  //       this.hasVideoLoaded = false
  //     }
  //   } catch (e) {
  //     this.addLog(`打开图库失败: ${JSON.stringify(e)}`)
  //     this.hasVideoLoaded = false
  //   }
  // }

  async openVideoGallery(): Promise<void> {
    try {
      const documentPicker: picker.DocumentViewPicker = new picker.DocumentViewPicker()
      const uris: Array<string> = await documentPicker.select()

      if (uris.length === 0) {
        this.addLog('未选择任何视频')
        this.hasVideoLoaded = false
        return
      }

      this.stopLocalVideoDetection(false)

      this.localVideoUri = uris[0]
      this.videoDetections = []
      this.currentVideoTime = 0
      this.videoAspectRatio = 16 / 9

      this.deleteTempFrame(this.latestFrameUri)
      this.latestFrameUri = ''

      try {
        if (this.avImageGenerator) {
          await this.avImageGenerator.release()
          this.avImageGenerator = undefined
        }

        this.avImageGenerator = await media.createAVImageGenerator()

        const file = fileIo.openSync(this.localVideoUri, fileIo.OpenMode.READ_ONLY)
        this.avImageGenerator.fdSrc = { fd: file.fd }

        this.addLog('成功加载本地视频')
        this.hasVideoLoaded = true
      } catch (err) {
        const error = err as BusinessError
        this.addLog(`AVImageGenerator 初始化失败: ${error.code}`)
        this.hasVideoLoaded = false
      }
    } catch (err) {
      const error = err as BusinessError
      this.addLog(`打开文件失败: ${error.code}`)
      this.hasVideoLoaded = false
    }
  }

  async startLocalVideoDetection() {
    if (!this.localVideoUri) {
      this.addLog('请先选择本地视频')
      return
    }

    if (!this.avImageGenerator) {
      this.addLog('视频解码器未初始化')
      return
    }

    if (this.isVideoDetecting) {
      return
    }

    const warmupReady = AppStorage.get('runtimeModelsWarmupReady') as boolean
    if (!warmupReady) {
      this.addLog('模型仍在预热，请稍后再试')
      return
    }

    const context = getContext(this) as common.UIAbilityContext
    const modelName: string = this.getCurrentModelFileName()
    const modelInputHeight: number = this.getCurrentModelInputHeight()
    const modelInputWidth: number = this.getCurrentModelInputWidth()
    const confThreshold: number = this.getCurrentModelConfThreshold()
    const maxResults: number = 10

    this.isVideoDetecting = true
    this.videoDetections = []
    this.videoController.start()
    this.addLog(`开始播放视频并进行检测，模型=${modelName}（复用常驻缓存）`)

    this.isVideoDetecting = true
    this.videoDetections = []
    this.detectPhaseText = '粗检中'
    this.lastTrackCenterX = -1
    this.lastTrackTimeMs = -1
    this.predictedHitTimeMs = -1
    this.nextCoarseAllowedTimeMs = 0
    this.pendingBurstTimesMs = []

    this.videoController.start()
    this.addLog(`开始播放视频并进行检测，模型=${modelName}（复用常驻缓存）`)
    this.startCoarseDetectLoop()
  }

  stopLocalVideoDetection(showLog: boolean = true) {
    this.isVideoDetecting = false
    this.isProcessingFrame = false
    this.videoController.pause()
    this.clearAllDetectTimers()
    if (showLog) {
      this.addLog('视频检测已停止')
    }
  }

  @Builder
  buildTopBar(): void {
    Row() {
      Row({ space: 8 }) {
        Text('本地视频检测')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor('#1F2937')

        Text(this.isVideoDetecting ? '运行中' : '未运行')
          .fontSize(12)
          .fontColor(this.isVideoDetecting ? '#10B981' : '#6B7280')
          .padding({ left: 10, right: 10, top: 4, bottom: 4 })
          .backgroundColor(this.isVideoDetecting ? 'rgba(16,185,129,0.12)' : '#F3F4F6')
          .borderRadius(12)
      }

      Blank()

      if (this.localVideoUri) {
        Text('已加载视频')
          .fontSize(13)
          .fontColor('#1677FF')
      } else {
        Text('未选择视频')
          .fontSize(13)
          .fontColor('#9CA3AF')
      }
    }
    .width('100%')
    .padding(12)
    .backgroundColor('#FFFFFF')
    .borderRadius(12)
    .shadow({ radius: 8, color: 'rgba(0,0,0,0.05)', offsetY: 2 })
  }

  @Builder
  buildLocalVideoArea(): void {
    Stack() {
      if (this.localVideoUri) {
        Row() {
          Column() {
            Stack() {
              if (this.latestFrameUri) {
                Image(this.latestFrameUri)
                  .width('100%')
                  .height('100%')
                  .objectFit(ImageFit.Fill)

                ForEach(this.videoDetections, (det: VideoDetectionResult, idx: number) => {
                  Rect()
                    .position({
                      x: `${(det.x / this.previewImageWidth) * 100}%`,
                      y: `${(det.y / this.previewImageHeight) * 100}%`
                    })
                    .width(`${(det.w / this.previewImageWidth) * 100}%`)
                    .height(`${(det.h / this.previewImageHeight) * 100}%`)
                    .fill(Color.Transparent)
                    .stroke('#EF4444')
                    .strokeWidth(3)
                })

                ForEach(this.videoDetections, (det: VideoDetectionResult, idx: number) => {
                  Text(`${this.labelsNameMap[det.class] || '目标'} ${(det.conf * 100).toFixed(1)}%`)
                    .fontColor('#FFFFFF')
                    .fontSize(12)
                    .backgroundColor('#EF4444')
                    .padding({ left: 4, right: 4, top: 2, bottom: 2 })
                    .position({
                      x: `${(det.x / this.previewImageWidth) * 100}%`,
                      y: `${Math.max((det.y / this.previewImageHeight) * 100 - 4, 0)}%`
                    })
                    .zIndex(10)
                })
              } else {
                Text('暂无检测帧')
                  .fontColor('#9CA3AF')
                  .fontSize(16)
              }

              if (this.isVideoDetecting) {
                Text('检测中...')
                  .fontColor('#10B981')
                  .fontSize(16)
                  .fontWeight(FontWeight.Bold)
                  .backgroundColor('rgba(0,0,0,0.5)')
                  .padding({ left: 12, right: 12, top: 6, bottom: 6 })
                  .borderRadius(16)
                  .position({ x: 16, y: 16 })
              }
            }
            .width(
              this.leftAreaHeight * this.videoAspectRatio <= this.leftAreaWidth
                ? this.leftAreaHeight * this.videoAspectRatio
                : this.leftAreaWidth
            )
            .height(
              this.leftAreaWidth / this.videoAspectRatio <= this.leftAreaHeight
                ? this.leftAreaWidth / this.videoAspectRatio
                : this.leftAreaHeight
            )
          }
          .layoutWeight(7)
          .height('100%')
          .justifyContent(FlexAlign.Center)
          .alignItems(HorizontalAlign.Center)
          .padding(8)
          .onAreaChange((oldValue: Area, newValue: Area) => {
            this.leftAreaWidth = (newValue.width as number) - 16
            this.leftAreaHeight = (newValue.height as number) - 16
          })

          Divider()
            .vertical(true)
            .color('rgba(255,255,255,0.1)')
            .strokeWidth(1)

          Column() {
            Video({
              src: this.localVideoUri,
              controller: this.videoController
            })
              .width('100%')
              .aspectRatio(this.videoAspectRatio)
              .autoPlay(false)
              .controls(false)
              .borderRadius(8)
              .border({ width: 1, color: 'rgba(255,255,255,0.15)' })
              .shadow({ radius: 8, color: 'rgba(0,0,0,0.3)', offsetY: 4 })
              .onUpdate((event) => {
                if (event && event.time !== undefined) {
                  this.currentVideoTime = event.time
                }
              })
              .onFinish(() => {
                this.stopLocalVideoDetection(false)
                this.videoDetections = []
                this.addLog('视频播放完毕，检测结束')
              })

            Blank()
          }
          .layoutWeight(3)
          .height('100%')
          .padding(16)
        }
        .width('100%')
        .height('100%')
      } else {
        Column({ space: 16 }) {
          Image($r('app.media.noImage'))
            .width(64)
            .height(64)
            .fillColor('#9CA3AF')
            .opacity(0.5)

          Text('暂无本地视频，请先选择视频文件')
            .fontColor('#9CA3AF')
            .fontSize(16)
        }
        .width('100%')
        .height('100%')
        .justifyContent(FlexAlign.Center)
      }
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#0A0A0C')
    .borderRadius(12)
    .shadow({ radius: 8, color: 'rgba(0,0,0,0.1)', offsetY: 4 })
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

  @Builder
  buildLocalVideoControl(): void {
    Column({ space: 12 }) {
      Text('视频检测控制')
        .fontColor('#1F2937')
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .width('100%')

      Button('选择本地视频')
        .width('100%')
        .height(40)
        .type(ButtonType.Normal)
        .borderRadius(8)
        .backgroundColor('#F3F4F6')
        .fontColor('#1F2937')
        .onClick(() => {
          this.openVideoGallery()
        })

      Row({ space: 8 }) {
        Text('模型')
          .fontColor('#6B7280')
          .fontSize(13)

        Blank()

        this.buildModelDropdown()
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Row({ space: 8 }) {
        Button('开始检测')
          .layoutWeight(1)
          .height(40)
          .type(ButtonType.Capsule)
          .backgroundColor(this.isVideoDetecting ? '#9CA3AF' : '#10B981')
          .fontColor('#FFFFFF')
          .enabled(!this.isVideoDetecting && !!this.localVideoUri)
          .onClick(() => {
            this.startLocalVideoDetection()
          })

        Button('停止检测')
          .layoutWeight(1)
          .height(40)
          .type(ButtonType.Capsule)
          .backgroundColor(this.isVideoDetecting ? '#EF4444' : '#9CA3AF')
          .fontColor('#FFFFFF')
          .enabled(this.isVideoDetecting)
          .onClick(() => {
            this.stopLocalVideoDetection(true)
          })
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
      Text('检测信息')
        .fontColor('#1F2937')
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .width('100%')
        .margin({ bottom: 4 })

      Row() {
        Text('当前状态').fontColor('#6B7280').fontSize(14)
        Blank()
        Text(this.isVideoDetecting ? '检测中' : '未检测')
          .fontColor(this.isVideoDetecting ? '#10B981' : '#9CA3AF')
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
      }
      .width('100%')

      Row() {
        Text('检测阶段').fontColor('#6B7280').fontSize(14)
        Blank()
        Text(this.detectPhaseText)
          .fontColor('#1F2937')
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
      }
      .width('100%')

      Row() {
        Text('当前时间').fontColor('#6B7280').fontSize(14)
        Blank()
        Text(`${this.currentVideoTime.toFixed(1)} s`)
          .fontColor('#1F2937')
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
      }
      .width('100%')

      Row() {
        Text('目标数量').fontColor('#6B7280').fontSize(14)
        Blank()
        Text(`${this.videoDetections.length}`)
          .fontColor(this.videoDetections.length > 0 ? '#EF4444' : '#10B981')
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
      }
      .width('100%')

      Row() {
        Text('视频比例').fontColor('#6B7280').fontSize(14)
        Blank()
        Text(this.videoAspectRatio.toFixed(2))
          .fontColor('#1F2937')
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
      }
      .width('100%')

      if (this.videoDetections.length > 0) {
        Divider().color('#E5E7EB').strokeWidth(1).margin({ top: 4, bottom: 4 })

        ForEach(this.videoDetections, (det: VideoDetectionResult, idx: number) => {
          Row() {
            Text(this.labelsNameMap[det.class] || `目标${idx + 1}`)
              .fontColor('#1F2937')
              .fontSize(13)

            Blank()

            Text(`${(det.conf * 100).toFixed(1)}%`)
              .fontColor('#EF4444')
              .fontSize(13)
              .fontWeight(FontWeight.Bold)
          }
          .width('100%')
        })
      }
    }
    .padding(16)
    .backgroundColor('#FFFFFF')
    .borderRadius(12)
    .shadow({ radius: 8, color: 'rgba(0,0,0,0.05)', offsetY: 2 })
  }

  @Builder
  buildLogCard(): void {
    Column() {
      Text('控制台日志')
        .fontColor('#1F2937')
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .width('100%')
        .margin({ bottom: 12 })

      Scroll(this.logScroller) {
        Column() {
          ForEach(this.logList, (item: string) => {
            Text(item)
              .fontSize(12)
              .fontColor('#4B5563')
              .width('100%')
              .textAlign(TextAlign.Start)
              .margin({ bottom: 8 })
          })
        }
        .width('100%')
        .alignItems(HorizontalAlign.Start)
      }
      .height(220)
    }
    .padding(16)
    .backgroundColor('#FFFFFF')
    .borderRadius(12)
    .shadow({ radius: 8, color: 'rgba(0,0,0,0.05)', offsetY: 2 })
  }

  build() {

    Row({ space: 12 }) {
      Column() {
        this.buildLocalVideoArea()
      }
      .layoutWeight(7)
      .height('100%')

      Column() {
        Scroll() {
          Column({ space: 12 }) {
            this.buildLocalVideoControl()
            this.buildDetectionInfo()
            this.buildLogCard()
          }
          .width('100%')
          .padding({ bottom: 20 })
        }
        .width('100%')
        .height('100%')
        .scrollBar(BarState.Off)
      }
      .layoutWeight(3)
      .height('100%')
    }
    .width('100%')
    .layoutWeight(1)
  }

}