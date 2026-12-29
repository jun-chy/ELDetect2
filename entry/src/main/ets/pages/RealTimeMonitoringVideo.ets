import { common } from '@kit.AbilityKit';
import { image } from '@kit.ImageKit';
import { picker, fileIo } from '@kit.CoreFileKit';
import photoAccessHelper from '@ohos.file.photoAccessHelper'
import { media } from '@kit.MediaKit';
import { BusinessError } from '@kit.BasicServicesKit';
import {
  detectOneImage as detectYolov8OneImage,
  detectOneImageAndRender as detectYolov8ImageAndRender,
  DetectOneImageOptions as Yolov8DetectOneImageOptions,
  DetectImageRenderResult as Yolov8DetectImageRenderResult,
  DetectionResult as Yolov8DetectionResult
} from '../util/Yolov8DetectFunction';

import {
  detectOneImage as detectYolo26OneImage,
  detectOneImageAndRender as detectYolo26ImageAndRender,
  DetectOneImageOptions as Yolo26DetectOneImageOptions,
  DetectImageRenderResult as Yolo26DetectImageRenderResult,
  DetectionResult as Yolo26DetectionResult
} from '../util/Yolo26DetectFunction';
import {
  DetectionModelId,
  getDetectionModelConfig
} from '../util/DetectionTypes';
import { DetectionRecord, DetectionParam, SimpleDetectionResult } from '../util/DetectionRecord'
import { DetectionRecordStorage } from '../util/DetectionRecordStorage'
import { checkLabelPosition } from '../util/lablePositionCheck'
import { DetectionBox } from '../util/DetectionTypes'
import {
  QualityDataHub,
  DetectionIngestPayload,
  DetectionIngestBox,
  DetectionIngestModel,
  DetectionIngestLabelCheck
} from '../util/QualityDataHub'
import DetectionDataService from '../util/DetectionDataService'
interface VideoDetectionResult {
  x: number
  y: number
  w: number
  h: number
  class: number
  conf: number
}

interface ImageDisplayInfo {
  scale: number
  offsetX: number
  offsetY: number
  displayWidth: number
  displayHeight: number
}

interface BoxPosition {
  x: string | number
  y: string | number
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
  @State currentModelId: DetectionModelId = DetectionModelId.YOLO26NC1C2

  @Link isVideoDetecting: boolean
  @Link hasVideoLoaded: boolean

  @State labelsNameMap: string[] = [
    '家电外包装纸盒',
    '能效标签完整外框',
    '标签破损缺陷',
    '标签污渍缺陷',
    '标签褶皱缺陷',
    '能效等级核心区域'
  ]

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

  private videoController: VideoController = new VideoController()
  private videoTimerId: number = -1
  private avImageGenerator: media.AVImageGenerator | undefined = undefined
  private videoFile: fileIo.File | undefined = undefined
  private videoLoadId: number = 0
  private isProcessingFrame: boolean = false
  private previousFrameDetections: VideoDetectionResult[] = []
  private logScroller: Scroller = new Scroller()

  @State previewImageWidth: number = 640
  @State previewImageHeight: number = 640

  aboutToAppear() {
    this.hasVideoLoaded = !!this.localVideoUri
    this.addLog('视频检测页面初始化完成')
    this.addLog('请先选择本地视频，再点击开始检测')
  }

  private async releaseVideoSource(generator: media.AVImageGenerator | undefined,
    file: fileIo.File | undefined): Promise<void> {
    try {
      await generator?.release()
    } catch (_) {
    } finally {
      if (file) {
        try {
          await fileIo.close(file)
        } catch (_) {
        }
      }
    }
  }

  private async clearVideoSource(): Promise<void> {
    const generator: media.AVImageGenerator | undefined = this.avImageGenerator
    const file: fileIo.File | undefined = this.videoFile
    this.avImageGenerator = undefined
    this.videoFile = undefined
    await this.releaseVideoSource(generator, file)
  }

