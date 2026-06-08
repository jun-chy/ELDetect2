import { ImageDetection } from '../view/ImageDetection'
import { RealTimeMonitoringVideo } from './RealTimeMonitoringVideo'
import { RealTimeMonitoringCamera } from './RealTimeMonitoringCameraN'
import { MorandiGreenTheme } from '../common/MorandiGreenTheme'


enum MonitoringPage {
  CAMERA = 0,
  VIDEO = 1,
  IMAGE = 2
}

@Component
export struct RealTimeMonitoring {
  @State currentPage: MonitoringPage = MonitoringPage.CAMERA

  // 摄像头页共享状态
  @State cameraLayout: number = 1
  @State cameraOnlineCount: number = 0
  @State cameraClearSignal: number = 0

  // 视频页共享状态
  @State videoDetecting: boolean = false
 @State videoLoaded: boolean = false


  private getPageActiveBg(page: MonitoringPage): string {
    switch (page) {
      case MonitoringPage.CAMERA:
        return MorandiGreenTheme.brandPrimaryDeep
      case MonitoringPage.VIDEO:
        return MorandiGreenTheme.success
      case MonitoringPage.IMAGE:
        return MorandiGreenTheme.accentSoft1
      default:
        return MorandiGreenTheme.brandPrimaryDeep
    }
  }


  private getPageActiveText(page: MonitoringPage): string {
    switch (page) {
      case MonitoringPage.CAMERA:
      case MonitoringPage.VIDEO:
      case MonitoringPage.IMAGE:
      default:
        return MorandiGreenTheme.white
    }
  }

  private getPageActiveLightBg(page: MonitoringPage): string {
    switch (page) {
      case MonitoringPage.CAMERA:
      case MonitoringPage.VIDEO:
      case MonitoringPage.IMAGE:
      default:
        return MorandiGreenTheme.bgHighlight
    }
  }


  private getPageMainColor(page: MonitoringPage): string {
    switch (page) {
      case MonitoringPage.CAMERA:
        return MorandiGreenTheme.brandPrimaryDeep
      case MonitoringPage.VIDEO:
        return MorandiGreenTheme.success
      case MonitoringPage.IMAGE:
        return MorandiGreenTheme.accentSoft1
      default:
        return MorandiGreenTheme.brandPrimaryDeep
    }
  }

  private getInactiveBg(): string {
    return MorandiGreenTheme.surfaceTag
  }

  private getInactiveText(): string {
    return MorandiGreenTheme.textSecondary
  }


  private isPageActive(page: MonitoringPage): boolean {
    return this.currentPage === page
  }

  private isCameraLayoutActive(layout: number): boolean {
    return this.currentPage === MonitoringPage.CAMERA && this.cameraLayout === layout
  }

  @Builder
  private buildCameraLayoutButton(title: string, layout: number) {
    Button(title)
      .type(ButtonType.Capsule)
      .height(32)
      .fontSize(14)
      .backgroundColor(
        this.isCameraLayoutActive(layout)
          ? this.getPageActiveBg(MonitoringPage.CAMERA)
          : this.getInactiveBg()
      )
      .fontColor(
        this.isCameraLayoutActive(layout)
          ? this.getPageActiveText(MonitoringPage.CAMERA)
          : this.getInactiveText()
      )
      .onClick(() => {
        this.currentPage = MonitoringPage.CAMERA
        this.cameraLayout = layout
      })
  }

  @Builder
  private buildPageButton(title: string, page: MonitoringPage) {
    Button(title)
      .type(ButtonType.Capsule)
      .height(32)
      .fontSize(14)
      .backgroundColor(
        this.isPageActive(page)
          ? this.getPageActiveBg(page)
          : this.getInactiveBg()
      )
      .fontColor(
        this.isPageActive(page)
          ? this.getPageActiveText(page)
          : this.getInactiveText()
      )
      .onClick(() => {
        this.currentPage = page
      })
  }

