import { picker, fileIo } from '@kit.CoreFileKit'
import { image } from '@kit.ImageKit'
import {
  detectOneImage as detectYolov8OneImage,
  detectOneImageAndRender as detectYolov8ImageAndRender,
  DetectOneImageOptions as Yolov8DetectOneImageOptions,
  DetectImageRenderResult as Yolov8DetectImageRenderResult,
  DetectionResult as Yolov8DetectionResult
} from '../util/Yolov8DetectFunction'

import {
  detectOneImage as detectYolo26OneImage,
  detectOneImageAndRender as detectYolo26ImageAndRender,
  DetectOneImageOptions as Yolo26DetectOneImageOptions,
  DetectImageRenderResult as Yolo26DetectImageRenderResult,
  DetectionResult as Yolo26DetectionResult
} from '../util/Yolo26DetectFunction'

import {
  DetectionBox,
  DetectionModelId,
  getDetectionModelConfig
} from '../util/DetectionTypes'


import { DetectionRecord, DetectionParam, SimpleDetectionResult } from '../util/DetectionRecord'
import { DetectionRecordStorage } from '../util/DetectionRecordStorage'
import { checkLabelPosition } from '../util/lablePositionCheck'
import { BusinessError } from '@kit.BasicServicesKit'
import {
  QualityDataHub,
  DetectionIngestPayload,
  DetectionIngestBox,
  DetectionIngestModel,
  DetectionIngestLabelCheck
} from '../util/QualityDataHub'
import DetectionDataService from '../util/DetectionDataService'

const DEFAULT_CONCURRENCY = 3
const MAX_CONCURRENCY = 4
const MIN_CONCURRENCY = 2


@Component
export struct ImageDetection {

  @State imageUris: string[] = []
  @State currentImageIndex: number = 0
  @State currentOriginImageUri: string = ''
  @State currentOriginPixelMap: image.PixelMap | null = null
  @State currentResultPixelMap: image.PixelMap | null = null

  @State resultImageUris: string[] = []
  @State resultBoxesList: DetectionBox[][] = []
  @State currentResultImageUri: string = ''

  @State detectStatus: string = '待检测'
  @State labelPosition: string = '--'
  @State defectType: string = '--'
  @State confidence: string = '--'
  @State logList: string[] = []
  @State batchDetectEnabled: boolean = false

  @State currentModelId: DetectionModelId = DetectionModelId.YOLO26NC1C2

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

