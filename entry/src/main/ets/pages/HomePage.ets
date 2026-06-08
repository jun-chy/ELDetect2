import { hidebug } from '@kit.PerformanceAnalysisKit'
import { camera } from '@kit.CameraKit'
import { common } from '@kit.AbilityKit'



@Component
export struct HomePage {
  @State private currentTime: string = '--:--:--'
  @State private systemStatus: string = '系统运行正常'
  private timerId: number = 0

  @State private cpuModel: string = 'Rockchip RK3588'
  @State private cpuUsage: string = '--'
  @State private memoryUsage: string = '--'
  @State private cpuLoadList: number[] = [0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0, 0]
  private cpuTimerId: number = 0

  @State private cameraOnlineText: string = '离线'
  @State private cameraResolution: string = '--'
  @State private cameraFrameRate: string = '--'
  @State private cameraInputSource: string = 'UVC USB摄像头'
  @State private cameraWorkMode: string = '未启动'
  @State private cameraIsOnline: boolean = false
  @State private cameraHasException: boolean = false
  private cameraManager: camera.CameraManager | null = null
  @State private ambientShift: number = 0
  @State private headerGlow: number = 0.95



  build() {
    Stack() {
      this.buildAmbientBackground()

      Column({ space: 16 }) {
        this.pageHeader()
        this.buildRuntimeRibbon()

        Row({ space: 16 }) {
          this.cpuInfoCard()
          this.cameraStatusCard()
        }
        .width('100%')

        this.operationInsightCard()
      }
      .width('100%')
      .height('100%')
      .padding({ left: 20, right: 20, top: 10, bottom: 14 })
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#EDF5EE')
  }




  aboutToAppear() {
    this.updateCurrentTime()
    this.timerId = setInterval(() => {
      this.updateCurrentTime()
    }, 1000)

    this.refreshCpuRealtimeInfo()
    this.cpuTimerId = setInterval(() => {
      this.refreshCpuRealtimeInfo()
    }, 2000)

    this.initCameraSnapshot()

    animateTo({
      duration: 2600,
      curve: Curve.EaseInOut,
      iterations: -1,
      playMode: PlayMode.Alternate
    }, () => {
      this.ambientShift = 14
      this.headerGlow = 1
    })
  }

  aboutToDisappear() {
    if (this.timerId > 0) {
      clearInterval(this.timerId)
      this.timerId = 0
    }

    if (this.cpuTimerId > 0) {
      clearInterval(this.cpuTimerId)
      this.cpuTimerId = 0
    }
  }

  private showExitConfirmDialog() {
    AlertDialog.show({
      title: '退出确认',
      message: '确定要退出系统吗？',
      autoCancel: true,
      primaryButton: {
        value: '取消',
        action: () => {
        }
      },
      secondaryButton: {
        value: '确认退出',
        action: () => {
          this.exitApp()
        }
      }
    })
  }

  private exitApp() {
    try {
      let hostContext: common.UIAbilityContext =
        this.getUIContext().getHostContext() as common.UIAbilityContext
      hostContext.terminateSelf()
    } catch (_) {
      this.systemStatus = '退出失败'
    }
  }

  private formatNumber(value: number): string {
    if (value < 10) {
      return '0' + value
    }
    return '' + value
  }

  private updateCurrentTime() {
    let now: Date = new Date()
    let year: number = now.getFullYear()
    let month: string = this.formatNumber(now.getMonth() + 1)
    let day: string = this.formatNumber(now.getDate())
    let hour: string = this.formatNumber(now.getHours())
    let minute: string = this.formatNumber(now.getMinutes())
    let second: string = this.formatNumber(now.getSeconds())
    this.currentTime = year + '-' + month + '-' + day + ' ' + hour + ':' + minute + ':' + second
  }

  private refreshCpuRealtimeInfo() {
    this.refreshCpuUsageValue()
    this.refreshMemoryUsageValue()
  }

  private refreshCpuUsageValue() {
    try {
      // let usage: number = hidebug.getCpuUsage()
      let usage: number = hidebug.getSystemCpuUsage() //换成整个系统的占用率

      if (usage <= 1) {
        usage = usage * 100
      }

      if (usage < 0) {
        usage = 0
      }
      if (usage > 100) {
        usage = 100
      }

      this.cpuUsage = usage.toFixed(1) + '%'
      this.pushCpuLoadValue(Math.round(usage))
    } catch (_) {
      this.cpuUsage = '--'
    }
  }

  private refreshMemoryUsageValue() {
    try {
      let mem = hidebug.getSystemMemInfo()
      let totalMb: number = Number(mem.totalMem / 1024n);
      let usedMb: number = Number((mem.totalMem - mem.availableMem) / 1024n);

      if (usedMb < 0) {
        usedMb = 0
      }

      this.memoryUsage = usedMb.toFixed(0) + ' MB / ' + totalMb.toFixed(0) + ' MB'
    } catch (_) {
      this.memoryUsage = '--'
    }
  }

  private pushCpuLoadValue(value: number) {
    let safeValue: number = value

    if (safeValue < 8) {
      safeValue = 8
    }
    if (safeValue > 100) {
      safeValue = 100
    }

    this.cpuLoadList.push(safeValue)
    if (this.cpuLoadList.length > 16) {
      this.cpuLoadList.shift()
    }
  }

  private initCameraSnapshot() {
    try {
      let hostContext: common.UIAbilityContext = this.getUIContext().getHostContext() as common.UIAbilityContext
      this.cameraManager = camera.getCameraManager(hostContext)

      if (this.cameraManager === null) {
        this.cameraIsOnline = false
        this.cameraOnlineText = '离线'
        this.cameraResolution = '--'
        this.cameraFrameRate = '--'
        this.cameraWorkMode = '未启动'
        this.cameraHasException = true

        return
      }

      let cameraArray: Array<camera.CameraDevice> = this.cameraManager.getSupportedCameras()
      if (cameraArray.length === 0) {
        this.cameraIsOnline = false
        this.cameraOnlineText = '离线'
        this.cameraResolution = '--'
        this.cameraFrameRate = '--'
        this.cameraWorkMode = '未启动'
        this.cameraHasException = true
        return
      }

      this.cameraIsOnline = true
      this.cameraOnlineText = '在线'
      this.cameraHasException = false

      let selectedCamera: camera.CameraDevice = cameraArray[0]
      let outputCapability = this.cameraManager.getSupportedOutputCapability(
        selectedCamera,
        camera.SceneMode.NORMAL_VIDEO
      )

      if (outputCapability.previewProfiles.length > 0) {
        let previewProfile = outputCapability.previewProfiles[0]
        this.cameraResolution = previewProfile.size.width + ' × ' + previewProfile.size.height
        this.cameraFrameRate = '默认帧率'
        this.cameraWorkMode = '普通预览'
      } else {
        this.cameraResolution = '--'
        this.cameraFrameRate = '--'
        this.cameraWorkMode = '普通预览'
      }
    } catch (_) {
      this.cameraIsOnline = false
      this.cameraOnlineText = '离线'
      this.cameraResolution = '--'
      this.cameraFrameRate = '--'
      this.cameraWorkMode = '未启动'
      this.cameraHasException = true
    }
  }

  private getCpuUsageNumber(): number {
    const value: number = Number(this.cpuUsage.replace('%', ''))
    if (!isFinite(value) || value < 0) {
      return 0
    }
    return value
  }

  private getSystemHealthText(): string {
    const usage: number = this.getCpuUsageNumber()
    if (!this.cameraIsOnline || this.cameraHasException) {
      return '需关注'
    }
    if (usage >= 80) {
      return '负载偏高'
    }
    return '运行稳定'
  }

  private getSystemHealthColor(): string {
    const usage: number = this.getCpuUsageNumber()
    if (!this.cameraIsOnline || this.cameraHasException || usage >= 80) {
      return '#E88652'
    }
    return '#1C9767'
  }

  private getOpsSuggestion(): string {
    if (!this.cameraIsOnline) {
      return '建议检查摄像头连接与授权状态'
    }
    if (this.cameraHasException) {
      return '采集异常，建议重启采集链路'
    }
    if (this.getCpuUsageNumber() >= 80) {
      return 'CPU负载偏高，建议降低并发频率'
    }
    return '系统状态良好，可持续运行'
  }

  private cpuBarColor(value: number): string {
    if (value >= 85) {
      return '#E39B63'
    }
    if (value >= 60) {
      return '#8BCF8C'
    }
    return '#67C792'
  }

  @Builder
  private buildAmbientBackground() {
    Stack() {
      Row()
        .width(360)
        .height(360)
        .borderRadius(180)
        .backgroundColor('#DDEFE3')
        .opacity(0.75)
        .position({ x: -90 + this.ambientShift, y: -110 })

      Row()
        .width(320)
        .height(320)
        .borderRadius(160)
        .backgroundColor('#E6F6EC')
        .opacity(0.9)
        .position({ x: 820 - this.ambientShift, y: 420 })

      Row()
        .width(220)
        .height(220)
        .borderRadius(110)
        .backgroundColor('#F3FBF6')
        .opacity(0.9)
        .position({ x: 540, y: -70 })
    }
    .width('100%')
    .height('100%')
  }

  @Builder
  private buildRuntimeRibbon() {
    Row({ space: 10 }) {
      this.runtimeTag('系统健康', this.getSystemHealthText(), this.getSystemHealthColor(), '#F7FCF9')
      this.runtimeTag('采集状态', this.cameraHasException ? '异常' : '正常', this.cameraHasException ? '#D9485F' : '#1C9767', '#FFFFFF')
      this.runtimeTag('输入源', this.cameraInputSource, '#2E8E68', '#FFFFFF')
      this.runtimeTag('CPU', this.cpuUsage, '#1C9767', '#FFFFFF')
    }
    .width('100%')
    .padding({ left: 4, right: 4 })
  }

  @Builder
  private runtimeTag(title: string, value: string, valueColor: string, bgColor: string) {
    Column({ space: 4 }) {
      Text(title)
        .fontSize(11)
        .fontColor('#6D8479')
        .maxLines(1)

      Text(value)
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor(valueColor)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .layoutWeight(1)
    .padding({ left: 12, right: 12, top: 8, bottom: 8 })
    .backgroundColor(bgColor)
    .borderRadius(14)
    .border({ width: 1, color: '#E1EFE6' })
    .alignItems(HorizontalAlign.Start)
  }


  @Builder
  private pageHeader() {
    Row() {
      Row({ space: 12 }) {
        Image($r('app.media.a1'))
          .width(40)
          .height(40)
          .borderRadius(12)
          .objectFit(ImageFit.Cover)
          .border({ width: 1, color: '#D4EAD8' })

        Column({ space: 2 }) {
          Text('HarmonyOS 产品能效标签与缺陷检测系统')
            .fontSize(30)
            .fontWeight(FontWeight.Bold)
            .fontColor('#0F5A43')

          Text('系统控制台 · 设备状态与性能监控')
            .fontSize(13)
            .fontColor('#6A8478')
        }
        .alignItems(HorizontalAlign.Start)
      }

      Blank()

      Row({ space: 12 }) {
        Button('退出')
          .width(96)
          .height(40)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor('#FFFFFF')
          .backgroundColor('#E05A5A')
          .borderRadius(18)
          .shadow({
            radius: 12,
            color: '#26E05A5A',
            offsetX: 0,
            offsetY: 6
          })
          .onClick(() => {
            this.showExitConfirmDialog()
          })

        Column({ space: 6 }) {
          Text(this.currentTime)
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor('#3E5B50')

          Text(this.systemStatus)
            .fontSize(14)
            .fontColor('#1C9767')
        }
        .alignItems(HorizontalAlign.End)
      }
    }
    .width('100%')
    .padding({ left: 24, right: 24, top: 20, bottom: 20 })
    .backgroundColor('#FFFFFF')
    .borderRadius(24)
    .border({ width: 1, color: '#E4F1E8' })
    .shadow({
      radius: 16,
      color: '#160E4C37',
      offsetX: 0,
      offsetY: 8
    })
    .scale({ x: this.headerGlow, y: this.headerGlow })
  }



  @Builder
  private cpuInfoCard() {
    Column({ space: 18 }) {
      Row() {
        Text('CPU信息')
          .fontSize(24)
          .fontWeight(FontWeight.Bold)
          .fontColor('#125543')

        Blank()

        Row() {
          Text(this.cpuModel)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor('#1C9767')
            .maxLines(1)
        }
        .padding({ left: 12, right: 12, top: 6, bottom: 6 })
        .backgroundColor('#EDF9F1')
        .borderRadius(14)
        .border({ width: 1, color: '#D7EFDF' })

      }
      .width('100%')

      Row({ space: 12 }) {
        this.cpuMetricItem('占用率', this.cpuUsage, '#125543')
        this.cpuMetricItem('内存占用', this.memoryUsage, '#125543')
      }
      .width('100%')

      Column({ space: 10 }) {
        Row() {
          Text('动态负载曲线')
            .fontSize(18)
            .fontWeight(FontWeight.Medium)
            .fontColor('#2E4C42')

          Blank()

          Text('实时')
            .fontSize(14)
            .fontColor('#1C9767')
        }
        .width('100%')

        Row({ space: 6 }) {
          ForEach(this.cpuLoadList, (item: number) => {
            Column()
              .layoutWeight(1)
              .height(item + 18)
              .backgroundColor(this.cpuBarColor(item))
              .borderRadius(8)
          })
        }
        .width('100%')
        .height(106)
        .alignItems(VerticalAlign.Bottom)
        .padding({ left: 10, right: 10, top: 10, bottom: 10 })
        .backgroundColor('#F8FCF9')
        .borderRadius(16)
        .border({ width: 1, color: '#EDF6F0' })
      }
      .width('100%')

    }
    .layoutWeight(1)
    .height(332)
    .padding(22)
    .backgroundColor('#FFFFFF')
    .borderRadius(24)
    .border({ width: 1, color: '#E4F1E8' })
    .shadow({
      radius: 14,
      color: '#14000000',
      offsetX: 0,
      offsetY: 6
    })
    .alignItems(HorizontalAlign.Start)
  }
  @Builder
  private cpuMetricItem(title: string, value: string, dotColor: string) {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        Row()
          .width(12)
          .height(12)
          .borderRadius(6)
          .backgroundColor(dotColor)

        Text(title)
          .fontSize(16)
          .fontColor('#5D756B')
          .maxLines(1)
      }

      Text(value)
        .fontSize(20)
        .fontWeight(FontWeight.Bold)
        .fontColor('#125543')
        .maxLines(1)
    }
    .layoutWeight(1)
    .height(84)
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .backgroundColor('#F8FCF9')
    .borderRadius(18)
    .border({ width: 1, color: '#EDF6F0' })
    .shadow({
      radius: 10,
      color: '#0D0E4C37',
      offsetX: 0,
      offsetY: 3
    })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  private cameraStatusCard() {
    Column({ space: 18 }) {
      Row() {
        Text('摄像头状态')
          .fontSize(24)
          .fontWeight(FontWeight.Bold)
          .fontColor('#125543')

        Blank()

        Row() {
          Text(this.cameraOnlineText)
            .fontSize(14)
            .fontWeight(FontWeight.Medium)
            .fontColor(this.cameraIsOnline ? '#1C9767' : '#D9485F')
        }
        .padding({ left: 12, right: 12, top: 6, bottom: 6 })
        .backgroundColor(this.cameraIsOnline ? '#EDF9F1' : '#FFF1F3')
        .borderRadius(14)
        .border({
          width: 1,
          color: this.cameraIsOnline ? '#D7EFDF' : '#FFD6DC'
        })
      }
      .width('100%')

      Row({ space: 12 }) {
        this.cpuMetricItem('分辨率', this.cameraResolution, '#125543')
        this.cpuMetricItem('帧率', this.cameraFrameRate, '#125543')
      }
      .width('100%')


      Column({ space: 10 }) {
        Row() {
          Text('设备状态概览')
            .fontSize(18)
            .fontWeight(FontWeight.Medium)
            .fontColor('#2E4C42')
        }
        .width('100%')

        Column({ space: 10 }) {
          Row() {
            Text('输入源')
              .fontSize(16)
              .fontWeight(FontWeight.Medium)
              .fontColor('#2E4C42')

            Blank()

            Row() {
              Text(this.cameraInputSource)
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor('#1C9767')
                .maxLines(1)
            }
            .padding({ left: 12, right: 12, top: 6, bottom: 6 })
            .backgroundColor('#EDF9F1')
            .borderRadius(14)
            .border({ width: 1, color: '#D7EFDF' })
          }
          .width('100%')

          Row({ space: 12 }) {
            this.cameraStatusTag('在线状态', this.cameraIsOnline ? '正常' : '离线', this.cameraIsOnline)
            this.cameraStatusTag('采集状态', this.cameraHasException ? '异常' : '正常', !this.cameraHasException)
            this.cameraStatusTag('模式', this.cameraWorkMode, true)
          }
          .width('100%')
        }
        .width('100%')
        .height(106)
        .padding({ left: 14, right: 14, top: 10, bottom: 10 })
        .backgroundColor('#F8FCF9')
        .borderRadius(16)
        .border({ width: 1, color: '#EDF6F0' })
      }
      .width('100%')
    }
    .layoutWeight(1)
    .height(332)
    .padding(22)
    .backgroundColor('#FFFFFF')
    .borderRadius(24)
    .border({ width: 1, color: '#E4F1E8' })
    .shadow({
      radius: 14,
      color: '#14000000',
      offsetX: 0,
      offsetY: 6
    })
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  private cameraStatusTag(title: string, value: string, normal: boolean) {
    Column({ space: 6 }) {
      Text(title)
        .fontSize(13)
        .fontColor('#7A8F86')

      Row() {
        Text(value)
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor(normal ? '#1C9767' : '#D9485F')
          .maxLines(1)
      }
      .padding({ left: 10, right: 10, top: 4, bottom: 4 })
      .backgroundColor(normal ? '#EDF9F1' : '#FFF1F3')
      .borderRadius(12)
      .border({
        width: 1,
        color: normal ? '#D7EFDF' : '#FFD6DC'
      })
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  private operationInsightCard() {
    Column({ space: 14 }) {
      Row() {
        Text('运行洞察')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor('#125543')

        Blank()

        Text('智能建议')
          .fontSize(13)
          .fontColor('#1C9767')
      }
      .width('100%')

      Row({ space: 12 }) {
        this.insightItem('系统健康', this.getSystemHealthText(), this.getSystemHealthColor())
        this.insightItem('采集输入', this.cameraInputSource, '#2E8E68')
        this.insightItem('当前建议', this.getOpsSuggestion(), '#4D6B5F')
      }
      .width('100%')
    }
    .width('100%')
    .padding(20)
    .backgroundColor('#FFFFFF')
    .borderRadius(22)
    .border({ width: 1, color: '#E4F1E8' })
    .shadow({
      radius: 12,
      color: '#12000000',
      offsetX: 0,
      offsetY: 5
    })
  }

  @Builder
  private insightItem(title: string, value: string, valueColor: string) {
    Column({ space: 6 }) {
      Text(title)
        .fontSize(13)
        .fontColor('#70887D')
        .maxLines(1)

      Text(value)
        .fontSize(16)
        .fontWeight(FontWeight.Medium)
        .fontColor(valueColor)
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .layoutWeight(1)
    .height(84)
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .backgroundColor('#F8FCF9')
    .borderRadius(16)
    .border({ width: 1, color: '#EDF6F0' })
    .alignItems(HorizontalAlign.Start)
    .justifyContent(FlexAlign.Center)
  }

}