  async aboutToDisappear() {
    this.videoLoadId++
    this.stopLocalVideoDetection(false)
    await this.clearVideoSource()

    this.deleteTempFrame(this.latestFrameUri)
    this.latestFrameUri = ''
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
      this.currentModelId === DetectionModelId.YOLO26SC1C2C3_INT8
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



  // async openVideoGallery(): Promise<void> {
  //   try {
  //     const documentPicker: picker.DocumentViewPicker = new picker.DocumentViewPicker()
  //     const uris: Array<string> = await documentPicker.select()
  //
  //     if (uris.length === 0) {
  //       this.addLog('未选择任何视频')
  //       this.hasVideoLoaded = false
  //       return
  //     }
  //
  //     this.stopLocalVideoDetection(false)
  //
  //     this.localVideoUri = uris[0]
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
  //     } catch (err) {
  //       const error = err as BusinessError
  //       this.addLog(`AVImageGenerator 初始化失败: ${error.code}`)
  //       this.hasVideoLoaded = false
  //     }
  //   } catch (err) {
  //     const error = err as BusinessError
  //     this.addLog(`打开文件失败: ${error.code}`)
  //     this.hasVideoLoaded = false
  //   }
  // }


  async openVideoGallery(): Promise<void> {
    let loadId: number = this.videoLoadId
    try {
      const photoPicker = new photoAccessHelper.PhotoViewPicker()
      const options = new photoAccessHelper.PhotoSelectOptions()

      options.MIMEType = photoAccessHelper.PhotoViewMIMETypes.VIDEO_TYPE
      options.maxSelectNumber = 1

      const result = await photoPicker.select(options)
      if (loadId !== this.videoLoadId) {
        return
      }
      const uris: Array<string> = result.photoUris

      if (!uris || uris.length === 0) {
        this.addLog('未选择任何视频')
        this.hasVideoLoaded = false
        return
      }

      this.videoLoadId++
      loadId = this.videoLoadId
      this.stopLocalVideoDetection(false)

      this.localVideoUri = uris[0]
      this.videoDetections = []
      this.currentVideoTime = 0
      this.videoAspectRatio = 16 / 9

      this.deleteTempFrame(this.latestFrameUri)
      this.latestFrameUri = ''

      let file: fileIo.File | undefined = undefined
      let generator: media.AVImageGenerator | undefined = undefined
      try {
        await this.clearVideoSource()
        if (loadId !== this.videoLoadId) {
          return
        }
        file = await fileIo.open(uris[0], fileIo.OpenMode.READ_ONLY)
        if (loadId !== this.videoLoadId) {
          return
        }
        generator = await media.createAVImageGenerator()
        if (loadId !== this.videoLoadId) {
          return
        }
        const source: media.AVFileDescriptor = { fd: file.fd }
        generator.fdSrc = source
        this.avImageGenerator = generator
        this.videoFile = file
        generator = undefined
        file = undefined

        this.addLog('成功从相册加载本地视频')
        this.hasVideoLoaded = true
      } catch (err) {
        if (loadId !== this.videoLoadId) {
          return
        }
        const error: BusinessError = err as BusinessError
        this.addLog(`AVImageGenerator 初始化失败: ${error.code}`)
        this.hasVideoLoaded = false
      } finally {
        if (file) {
          await this.releaseVideoSource(generator, file)
        }
      }
    } catch (err) {
      if (loadId !== this.videoLoadId) {
        return
      }
      const error: BusinessError = err as BusinessError
      this.addLog(`打开相册失败: ${error.code}`)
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

    const warmupReady = AppStorage.get('runtimeModelsWarmupReady') as boolean | undefined
    if (warmupReady === false) {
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
    this.addLog(`开始播放视频并进行检测，模型=${modelName}`)

    this.videoTimerId = setInterval(async () => {
      if (!this.isVideoDetecting || this.isProcessingFrame) {
        return
      }

      this.isProcessingFrame = true

      try {
        const timeUs: number = this.currentVideoTime * 1000000
        const queryOption = media.AVImageQueryOptions.AV_IMAGE_QUERY_CLOSEST_SYNC

        const pixelMap = await this.avImageGenerator?.fetchFrameByTime(timeUs, queryOption, {})
        if (!pixelMap) {
          this.isProcessingFrame = false
          return
        }

        const imgInfo = await pixelMap.getImageInfo()
        const frameWidth: number = imgInfo.size.width > 0 ? imgInfo.size.width : this.previewImageWidth
        const frameHeight: number = imgInfo.size.height > 0 ? imgInfo.size.height : this.previewImageHeight

        if (imgInfo.size.width > 0 && imgInfo.size.height > 0) {
          this.previewImageWidth = frameWidth
          this.previewImageHeight = frameHeight
          this.videoAspectRatio = frameWidth / frameHeight
        }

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

        const tempFile = `${context.cacheDir}/temp_video_frame_${Date.now()}.jpg`
        const file = fileIo.openSync(
          tempFile,
          fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC
        )
        fileIo.writeSync(file.fd, buffer)
        fileIo.closeSync(file)

        let frameDetections: VideoDetectionResult[] = []
        let renderedImageUri: string = ''

        if (this.isUsingYolo26()) {
          const detectOptions: Yolo26DetectOneImageOptions = {
            uri: tempFile,
            modelId: this.currentModelId,
            modelName: modelName,
            modelInputHeight: modelInputHeight,
            modelInputWidth: modelInputWidth,
            confThreshold: confThreshold,
            maxResults: maxResults
          } as Yolo26DetectOneImageOptions

          const detectResult: Yolo26DetectImageRenderResult = await detectYolo26ImageAndRender(detectOptions)
          renderedImageUri = detectResult.renderedImageUri

          const results: Yolo26DetectionResult[] = detectResult.detections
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
            } as VideoDetectionResult)
          }
          frameDetections = mapped
        } else {
          const detectOptions: Yolov8DetectOneImageOptions = {
            uri: tempFile,
            modelName: modelName,
            modelInputHeight: modelInputHeight,
            modelInputWidth: modelInputWidth,
            confThreshold: confThreshold,
            maxResults: maxResults
          } as Yolov8DetectOneImageOptions

          const detectResult: Yolov8DetectImageRenderResult = await detectYolov8ImageAndRender(detectOptions)
          renderedImageUri = detectResult.renderedImageUri

          const results: Yolov8DetectionResult[] = detectResult.detections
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
            } as VideoDetectionResult)
          }
          frameDetections = mapped
        }

        const oldFrameUri = this.latestFrameUri

        this.latestFrameUri = renderedImageUri
        this.videoDetections = frameDetections

        try {
          await this.autoIngestFrame(this.latestFrameUri, frameDetections)
        } catch (_) {
        }

        if (frameDetections.length > 0) {
          this.addLog(`检测到 ${frameDetections.length} 个目标，时间 ${this.currentVideoTime.toFixed(1)}s`)
        }

        this.deleteTempFrame('file://' + tempFile)

        if (oldFrameUri && oldFrameUri !== this.latestFrameUri) {
          this.deleteTempFrame(oldFrameUri)
        }
      } catch (e) {
        this.addLog(`视频检测异常: ${JSON.stringify(e)}`)
      } finally {
        this.isProcessingFrame = false
      }
    }, 120)
  }

  stopLocalVideoDetection(showLog: boolean = true) {
    this.isVideoDetecting = false
    this.isProcessingFrame = false
    this.previousFrameDetections = []
    this.videoController.pause()
    clearInterval(this.videoTimerId)
    this.videoTimerId = -1

    if (showLog) {
      this.addLog('视频检测已停止')
    }
  }

  private async copyFileToPersistentDir(sourceUri: string): Promise<string> {
    const context = getContext(this) as common.UIAbilityContext
    const realPath = sourceUri.startsWith('file://') ? sourceUri.replace('file://', '') : sourceUri
    const fileName = `video_frame_${Date.now()}.jpg`
    const destPath = `${context.filesDir}/${fileName}`

    fileIo.copyFileSync(realPath, destPath)
    return 'file://' + destPath
  }

  private findBestPackageBox(detections: VideoDetectionResult[]): VideoDetectionResult | null {
    for (let i = 0; i < detections.length; i++) {
      if (detections[i].class === 0) {
        return detections[i]
      }
    }
    return null
  }

  private findBestLabelBox(detections: VideoDetectionResult[]): VideoDetectionResult | null {
    for (let i = 0; i < detections.length; i++) {
      if (detections[i].class === 1) {
        return detections[i]
      }
    }
    return null
  }

  private clampValue(value: number, min: number, max: number): number {
    if (value < min) {
      return min
    }
    if (value > max) {
      return max
    }
    return value
  }

  private mapDetectionToFrame(
    det: VideoDetectionResult,
    modelInputWidth: number,
    modelInputHeight: number,
    frameWidth: number,
    frameHeight: number
  ): VideoDetectionResult | null {
    if (modelInputWidth <= 0 || modelInputHeight <= 0 || frameWidth <= 0 || frameHeight <= 0) {
      return null
    }

    // 按 YOLO 常见 letterbox 预处理反推
    const scale: number = Math.min(modelInputWidth / frameWidth, modelInputHeight / frameHeight)
    const resizedWidth: number = frameWidth * scale
    const resizedHeight: number = frameHeight * scale
    const padX: number = (modelInputWidth - resizedWidth) / 2
    const padY: number = (modelInputHeight - resizedHeight) / 2

    const x1Model: number = det.x
    const y1Model: number = det.y
    const x2Model: number = det.x + det.w
    const y2Model: number = det.y + det.h

    const x1: number = this.clampValue((x1Model - padX) / scale, 0, frameWidth)
    const y1: number = this.clampValue((y1Model - padY) / scale, 0, frameHeight)
    const x2: number = this.clampValue((x2Model - padX) / scale, 0, frameWidth)
    const y2: number = this.clampValue((y2Model - padY) / scale, 0, frameHeight)

    const w: number = x2 - x1
    const h: number = y2 - y1
    if (w <= 1 || h <= 1) {
      return null
    }

    return {
      x: x1,
      y: y1,
      w: w,
      h: h,
      class: det.class,
      conf: det.conf
    }
  }

  private toIngestBoxes(detections: VideoDetectionResult[]): DetectionIngestBox[] {
    const boxes: DetectionIngestBox[] = []
    for (let i: number = 0; i < detections.length; i++) {
      const det = detections[i]
      boxes.push({
        x: det.x,
        y: det.y,
        w: det.w,
        h: det.h,
        class: det.class,
        conf: det.conf
      })
    }
    return boxes
  }

  private buildLabelCheck(detections: VideoDetectionResult[]) {
    const packageBox = this.findBestPackageBox(detections)
    const labelBox = this.findBestLabelBox(detections)

    const packageDetectionBox: DetectionBox | null = packageBox ? {
      classId: packageBox.class,
      label: this.labelsNameMap[packageBox.class] || '',
      confidence: packageBox.conf,
      x1: packageBox.x,
      y1: packageBox.y,
      x2: packageBox.x + packageBox.w,
      y2: packageBox.y + packageBox.h
    } : null

    const labelDetectionBox: DetectionBox | null = labelBox ? {
      classId: labelBox.class,
      label: this.labelsNameMap[labelBox.class] || '',
      confidence: labelBox.conf,
      x1: labelBox.x,
      y1: labelBox.y,
      x2: labelBox.x + labelBox.w,
      y2: labelBox.y + labelBox.h
    } : null

    return checkLabelPosition(packageDetectionBox, labelDetectionBox)
  }

  private async autoIngestFrame(frameUri: string, detections: VideoDetectionResult[]): Promise<void> {
    const checkResult = this.buildLabelCheck(detections)
    const ingestModel: DetectionIngestModel = {
      modelName: this.getCurrentModelFileName(),
      modelInputHeight: this.getCurrentModelInputHeight(),
      modelInputWidth: this.getCurrentModelInputWidth(),
      confThreshold: this.getCurrentModelConfThreshold(),
      maxResults: 10,
      nmsThreshold: 0.45
    }
    const ingestLabelCheck: DetectionIngestLabelCheck = {
      message: checkResult.message,
      ok: checkResult.ok,
      xOffsetRatio: checkResult.detail ? checkResult.detail.xOffsetRatio : null,
      yOffsetRatio: checkResult.detail ? checkResult.detail.yOffsetRatio : null
    }

    const dataService = DetectionDataService.getInstance()
    const hostContext = this.getUIContext().getHostContext()
    if (hostContext) {
      dataService.setContext(hostContext)
    }

    const fileName = this.localVideoUri.split('/').pop() || 'video.mp4'
    const resp = await dataService.parseLocalVideoV2({
      videoUri: this.localVideoUri,
      fileName,
      durationSec: this.currentVideoTime,
      fps: 25,
      frameUris: frameUri ? [frameUri] : [],
      timestamp: Date.now(),
      deviceId: 'video_auto_local',
      model: ingestModel,
      boxes: this.toIngestBoxes(detections),
      labelCheck: ingestLabelCheck
    })

    if (resp.code !== 0) {
      this.addLog(`视频自动入库失败: ${resp.message}`)
    }
  }
  private getImageDisplayInfo(): ImageDisplayInfo {
    const containerWidth = this.leftAreaHeight * this.videoAspectRatio <= this.leftAreaWidth
      ? this.leftAreaHeight * this.videoAspectRatio
      : this.leftAreaWidth

    const containerHeight = this.leftAreaWidth / this.videoAspectRatio <= this.leftAreaHeight
      ? this.leftAreaWidth / this.videoAspectRatio
      : this.leftAreaHeight

    const imageRatio = this.previewImageWidth / this.previewImageHeight
    const containerRatio = containerWidth / containerHeight

    let scale: number
    let displayWidth: number
    let displayHeight: number
    let offsetX: number
    let offsetY: number

    if (imageRatio > containerRatio) {
      scale = containerWidth / this.previewImageWidth
      displayWidth = containerWidth
      displayHeight = this.previewImageHeight * scale
      offsetX = 0
      offsetY = (containerHeight - displayHeight) / 2
    } else {
      scale = containerHeight / this.previewImageHeight
      displayHeight = containerHeight
      displayWidth = this.previewImageWidth * scale
      offsetY = 0
      offsetX = (containerWidth - displayWidth) / 2
    }
    return { scale, offsetX, offsetY, displayWidth, displayHeight } as ImageDisplayInfo
  }
  private calculateBoxPosition(det: VideoDetectionResult): BoxPosition {
    const info = this.getImageDisplayInfo()
    return {
      x: `${info.offsetX + det.x * info.scale}px`,
      y: `${info.offsetY + det.y * info.scale}px`
    } as BoxPosition
  }

  private calculateBoxSize(size: number, dimension: 'width' | 'height'): string {
    const info = this.getImageDisplayInfo()
    return `${size * info.scale}px`
  }
  private calculateLabelPosition(det: VideoDetectionResult): BoxPosition {
    const info = this.getImageDisplayInfo()
    return {
      x: `${info.offsetX + det.x * info.scale}px`,
      y: `${Math.max(info.offsetY + det.y * info.scale - 18, 0)}px`
    } as BoxPosition
  }

  async saveVideoFrameDetection() {
    if (!this.videoDetections || this.videoDetections.length === 0) {
      this.addLog('⚠️ 当前没有检测结果，无法保存')
      return
    }

    if (!this.latestFrameUri) {
      this.addLog('⚠️ 当前没有帧图像，无法保存')
      return
    }

    this.addLog('🚀 正在保存当前帧检测结果...')

    try {
      const persistentUri = await this.copyFileToPersistentDir(this.latestFrameUri)
      this.addLog(`📋 帧图像已复制到持久化目录`)

      const detectionParams: DetectionParam = new DetectionParam(
        this.getCurrentModelFileName(),
        this.getCurrentModelInputHeight(),
        this.getCurrentModelInputWidth(),
        this.getCurrentModelConfThreshold(),
        10,
        0.45
      )

      const simpleResults: SimpleDetectionResult[] = []
      for (let i = 0; i < this.videoDetections.length; i++) {
        const det = this.videoDetections[i]
        simpleResults.push(new SimpleDetectionResult(
          det.x,
          det.y,
          det.w,
          det.h,
          det.class,
          det.conf
        ))
      }

      this.addLog(`🔍 检测到 ${simpleResults.length} 个目标`)
      const packageBox = this.findBestPackageBox(this.videoDetections)
      const labelBox = this.findBestLabelBox(this.videoDetections)
      
      const packageDetectionBox: DetectionBox | null = packageBox ? {
        classId: packageBox.class,
        label: this.labelsNameMap[packageBox.class] || '',
        confidence: packageBox.conf,
        x1: packageBox.x,
        y1: packageBox.y,
        x2: packageBox.x + packageBox.w,
        y2: packageBox.y + packageBox.h
      } : null
      
      const labelDetectionBox: DetectionBox | null = labelBox ? {
        classId: labelBox.class,
        label: this.labelsNameMap[labelBox.class] || '',
        confidence: labelBox.conf,
        x1: labelBox.x,
        y1: labelBox.y,
        x2: labelBox.x + labelBox.w,
        y2: labelBox.y + labelBox.h
      } : null
      
      const checkResult = checkLabelPosition(packageDetectionBox, labelDetectionBox)
      const labelPosition = checkResult.message
      const labelPositionOk = checkResult.ok
      const labelOffsetXRatio = checkResult.detail ? checkResult.detail.xOffsetRatio : null
      const labelOffsetYRatio = checkResult.detail ? checkResult.detail.yOffsetRatio : null

      const id: string = `record_${Date.now()}_${Math.random().toString(36).substr(2, 9)}`
      const deviceId: string = 'tablet_001'

      const record: DetectionRecord = new DetectionRecord(
        id,
        Date.now(),
        deviceId,
        persistentUri,
        persistentUri,
        detectionParams,
        simpleResults,
        labelPosition,
        labelPositionOk,
        labelOffsetXRatio,
        labelOffsetYRatio,
        'VIDEO'
      )

      this.addLog(`💾 准备保存记录 ID: ${id.substring(0, 16)}...`)
      await DetectionRecordStorage.getInstance().saveRecord(record)

      try {
        const payload: DetectionIngestPayload = {
          sourceType: 'VIDEO',
          timestamp: record.timestamp,
          deviceId: record.deviceId,
          model: {
            modelName: record.detectionParams.modelName,
            modelInputHeight: record.detectionParams.modelInputHeight,
            modelInputWidth: record.detectionParams.modelInputWidth,
            confThreshold: record.detectionParams.confThreshold,
            maxResults: record.detectionParams.maxResults,
            nmsThreshold: record.detectionParams.nmsThreshold
          },
          imageUri: record.originalImageUri,
          renderedUri: record.renderedImageUri,
          boxes: this.toIngestBoxes(this.videoDetections),
          labelCheck: {
            message: labelPosition,
            ok: labelPositionOk,
            xOffsetRatio: labelOffsetXRatio,
            yOffsetRatio: labelOffsetYRatio
          }
        }
        await QualityDataHub.getInstance().ingestDetectionResult(payload, false)
        this.addLog('📤 数据已推送到数据中心')
      } catch (hubError) {
        console.error('[RealTimeMonitoringVideo] 推送数据到数据中心失败:', hubError)
      }

      this.addLog(`✅ 当前帧检测结果保存成功（时间: ${this.currentVideoTime.toFixed(1)}s，目标数: ${this.videoDetections.length}）`)
      this.addLog('🔄 已通知首页质检记录刷新')
    } catch (error) {
      let errorDetails: string = '未知错误'
      if (error) {
        try {
          errorDetails = String(error.message || error)
          if ((error as BusinessError).code !== undefined && (error as BusinessError).code !== null) {
            errorDetails += ` (code: ${(error as BusinessError).code})`
          }
        } catch (_) {
          errorDetails = `无法序列化错误对象: ${typeof error}`
        }
      }
      this.addLog(`❌ 保存当前帧检测结果失败: ${errorDetails}`)
      console.error('saveVideoFrameDetection error:', error)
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
                  .objectFit(ImageFit.Contain)

                if (this.latestFrameUri) {
                  Image(this.latestFrameUri)
                    .width('100%')
                    .height('100%')
                    .objectFit(ImageFit.Contain)
                } else {
                  Text('暂无检测帧')
                    .fontColor('#9CA3AF')
                    .fontSize(16)
                }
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
      { value: 'YOLO26 NC1C2 INT8' },
      { value: 'YOLO26 SC1C2C3' },
      { value: 'YOLO26 SC1C2C3 FP16' },
      { value: 'YOLO26 SC1C2C3 INT8' }
    ])
      .selected(this.getCurrentModelSelectIndex())
      .value(this.getCurrentModelDisplayName())
      .height(36)
      .width(150)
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

      Button('保存当前帧')
        .width('100%')
        .height(40)
        .type(ButtonType.Capsule)
        .backgroundColor('#1677FF')
        .fontColor('#FFFFFF')
        .enabled(this.videoDetections.length > 0 && !!this.latestFrameUri)
        .onClick(() => {
          this.saveVideoFrameDetection()
        })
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