  private isCurrentYolo26(): boolean {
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

  private getModelSelectIndex(): number {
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
    this.addLog(`已切换到模型：${this.getCurrentModelConfig().displayName}`)
  }


  async benchmarkCurrentImage(): Promise<void> {
    if (this.imageUris.length === 0) {
      this.addLog('没有可测速的图片，请先选择图片')
      return
    }

    const warmupReady = AppStorage.get('runtimeModelsWarmupReady') as boolean
    if (!warmupReady) {
      this.addLog('模型仍在预热，请稍后再试')
      return
    }

    const config = this.getCurrentModelConfig()
    const uri: string = this.imageUris[this.currentImageIndex]
    const modelName: string = config.modelFileName
    const modelInputHeight: number = config.inputHeight
    const modelInputWidth: number = config.inputWidth
    const confThreshold: number = config.confThreshold
    const maxResults: number = 10
    const useYolo26: boolean = this.isCurrentYolo26()

    this.addLog(`开始测速，模型=${modelName}，图片=${this.currentImageIndex + 1}`)

    let pureTotalMs: number = 0
    let renderTotalMs: number = 0
    const totalRuns: number = 6
    const validRuns: number = 5

    for (let i: number = 0; i < totalRuns; i++) {
      const pureStart: number = Date.now()

      if (useYolo26) {
        const detectOptions: Yolo26DetectOneImageOptions = {
          uri: uri,
          modelId: this.currentModelId,
          modelName: modelName,
          modelInputHeight: modelInputHeight,
          modelInputWidth: modelInputWidth,
          confThreshold: confThreshold,
          maxResults: maxResults
        }
        await detectYolo26OneImage(detectOptions)
      } else {
        const detectOptions: Yolov8DetectOneImageOptions = {
          uri: uri,
          modelName: modelName,
          modelInputHeight: modelInputHeight,
          modelInputWidth: modelInputWidth,
          confThreshold: confThreshold,
          maxResults: maxResults
        }
        await detectYolov8OneImage(detectOptions)
      }

      const pureCost: number = Date.now() - pureStart

      const renderStart: number = Date.now()

      if (useYolo26) {
        const detectOptions: Yolo26DetectOneImageOptions = {
          uri: uri,
          modelId: this.currentModelId,
          modelName: modelName,
          modelInputHeight: modelInputHeight,
          modelInputWidth: modelInputWidth,
          confThreshold: confThreshold,
          maxResults: maxResults
        }
        await detectYolo26ImageAndRender(detectOptions)
      } else {
        const detectOptions: Yolov8DetectOneImageOptions = {
          uri: uri,
          modelName: modelName,
          modelInputHeight: modelInputHeight,
          modelInputWidth: modelInputWidth,
          confThreshold: confThreshold,
          maxResults: maxResults
        }
        await detectYolov8ImageAndRender(detectOptions)
      }

      const renderCost: number = Date.now() - renderStart

      this.addLog(`第 ${i + 1} 次：纯检测=${pureCost} ms，端到端=${renderCost} ms`)

      if (i > 0) {
        pureTotalMs += pureCost
        renderTotalMs += renderCost
      }
    }

    const pureAvg: number = pureTotalMs / validRuns
    const renderAvg: number = renderTotalMs / validRuns

    this.addLog(`测速完成：纯检测平均=${pureAvg.toFixed(1)} ms，端到端平均=${renderAvg.toFixed(1)} ms`)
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

  private getCurrentModelNmsThreshold(): number {
    return this.getCurrentModelConfig().nmsThreshold
  }

  private getCurrentModelDisplayName(): string {
    return this.getCurrentModelConfig().displayName
  }

  private getCurrentModelMaxResults(): number {
    return 10
  }




  private logScroller: Scroller = new Scroller()

  private areRuntimeModelsReady(): boolean {
    const warmupReady = AppStorage.get('runtimeModelsWarmupReady') as boolean
    return !!warmupReady
  }

  private isSupportedImageUri(uri: string): boolean {
    const lower = uri.toLowerCase()
    return lower.endsWith('.jpg') ||
    lower.endsWith('.jpeg') ||
    lower.endsWith('.png') ||
    lower.endsWith('.bmp') ||
    lower.endsWith('.webp')
  }

  private async decodePixelMapFromUri(uri: string): Promise<image.PixelMap | null> {
    if (!uri) {
      return null
    }

    try {
      const file = fileIo.openSync(uri, fileIo.OpenMode.READ_ONLY)
      try {
        const imageSource = image.createImageSource(file.fd)
        const pixelMap = await imageSource.createPixelMap({
          editable: false
        })

        try {
          await imageSource.release()
        } catch (releaseError) {
          console.error(`release imageSource failed: ${JSON.stringify(releaseError)}`)
        }

        return pixelMap
      } finally {
        fileIo.closeSync(file)
      }
    } catch (error) {
      console.error(`decodePixelMapFromUri failed, uri=${uri}, error=${JSON.stringify(error)}`)
      return null
    }
  }

  private async refreshCurrentOriginPreview(): Promise<void> {
    if (!this.currentOriginImageUri) {
      this.currentOriginPixelMap = null
      return
    }

    this.currentOriginPixelMap = null
    const pixelMap = await this.decodePixelMapFromUri(this.currentOriginImageUri)
    this.currentOriginPixelMap = pixelMap
  }

  private async refreshCurrentResultPreview(): Promise<void> {
    if (!this.currentResultImageUri) {
      this.currentResultPixelMap = null
      return
    }

    this.currentResultPixelMap = null
    const pixelMap = await this.decodePixelMapFromUri(this.currentResultImageUri)
    this.currentResultPixelMap = pixelMap
  }

  private async refreshCurrentPreviewImages(): Promise<void> {
    await this.refreshCurrentOriginPreview()
    await this.refreshCurrentResultPreview()
  }

  private ensureResultArraysSize() {
    const targetLength = this.imageUris.length

    // 检测框结果数组
    const newBoxesList = [...this.resultBoxesList]
    while (newBoxesList.length < targetLength) {
      newBoxesList.push([])
    }

    // 结果图片 URI 数组
    const newResultImageUris = [...this.resultImageUris]
    while (newResultImageUris.length < targetLength) {
      newResultImageUris.push('')
    }

    this.resultBoxesList = newBoxesList
    this.resultImageUris = newResultImageUris
  }


  private updateCurrentResultInfo(boxes: DetectionBox[]) {
    if (boxes.length > 0) {
      const defectClasses = [2, 3, 4] //只显示缺陷，不显示外包装，标签，能效等级
      const defectBoxes = boxes.filter(b => defectClasses.includes(b.classId))

      if (defectBoxes.length > 0) {
        const bestBox = defectBoxes[0]
        this.defectType = bestBox.label
        this.confidence = (bestBox.confidence * 100).toFixed(2) + '%'
      } else {
        this.defectType = '无缺陷'
        this.confidence = '--'
      }

    } else {
      this.defectType = '未检测到目标'
      this.confidence = '--'
    }
  }



  private syncCurrentPageResult() {
    if (this.imageUris.length === 0) {
      this.defectType = '--'
      this.confidence = '--'
      this.labelPosition = '--'
      return
    }

    if (this.resultBoxesList.length > this.currentImageIndex) {
      const boxes = this.resultBoxesList[this.currentImageIndex] || []
      this.updateCurrentResultInfo(boxes)
      this.updateLabelPositionInfo(boxes)
    } else {
      this.defectType = '--'
      this.confidence = '--'
      this.labelPosition = '--'
    }
  }

  build() {
    Row({ space: 12 }) {
      Column({ space: 16 }) {
        this.buildImagePreviewCard()
        this.buildResultInfoCard()
      }
      .layoutWeight(7)
      .height('100%')

      Column({ space: 16 }) {
        this.buildControlCard()
        this.buildLogCard()
      }
      .layoutWeight(3)
      .height('100%')
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F5F7FA')
  }


  getCurrentResultImage(): string {
    if (this.imageUris.length === 0) {
      return ''
    }

    if (this.resultImageUris.length > this.currentImageIndex &&
    this.resultImageUris[this.currentImageIndex]) {
      return this.resultImageUris[this.currentImageIndex]
    }

    return this.imageUris[this.currentImageIndex]
  }


  getCurrentImageName(): string {
    if (this.imageUris.length === 0) {
      return ''
    }
    const parts: string[] = this.imageUris[this.currentImageIndex].split('/')
    return parts.length > 0 ? parts[parts.length - 1] : ''
  }



  async showPreviousImage() {
    if (this.currentImageIndex > 0) {
      this.currentImageIndex -= 1
      this.syncCurrentOriginImage()
      this.syncCurrentResultImage()
      this.syncCurrentPageResult()
      await this.refreshCurrentPreviewImages()
      this.addLog(`切换到第 ${this.currentImageIndex + 1} 张图片`)
    }
  }

  async showNextImage() {
    if (this.currentImageIndex < this.imageUris.length - 1) {
      this.currentImageIndex += 1
      this.syncCurrentOriginImage()
      this.syncCurrentResultImage()
      this.syncCurrentPageResult()
      await this.refreshCurrentPreviewImages()
      this.addLog(`切换到第 ${this.currentImageIndex + 1} 张图片`)
    }
  }

  @Builder
  buildPreviewPanel() {
    Column({ space: 10 }) {
      Text('原图')
        .fontSize(12)
        .fontWeight(FontWeight.Medium)
        .fontColor('#374151')

      if (this.currentOriginPixelMap !== null) {
        Image(this.currentOriginPixelMap)
          .width('100%')
          .height(320)
          .objectFit(ImageFit.Contain)
          .borderRadius(4)
          .backgroundColor('#000000')
      } else if (this.currentOriginImageUri) {
        Column({ space: 8 }) {
          Text('图片加载中或加载失败')
            .fontSize(16)
            .fontColor('#9CA3AF')

          Text('请确认所选文件是图片')
            .fontSize(12)
            .fontColor('#9CA3AF')
        }
        .width('100%')
        .height(320)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
        .backgroundColor('#F9FAFB')
        .borderRadius(4)
      } else {
        Column({ space: 8 }) {
          Text('暂无图片')
            .fontSize(16)
            .fontColor('#9CA3AF')

          Text('请先加载图片')
            .fontSize(12)
            .fontColor('#9CA3AF')
        }
        .width('100%')
        .height(320)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
        .backgroundColor('#F9FAFB')
        .borderRadius(4)
      }
    }
    .width('100%')
    .padding(4)
    .backgroundColor('#F9FAFB')
    .borderRadius(12)
  }

  @Builder
  buildResultPreviewPanel() {
    Column({ space: 10 }) {
      Text('处理后')
        .fontSize(12)
        .fontWeight(FontWeight.Medium)
        .fontColor('#374151')

      if (this.currentResultPixelMap !== null) {
        Image(this.currentResultPixelMap)
          .width('100%')
          .height(320)
          .objectFit(ImageFit.Contain)
          .borderRadius(4)
          .backgroundColor('#000000')
      } else if (this.currentResultImageUri) {
        Image(this.currentResultImageUri)
          .width('100%')
          .height(320)
          .objectFit(ImageFit.Contain)
          .borderRadius(4)
          .backgroundColor('#000000')
      } else {
        Column({ space: 8 }) {
          Text('暂无结果图')
            .fontSize(16)
            .fontColor('#9CA3AF')

          Text('请先执行检测')
            .fontSize(12)
            .fontColor('#9CA3AF')
        }
        .width('100%')
        .height(320)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
        .backgroundColor('#F9FAFB')
        .borderRadius(4)
      }
    }
    .width('100%')
    .padding(4)
    .backgroundColor('#F9FAFB')
    .borderRadius(12)
  }

  @Builder
  buildImagePreviewCard() {
    Column({ space: 12 }) {
      Row({ space: 8 }) {
        Text('图像预览')
          .fontSize(18)
          .fontWeight(FontWeight.Medium)
          .fontColor('#111827')

        if (this.imageUris.length > 0) {
          Text(this.getCurrentImageName())
            .fontSize(12)
            .fontColor('#6B7280')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })
            .layoutWeight(1)
        } else {
          Blank().layoutWeight(1)
        }

        if (this.imageUris.length > 0) {
          Text(`${this.currentImageIndex + 1}/${this.imageUris.length}`)
            .fontSize(12)
            .fontColor('#2563EB')
            .padding({ left: 10, right: 10, top: 4, bottom: 4 })
            .backgroundColor('#EAF2FF')
            .borderRadius(12)
            .margin({ left: 10, right: 8 })
        }

        Text(this.detectStatus)
          .fontSize(12)
          .fontColor(this.detectStatus.indexOf('完成') >= 0 ? '#16A34A' : '#2563EB')
          .padding({ left: 10, right: 10, top: 4, bottom: 4 })
          .backgroundColor(this.detectStatus.indexOf('完成') >= 0 ? '#E8F7EC' : '#EAF2FF')
          .borderRadius(12)
      }
      .width('100%')

      // Text(`resultUri=${this.currentOriginImageUri || '空'}`)
      //   .fontSize(10)
      //   .fontColor('#DC2626')

      if (this.imageUris.length > 0) {
        Row({ space: 12 }) {
          Column() {
            this.buildPreviewPanel()
          }
          .layoutWeight(1)
          .height('100%')

          Column() {
            this.buildResultPreviewPanel()
          }
          .layoutWeight(1)
          .height('100%')
        }
        .layoutWeight(1)
        .width('100%')

        Row({ space: 12 }) {
          Button('上一张')
            .width(120)
            .height(40)
            .type(ButtonType.Capsule)
            .enabled(this.currentImageIndex > 0)
            .onClick(async () => {
              await this.showPreviousImage()
            })

          Blank()

          Button('下一张')
            .width(120)
            .height(40)
            .type(ButtonType.Capsule)
            .enabled(this.currentImageIndex < this.imageUris.length - 1)
            .onClick(async () => {
              await this.showNextImage()
            })
        }
        .width('100%')
      } else {
        Column({ space: 10 }) {
          Text('暂无图片')
            .fontSize(18)
            .fontColor('#9CA3AF')

          Text('请从右侧控制区选择图片来源')
            .fontSize(13)
            .fontColor('#9CA3AF')
        }
        .width('100%')
        .layoutWeight(1)
        .justifyContent(FlexAlign.Center)
        .alignItems(HorizontalAlign.Center)
        .backgroundColor('#F9FAFB')
        .borderRadius(12)
        .padding(12)
      }
    }
    .height('80%')
    .width('100%')
    .padding(16)
    .backgroundColor('#FFFFFF')
    .borderRadius(16)
    .shadow({
      radius: 12,
      color: 'rgba(0,0,0,0.08)',
      offsetX: 0,
      offsetY: 4
    })
  }

  private syncCurrentOriginImage() {
    if (this.imageUris.length === 0) {
      this.currentOriginImageUri = ''
      return
    }
    this.currentOriginImageUri = this.imageUris[this.currentImageIndex]
  }

  private syncCurrentResultImage() {
    if (this.imageUris.length === 0) {
      this.currentResultImageUri = ''
      return
    }

    if (this.resultImageUris.length > this.currentImageIndex &&
    this.resultImageUris[this.currentImageIndex]) {
      this.currentResultImageUri = this.resultImageUris[this.currentImageIndex]
    } else {
      // this.currentResultImageUri = this.imageUris[this.currentImageIndex]
      this.currentResultImageUri = ''
    }
  }

  @Builder
  buildResultInfoCard() {
    Column() {
      Row({ space: 12 }) {
        Column({ space: 8 }) {
          Text('检测状态')
            .fontSize(13)
            .fontColor('#6B7280')

          Text(this.detectStatus)
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor('#111827')
        }
        .alignItems(HorizontalAlign.Start)
        .width(180)
        .padding(14)
        .backgroundColor('#F9FAFB')
        .borderRadius(12)

        Column({ space: 8 }) {
          Text('标签位置')
            .fontSize(13)
            .fontColor('#6B7280')

          Text(this.labelPosition)
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor('#111827')
        }
        .alignItems(HorizontalAlign.Start)
        .width(180)
        .padding(14)
        .backgroundColor('#F9FAFB')
        .borderRadius(12)

        Column({ space: 8 }) {
          Text('缺陷类型')
            .fontSize(13)
            .fontColor('#6B7280')

          Text(this.defectType)
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor('#111827')
        }
        .alignItems(HorizontalAlign.Start)
        .width(180)
        .padding(14)
        .backgroundColor('#F9FAFB')
        .borderRadius(12)

        Column({ space: 8 }) {
          Text('置信度')
            .fontSize(13)
            .fontColor('#6B7280')

          Text(this.confidence)
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor('#111827')
        }
        .alignItems(HorizontalAlign.Start)
        .width(180)
        .padding(14)
        .backgroundColor('#F9FAFB')
        .borderRadius(12)
      }
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      .width('100%')
      .height('100%')
    }
    .height(110)
    .width('100%')
    .padding({ left: 12, right: 12 })
    .backgroundColor('#FFFFFF')
    .borderRadius(16)
    .shadow({
      radius: 12,
      color: 'rgba(0,0,0,0.08)',
      offsetX: 0,
      offsetY: 4
    })
  }

  @Builder
  buildModelDropdown() {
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
      .selected(this.getModelSelectIndex())
      .value(this.getCurrentModelDisplayName())
      .height(36)
      .width(150)
      .selectedOptionFont({ size: 13 })
      .optionFont({ size: 13 })
      .backgroundColor('#F3F4F6')
      .borderRadius(8)
      .onSelect((index: number) => {
        this.onModelSelect(index)
      })
  }

  @Builder
  buildControlCard() {
    Column({ space: 14 }) {
      Text('图片检测控制')
        .fontColor('#1F2937')
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .width('100%')

      Button('选择图片文件')
        .width('100%')
        .height(44)
        .type(ButtonType.Normal)
        .borderRadius(10)
        .backgroundColor('#F3F4F6')
        .fontColor('#111827')
        .onClick(async () => {
          await this.openGallery()
        })

      Row({ space: 12 }) {
        Row({ space: 8 }) {
          Text('批量检测')
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor('#111827')

          Toggle({ type: ToggleType.Switch, isOn: this.batchDetectEnabled })
            .onChange((isOn: boolean) => {
              this.batchDetectEnabled = isOn
              this.addLog(isOn ? '已开启批量检测' : '已关闭批量检测')
            })
        }
        .layoutWeight(1)
        .alignItems(VerticalAlign.Center)

        Row({ space: 8 }) {
          // Text('模型')
          //   .fontSize(14)
          //   .fontWeight(FontWeight.Medium)
          //   .fontColor('#111827')

          this.buildModelDropdown()
        }
        .alignItems(VerticalAlign.Center)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)



      Row({ space: 10 }) {
        Button('开始检测')
          .layoutWeight(1)
          .height(44)
          .type(ButtonType.Capsule)
          .onClick(() => {
            this.startDetection()
          })

        Button('测速当前图片')
          .layoutWeight(1)
          .height(44)
          .type(ButtonType.Capsule)
          .backgroundColor('#2563EB')
          .fontColor('#FFFFFF')
          .onClick(() => {
            this.benchmarkCurrentImage()
          })
      }
      .width('100%')

      Row({ space: 10 }) {
        Button('清空结果')
          .layoutWeight(1)
          .height(44)
          .type(ButtonType.Capsule)
          .backgroundColor('#EF4444')
          .fontColor('#FFFFFF')
          .onClick(() => {
            this.clearResult()
          })

        Button('保存检测结果')
          .layoutWeight(1)
          .height(44)
          .type(ButtonType.Capsule)
          .onClick(() => {
            this.saveDetectionResult()
          })
      }
    }
    .width('100%')
    .padding(16)
    .backgroundColor('#FFFFFF')
    .borderRadius(16)
    .shadow({
      radius: 12,
      color: 'rgba(0,0,0,0.08)',
      offsetX: 0,
      offsetY: 4
    })
  }

  @Builder
  buildLogCard() {
    Column({ space: 12 }) {
      Row() {
        Text('日志')
          .fontSize(18)
          .fontWeight(FontWeight.Medium)
          .fontColor('#111827')

        Blank()

        Button('清空日志')
          .height(32)
          .fontSize(12)
          .type(ButtonType.Capsule)
          .onClick(() => {
            this.logList = []
          })
      }
      .width('100%')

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
        .justifyContent(FlexAlign.Start)
      }
      .layoutWeight(1)
      .width('100%')
      .scrollBar(BarState.Auto)
      .backgroundColor('#F5F7FA')
      .borderRadius(10)
      .padding(12)
    }
    .width('100%')
    .layoutWeight(1)
    .padding(16)
    .backgroundColor('#FFFFFF')
    .borderRadius(16)
    .shadow({
      radius: 12,
      color: 'rgba(0,0,0,0.08)',
      offsetX: 0,
      offsetY: 4
    })
  }