  @Builder
  buildTopBar(): void {
    Row() {
      Row({ space: 8 }) {
        this.buildCameraLayoutButton('单画面', 1)
        this.buildCameraLayoutButton('四画面', 4)
        this.buildCameraLayoutButton('九画面', 9)

        Divider()
          .vertical(true)
          .height(20)
          .color(MorandiGreenTheme.divider)


        this.buildPageButton('本地视频检测', MonitoringPage.VIDEO)
        this.buildPageButton('图片检测', MonitoringPage.IMAGE)
      }

      Blank()

      if (this.currentPage === MonitoringPage.CAMERA) {
        Row({ space: 16 }) {
          Row({ space: 4 }) {
            Circle({ width: 8, height: 8 })
              .fill(this.getPageMainColor(MonitoringPage.CAMERA))

            Text(`${this.cameraOnlineCount} 在线`)
              .fontColor(this.getPageMainColor(MonitoringPage.CAMERA))
              .fontSize(14)
              .fontWeight(FontWeight.Bold)
          }
          .padding({ left: 12, right: 12, top: 6, bottom: 6 })
          .backgroundColor(this.getPageActiveLightBg(MonitoringPage.CAMERA))
          .borderRadius(16)

          Button('清空窗口')
            .backgroundColor(MorandiGreenTheme.danger)

            .type(ButtonType.Capsule)
            .height(32)
            .fontSize(14)
            .onClick(() => {
              this.cameraClearSignal++
            })
        }
      } else if (this.currentPage === MonitoringPage.VIDEO) {
        Row({ space: 8 }) {
          Text(this.videoDetecting ? '运行中' : '未运行')
            .fontSize(12)
            .fontColor(
              this.videoDetecting
                ? this.getPageMainColor(MonitoringPage.VIDEO)
                : MorandiGreenTheme.textSecondary

            )
            .padding({ left: 10, right: 10, top: 4, bottom: 4 })
            .backgroundColor(
              this.videoDetecting
                ? this.getPageActiveLightBg(MonitoringPage.VIDEO)
                : MorandiGreenTheme.surfaceTag
            )
            .borderRadius(12)

          Text(this.videoLoaded ? '已加载视频' : '未选择视频')
            .fontSize(13)
            .fontColor(
              this.videoLoaded
                ? this.getPageMainColor(MonitoringPage.VIDEO)
                : MorandiGreenTheme.textMuted

            )
        }
      } else {
        Row({ space: 8 }) {
          Circle({ width: 8, height: 8 })
            .fill(this.getPageMainColor(MonitoringPage.IMAGE))

          Text('当前模式：图片检测')
            .fontSize(14)
            .fontColor(this.getPageMainColor(MonitoringPage.IMAGE))
            .fontWeight(FontWeight.Medium)
        }
        .padding({ left: 12, right: 12, top: 6, bottom: 6 })
        .backgroundColor(this.getPageActiveLightBg(MonitoringPage.IMAGE))
        .borderRadius(16)
      }
    }
    .width('100%')
    .padding(12)
    .backgroundColor(MorandiGreenTheme.softGlow)
    .borderRadius(12)
    .shadow({ radius: 8, color: 'rgba(0,0,0,0.05)', offsetY: 2 })
  }

  build() {
    Column({ space: 12 }) {
      this.buildTopBar()

      Column() {
        if (this.currentPage === MonitoringPage.IMAGE) {
          ImageDetection()
        } else if (this.currentPage === MonitoringPage.VIDEO) {
          RealTimeMonitoringVideo({
            isVideoDetecting: this.videoDetecting,
            hasVideoLoaded: this.videoLoaded
          })
        } else {
          RealTimeMonitoringCamera({
            currentLayout: this.cameraLayout,
            onlineCount: this.cameraOnlineCount,
            clearSignal: this.cameraClearSignal
          })
        }
      }
      .width('100%')
      .layoutWeight(1)
    }
    .width('100%')
    .height('100%')
    .padding(16)
    .backgroundColor(MorandiGreenTheme.bgLayer2)

  }
}