  // async openGallery() {
  //   try {
  //     const context = getContext(this)
  //     const documentPicker = new picker.DocumentViewPicker(context)
  //
  //     const options = new picker.DocumentSelectOptions()
  //     options.maxSelectNumber = 20
  //
  //     const selectedUris = await documentPicker.select(options)
  //
  //     if (!selectedUris || selectedUris.length === 0) {
  //       this.addLog('未选择任何图片')
  //       return
  //     }
  //
  //     const validImageUris = selectedUris.filter((uri: string) => this.isSupportedImageUri(uri))
  //
  //     if (validImageUris.length === 0) {
  //       this.addLog('未选择到可用图片文件，请选择 jpg/png/jpeg/bmp/webp')
  //       return
  //     }
  //
  //     this.imageUris = [...validImageUris]
  //     this.currentImageIndex = 0
  //     this.currentOriginImageUri = this.imageUris[0]
  //     this.resultImageUris = new Array<string>(this.imageUris.length).fill('')
  //     this.resultBoxesList = new Array<DetectionBox[]>(this.imageUris.length).fill([]).map(() => [])
  //     this.currentResultImageUri = ''
  //     this.currentOriginPixelMap = null
  //     this.currentResultPixelMap = null
  //
  //     this.detectStatus = '已加载图片'
  //     this.defectType = '--'
  //     this.confidence = '--'
  //     this.labelPosition = '--'
  //
  //     await this.refreshCurrentPreviewImages()
  //     this.addLog(`已加载 ${this.imageUris.length} 张图片文件`)
  //   } catch (error) {
  //     this.addLog(`打开图片文件失败: ${JSON.stringify(error)}`)
  //     console.error(`openGallery error: ${JSON.stringify(error)}`)
  //   }
  // }


  async openGallery() {
    try {
      const photoPicker = new picker.PhotoViewPicker();

      const options = new picker.PhotoSelectOptions();
      options.maxSelectNumber = 20;
      options.MIMEType = picker.PhotoViewMIMETypes.IMAGE_TYPE; // 只选图片

      const result = await photoPicker.select(options);

      if (!result || !result.photoUris || result.photoUris.length === 0) {
        this.addLog('未选择任何图片');
        return;
      }

      const selectedUris: string[] = result.photoUris;

      const validImageUris = selectedUris.filter((uri: string) =>
      this.isSupportedImageUri(uri)
      );

      if (validImageUris.length === 0) {
        this.addLog('未选择到可用图片文件，请选择 jpg/png/jpeg/bmp/webp');
        return;
      }

      // === 下面保持你原逻辑 ===
      this.imageUris = [...validImageUris];
      this.currentImageIndex = 0;
      this.currentOriginImageUri = this.imageUris[0];

      this.resultImageUris = new Array<string>(this.imageUris.length).fill('');
      this.resultBoxesList = new Array<DetectionBox[]>(this.imageUris.length)
        .fill([])
        .map(() => []);

      this.currentResultImageUri = '';
      this.currentOriginPixelMap = null;
      this.currentResultPixelMap = null;

      this.detectStatus = '已加载图片';
      this.defectType = '--';
      this.confidence = '--';
      this.labelPosition = '--';

      await this.refreshCurrentPreviewImages();

      this.addLog(`已从相册加载 ${this.imageUris.length} 张图片`);
    } catch (error) {
      this.addLog(`打开相册失败: ${JSON.stringify(error)}`);
      console.error(`openGallery error: ${JSON.stringify(error)}`);
    }
  }


  startDetection() {
    if (this.imageUris.length === 0) {
      this.addLog('未选择图片，无法开始检测')
      this.detectStatus = '待检测'
      return
    }

    if (!this.areRuntimeModelsReady()) {
      this.addLog('模型仍在预热，请稍后再试')
      this.detectStatus = '待检测'
      return
    }

    if (this.batchDetectEnabled) {
      this.startBatchDetection()
    } else {
      this.startSingleDetection()
    }
  }

  async detectImageAtIndex(index: number): Promise<void> {
    if (index < 0 || index >= this.imageUris.length) {
      this.addLog(`索引越界，无法检测第 ${index + 1} 张图片`)
      return
    }

    const currentUri: string = this.imageUris[index]
    const config = this.getCurrentModelConfig()
    const useYolo26: boolean = this.isCurrentYolo26()

    const modelName: string = config.modelFileName
    const modelInputHeight: number = config.inputHeight
    const modelInputWidth: number = config.inputWidth
    const confThreshold: number = config.confThreshold
    const maxResults: number = 10

    this.detectStatus = '检测中'
    this.addLog(`开始检测第 ${index + 1} 张图片，模型=${modelName}（复用预加载模型）`)

    let renderedImageUri: string = ''
    let parsedBoxes: DetectionBox[] = []
    let resultCount: number = 0

    if (useYolo26) {
      const detectOptions: Yolo26DetectOneImageOptions = {
        uri: currentUri,
        modelId: this.currentModelId,
        modelName: modelName,
        modelInputHeight: modelInputHeight,
        modelInputWidth: modelInputWidth,
        confThreshold: confThreshold,
        maxResults: maxResults
      }

      const detectResult: Yolo26DetectImageRenderResult = await detectYolo26ImageAndRender(detectOptions)
      const results: Yolo26DetectionResult[] = detectResult.detections

      renderedImageUri = detectResult.renderedImageUri
      resultCount = results.length

      const boxes: DetectionBox[] = []
      for (let i: number = 0; i < results.length; i++) {
        const result: Yolo26DetectionResult = results[i]
        const classId: number = result.class

        let label: string = `类别${classId}`
        if (classId >= 0 && classId < this.labelsNameMap.length) {
          label = this.labelsNameMap[classId]
        }

        const box: DetectionBox = {
          classId: classId,
          label: label,
          confidence: result.conf,
          x1: result.x,
          y1: result.y,
          x2: result.x + result.w,
          y2: result.y + result.h
        }
        boxes.push(box)
      }
      parsedBoxes = boxes
    } else {
      const detectOptions: Yolov8DetectOneImageOptions = {
        uri: currentUri,
        modelName: modelName,
        modelInputHeight: modelInputHeight,
        modelInputWidth: modelInputWidth,
        confThreshold: confThreshold,
        maxResults: maxResults
      }

      const detectResult: Yolov8DetectImageRenderResult = await detectYolov8ImageAndRender(detectOptions)
      const results: Yolov8DetectionResult[] = detectResult.detections

      renderedImageUri = detectResult.renderedImageUri
      resultCount = results.length

      const boxes: DetectionBox[] = []
      for (let i: number = 0; i < results.length; i++) {
        const result: Yolov8DetectionResult = results[i]
        const classId: number = result.class

        let label: string = `类别${classId}`
        if (classId >= 0 && classId < this.labelsNameMap.length) {
          label = this.labelsNameMap[classId]
        }

        const box: DetectionBox = {
          classId: classId,
          label: label,
          confidence: result.conf,
          x1: result.x,
          y1: result.y,
          x2: result.x + result.w,
          y2: result.y + result.h
        }
        boxes.push(box)
      }
      parsedBoxes = boxes
    }

    try {
      await this.autoIngestImageAtIndex(index, renderedImageUri, parsedBoxes)
    } catch (_) {
    }
    this.getUIContext().runScopedTask(() => {
      this.currentImageIndex = index
      this.ensureResultArraysSize()

      const newBoxesList: DetectionBox[][] = [...this.resultBoxesList]
      newBoxesList[index] = parsedBoxes
      this.resultBoxesList = newBoxesList

      const newResultUris: string[] = [...this.resultImageUris]
      newResultUris[index] = renderedImageUri
      this.resultImageUris = newResultUris

      this.currentImageIndex = index
      this.syncCurrentOriginImage()
      this.syncCurrentResultImage()
      this.updateCurrentResultInfo(parsedBoxes)
      this.updateLabelPositionInfo(parsedBoxes)
      this.detectStatus = '检测完成'
    })

    this.addLog(`第 ${index + 1} 张图片检测结果数量: ${resultCount}`)
  }

  async startSingleDetection() {
    const index = this.currentImageIndex
    this.detectStatus = '检测中'
    this.addLog(`开始检测第 ${index + 1} 张图片`)

    try {
      await this.detectImageAtIndex(index)
      await this.refreshCurrentPreviewImages()

      this.getUIContext().runScopedTask(() => {
        this.detectStatus = '检测完成'
        this.syncCurrentPageResult()
        this.addLog(`第 ${index + 1} 张图片检测完成`)
      })
    } catch (error) {
      let errorText: string = '未知错误'

      try {
        const err: BusinessError = error as BusinessError
        if (err.message && err.message.length > 0) {
          errorText = err.message
        } else {
          errorText = '检测过程发生异常'
        }
      } catch (_) {
        errorText = '检测过程发生异常'
      }

      this.getUIContext().runScopedTask(() => {
        this.detectStatus = '检测失败'
        this.defectType = '--'
        this.confidence = '--'
        this.addLog(`第 ${index + 1} 张图片检测失败: ${errorText}`)
      })
    }
  }

  // async startBatchDetection() {
  //   if (this.imageUris.length === 0) {
  //     this.addLog('未选择图片，无法开始批量检测')
  //     this.addLog('未选择图片，无法开始批量检测')
  //     this.detectStatus = '待检测'
  //     return
  //   }
  //
  //   this.detectStatus = '检测中'
  //   this.resultBoxesList = new Array<DetectionBox[]>(this.imageUris.length).fill([]).map(() => [])
  //   this.addLog(`开始批量检测，共 ${this.imageUris.length} 张图片`)
  //
  //   const hostContext = this.getUIContext().getHostContext()
  //   if (!hostContext) {
  //     this.addLog('获取 hostContext 失败')
  //     this.detectStatus = '待检测'
  //     return
  //   }
  //
  //   let modelBuffer: ArrayBuffer | null = null
  //   const modelName = this.getCurrentModelFileName()
  //
  //   try {
  //     this.addLog(`正在加载模型：${modelName}`)
  //     if (this.isUsingYolo26()) {
  //       modelBuffer = loadYolo26ModelBufferByName(modelName, hostContext.resourceManager)
  //     } else {
  //       modelBuffer = loadYolov8ModelBufferByName(modelName, hostContext.resourceManager)
  //     }
  //     this.addLog(`模型加载完成：${modelName}`)
  //   } catch (error) {
  //     this.addLog(`模型加载失败: ${JSON.stringify(error)}`)
  //     this.detectStatus = '待检测'
  //     return
  //   }
  //
  //   const concurrency = Math.min(Math.max(DEFAULT_CONCURRENCY, MIN_CONCURRENCY), MAX_CONCURRENCY)
  //   const pool = new ConcurrencyPool(concurrency)
  //
  //   const counters: DetectionCounters = {
  //     successCount: 0,
  //     failCount: 0,
  //     completedCount: 0
  //   }
  //   const totalCount = this.imageUris.length
  //
  //   const tasks = this.imageUris.map(async (_, index) => {
  //     return pool.execute(async () => {
  //       this.getUIContext().runScopedTask(() => {
  //         this.addLog(`正在检测第 ${index + 1} 张图片`)
  //       })
  //
  //       try {
  //         await this.detectImageAtIndex(index, modelBuffer!)
  //
  //         this.getUIContext().runScopedTask(() => {
  //           counters.successCount++
  //           counters.completedCount++
  //           this.detectStatus = `检测中(${counters.completedCount}/${totalCount})`
  //           this.addLog(`第 ${index + 1} 张图片检测完成`)
  //         })
  //       } catch (error) {
  //         this.getUIContext().runScopedTask(() => {
  //           counters.failCount++
  //           counters.completedCount++
  //           this.detectStatus = `检测中(${counters.completedCount}/${totalCount})`
  //           this.addLog(`第 ${index + 1} 张图片检测失败: ${JSON.stringify(error)}`)
  //         })
  //       }
  //     })
  //   })
  //
  //   await Promise.all(tasks)
  //
  //   this.getUIContext().runScopedTask(() => {
  //     this.currentImageIndex = 0
  //     this.syncCurrentOriginImage()
  //     this.syncCurrentResultImage()
  //     this.detectStatus = '检测完成'
  //     this.syncCurrentPageResult()
  //     this.addLog(`批量检测完成，成功 ${counters.successCount} 张，失败 ${counters.failCount} 张`)
  //   })
  //
  //   await this.refreshCurrentPreviewImages()
  // }

  async startBatchDetection() {
    if (this.imageUris.length === 0) {
      this.addLog('未选择图片，无法开始批量检测')
      this.detectStatus = '待检测'
      return
    }

    if (!this.areRuntimeModelsReady()) {
      this.addLog('模型仍在预热，请稍后再试')
      this.detectStatus = '待检测'
      return
    }

    this.detectStatus = '检测中'
    this.resultBoxesList = new Array<DetectionBox[]>(this.imageUris.length).fill([]).map(() => [])
    this.resultImageUris = new Array<string>(this.imageUris.length).fill('')
    this.addLog(`开始批量检测，共 ${this.imageUris.length} 张图片，使用预加载模型`)

    let successCount = 0
    let failCount = 0
    const totalCount = this.imageUris.length

    for (let index = 0; index < totalCount; index++) {
      this.getUIContext().runScopedTask(() => {
        this.currentImageIndex = index
        this.detectStatus = `检测中(${index + 1}/${totalCount})`
        this.addLog(`正在检测第 ${index + 1} 张图片`)

        this.syncCurrentOriginImage()
        this.syncCurrentResultImage()
        this.syncCurrentPageResult()
      })

      try {
        await this.detectImageAtIndex(index)

        this.getUIContext().runScopedTask(() => {
          successCount++
          this.currentImageIndex = index
          this.syncCurrentOriginImage()
          this.syncCurrentResultImage()
          this.syncCurrentPageResult()
          this.detectStatus = `检测中(${index + 1}/${totalCount})`
          this.addLog(`第 ${index + 1} 张图片检测完成`)
        })

        await this.refreshCurrentPreviewImages()
      } catch (error) {
        this.getUIContext().runScopedTask(() => {
          failCount++
          this.currentImageIndex = index
          this.syncCurrentOriginImage()
          this.syncCurrentResultImage()
          this.syncCurrentPageResult()
          this.detectStatus = `检测中(${index + 1}/${totalCount})`
          this.addLog(`第 ${index + 1} 张图片检测失败: ${JSON.stringify(error)}`)
        })
      }
    }

    this.getUIContext().runScopedTask(() => {
      this.detectStatus = '检测完成'
      this.addLog(`批量检测完成，成功 ${successCount} 张，失败 ${failCount} 张`)
      this.currentImageIndex = 0
      this.syncCurrentOriginImage()
      this.syncCurrentResultImage()
      this.syncCurrentPageResult()
    })

    await this.refreshCurrentPreviewImages()
  }



  private findBestPackageBox(boxes: DetectionBox[]): DetectionBox | null {
    const packageBoxes = boxes.filter(box => box.classId === 0)
    return packageBoxes.length > 0 ? packageBoxes[0] : null
  }

  private findBestLabelBox(boxes: DetectionBox[]): DetectionBox | null {
    const labelBoxes = boxes.filter(box => box.classId === 1)
    return labelBoxes.length > 0 ? labelBoxes[0] : null
  }

  private updateLabelPositionInfo(boxes: DetectionBox[]) {
    const packageBox = this.findBestPackageBox(boxes)
    const labelBox = this.findBestLabelBox(boxes)

    const checkResult = checkLabelPosition(packageBox, labelBox)
    this.labelPosition = checkResult.message
  }

  private toIngestBoxesFromDetectionBoxes(boxes: DetectionBox[]): DetectionIngestBox[] {
    const results: DetectionIngestBox[] = []
    for (let i: number = 0; i < boxes.length; i++) {
      const box: DetectionBox = boxes[i]
      results.push({
        x: box.x1,
        y: box.y1,
        w: box.x2 - box.x1,
        h: box.y2 - box.y1,
        class: box.classId,
        conf: box.confidence
      })
    }
    return results
  }

  private async autoIngestImageAtIndex(index: number, renderedImageUri: string, boxes: DetectionBox[]): Promise<void> {
    const config = this.getCurrentModelConfig()
    const packageBox = this.findBestPackageBox(boxes)
    const labelBox = this.findBestLabelBox(boxes)
    const checkResult = checkLabelPosition(packageBox, labelBox)

    const ingestModel: DetectionIngestModel = {
      modelName: config.modelFileName,
      modelInputHeight: config.inputHeight,
      modelInputWidth: config.inputWidth,
      confThreshold: config.confThreshold,
      maxResults: config.maxResults,
      nmsThreshold: config.nmsThreshold
    }

    const sourceUri = this.imageUris[index] || ''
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

    const resp = await dataService.importImagesBatchV2({
      imageUris: sourceUri ? [sourceUri] : [],
      expectedMd5List: [],
      rotateDegree: 0,
      scaleRatio: 1,
      normalize: true,
      timestamp: Date.now(),
      deviceId: 'tablet_001',
      model: ingestModel,
      boxesByImage: sourceUri ? [{ imageUri: sourceUri, boxes: this.toIngestBoxesFromDetectionBoxes(boxes) }] : [],
      labelCheckByImage: sourceUri ? [{ imageUri: sourceUri, labelCheck: ingestLabelCheck }] : []
    })

    if (resp.code !== 0) {
      this.addLog(`自动入库失败: ${resp.message}`)
    } else {
      this.addLog(`自动入库成功，耗时 ${resp.durationMs}ms`)
    }
  }

  async saveDetectionResult() {
    if (this.detectStatus.indexOf('完成') < 0) {
      this.addLog('⚠️ 当前没有可保存的检测结果')
      return
    }

    this.addLog('🚀 正在保存检测结果到数据追溯系统...')
    const storage: DetectionRecordStorage = DetectionRecordStorage.getInstance()
    
    let savedCount = 0
    let failCount = 0

    for (let i = 0; i < this.imageUris.length; i++) {
      const startTime: number = Date.now()
      try {
        this.addLog(`📋 正在处理第 ${i + 1} 张图片...`)

        const originalImageUri: string = this.imageUris[i]
        const renderedImageUri: string = this.resultImageUris[i] || originalImageUri

        const detectionParams: DetectionParam = new DetectionParam(
          this.getCurrentModelFileName(),
          this.getCurrentModelInputHeight(),
          this.getCurrentModelInputWidth(),
          this.getCurrentModelConfThreshold(),
          this.getCurrentModelMaxResults(),
          this.getCurrentModelNmsThreshold()
        )

        const simpleResults: SimpleDetectionResult[] = []
        const boxes = this.resultBoxesList[i] || []
        for (const box of boxes) {
          const width: number = box.x2 - box.x1
          const height: number = box.y2 - box.y1
          simpleResults.push(new SimpleDetectionResult(
            box.x1,
            box.y1,
            width,
            height,
            box.classId,
            box.confidence
          ))
        }

        const defectCount: number = simpleResults.length
        this.addLog(`🔍 检测到 ${defectCount} 个缺陷`)

        const packageBox = this.findBestPackageBox(boxes)
        const labelBox = this.findBestLabelBox(boxes)
        const checkResult = checkLabelPosition(packageBox, labelBox)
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
          originalImageUri,
          renderedImageUri,
          detectionParams,
          simpleResults,
          labelPosition,
          labelPositionOk,
          labelOffsetXRatio,
          labelOffsetYRatio,
          'IMAGE'
        )

        this.addLog(`💾 准备保存记录 ID: ${id.substring(0, 16)}...`)
        this.addLog(`   - 时间戳: ${record.timestamp}`)
        this.addLog(`   - 缺陷数: ${record.defectCount}`)
        this.addLog(`   - 原图URI长度: ${originalImageUri.length}`)
        await storage.saveRecord(record)
        savedCount++

        try {
          const payload: DetectionIngestPayload = {
            sourceType: 'IMAGE',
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
            boxes: simpleResults.map(r => ({
              x: r.x,
              y: r.y,
              w: r.w,
              h: r.h,
              class: r.class,
              conf: r.conf
            } as DetectionIngestBox)),
            labelCheck: {
              message: labelPosition,
              ok: labelPositionOk,
              xOffsetRatio: labelOffsetXRatio,
              yOffsetRatio: labelOffsetYRatio
            } as DetectionIngestLabelCheck
          }
          await QualityDataHub.getInstance().ingestDetectionResult(payload, false)
          this.addLog(`📤 第 ${i + 1} 张图片数据已推送到数据中心`)
        } catch (hubError) {
          console.error(`[ImageDetection] 第 ${i + 1} 张图片推送失败:`, hubError)
          this.addLog(`⚠️ 第 ${i + 1} 张图片推送失败，但数据已保存`)
        }

        const duration: number = Date.now() - startTime
        this.addLog(`✅ 第 ${i + 1} 张图片保存成功 (${duration}ms)`)
      } catch (saveError) {
        failCount++
        
        let errorDetails: string = '未知错误'
        if (saveError) {
          try {
            errorDetails = String(saveError.message || saveError)
            if (saveError.code !== undefined && saveError.code !== null) {
              errorDetails += ` (code: ${String(saveError.code)})`
            }
            if (saveError.stack) {
              errorDetails += `\n堆栈: ${String(saveError.stack).substring(0, 200)}`
            }
          } catch (e) {
            errorDetails = `无法序列化错误对象: ${typeof saveError}`
          }
        }
        
        this.addLog(`❌ 第 ${i + 1} 张图片保存失败:`)
        this.addLog(`   错误详情: ${errorDetails}`)
        console.error(`Save error for image ${i + 1}:`, saveError)
      }
    }

    if (savedCount > 0) {
      this.addLog(`🎉 成功保存 ${savedCount} 条检测记录到数据追溯系统`)

      if (failCount > 0) {
        this.addLog(`⚠️ 有 ${failCount} 条记录保存失败，请检查日志`)
      }

      try {
        await QualityDataHub.getInstance().refreshFromStoredRecords()
        this.addLog('🔄 已通知首页质检记录刷新')
      } catch (e) {
        console.error('Failed to notify refresh:', e)
        this.addLog('⚠️ 通知刷新失败，但数据已保存')
      }
    } else if (failCount > 0) {
      this.addLog(`❌ 所有 ${failCount} 条记录保存失败，请检查上方日志获取详细错误信息`)
    } else {
      this.addLog('ℹ️ 没有检测结果需要保存')
    }
  }

  clearResult() {
    this.imageUris = []
    this.resultImageUris = []
    this.resultBoxesList = []
    this.currentImageIndex = 0
    this.currentOriginImageUri = ''
    this.currentResultImageUri = ''
    this.currentOriginPixelMap = null
    this.currentResultPixelMap = null
    this.detectStatus = '待检测'
    this.defectType = '--'
    this.confidence = '--'
    this.labelPosition = '--'
    this.addLog('已清空当前检测结果')
  }

  addLog(msg: string) {
    const now: string = new Date().toLocaleTimeString()
    this.logList.push(`[${now}] ${msg}`)
    this.logList = [...this.logList]

    setTimeout(() => {
      this.logScroller.scrollEdge(Edge.Bottom)
    }, 50)
  }



}
