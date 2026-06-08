import { CoreOverviewPage } from './CoreOverviewPage'
import { ReportPages } from './ReportPages'
import { DefectAnalysisModule } from './DefectAnalysisModule'
import { DeviceOperationModule } from './DeviceOperationModule'
import { GreenLinkModule } from './GreenLinkModule'

class BottomTabItem {
  title: string
  icon: string

  constructor(title: string, icon: string) {
    this.title = title
    this.icon = icon
  }
}

class ModuleInfoItem {
  title: string
  desc: string

  constructor(title: string, desc: string) {
    this.title = title
    this.desc = desc
  }
}

@Component
export struct DataReportsDashboardModule {
  @State private currentIndex: number = 1
  @State private cloudOffsetX: number = -8
  @State private leafOffsetY: number = 0
  @State private pageOpacity: number = 1
  @State private pageScale: number = 1

  private tabList: BottomTabItem[] = [
    new BottomTabItem('核心总览', '📊'),
    new BottomTabItem('报告生成', '📄'),
    new BottomTabItem('缺陷分析', '🔍'),
    new BottomTabItem('设备运维', '⚙️'),
    new BottomTabItem('绿色联动', '🌿')
  ]

  private moduleInfoList: ModuleInfoItem[] = [
    new ModuleInfoItem('核心总览', '一眼看清整体质量、缺陷重点与系统运行状态'),
    new ModuleInfoItem('报告生成', '一键生成、导出并管理检测批次报告'),
    new ModuleInfoItem('缺陷分析', '聚焦缺陷趋势、分类占比与优化建议'),
    new ModuleInfoItem('设备运维', '监控设备状态、性能指标与告警恢复情况'),
    new ModuleInfoItem('绿色联动', '联动能效等级、绿色指标与生产表现')
  ]

  aboutToAppear(): void {
    animateTo(
      {
        duration: 2600,
        curve: Curve.EaseInOut,
        iterations: -1,
        playMode: PlayMode.Alternate
      },
      () => {
        this.cloudOffsetX = 10
        this.leafOffsetY = -6
      }
    )
  }

  private switchTab(index: number): void {
    if (this.currentIndex === index) {
      return
    }

    this.pageOpacity = 0.78
    this.pageScale = 0.985

    animateTo(
      {
        duration: 220,
        curve: Curve.EaseOut
      },
      () => {
        this.currentIndex = index
        this.pageOpacity = 1
        this.pageScale = 1
      }
    )
  }

  private getCurrentTitle(): string {
    return this.moduleInfoList[this.currentIndex].title
  }

  private getCurrentDesc(): string {
    return this.moduleInfoList[this.currentIndex].desc
  }

  @Builder
  private buildWelcomeHeader(): void {
    Stack() {
      Text('☁️')
        .fontSize(30)
        .position({ x: 36, y: 18 })
        .translate({ x: this.cloudOffsetX, y: 0 })

      Text('🍃')
        .fontSize(18)
        .position({ x: 170, y: 30 })
        .translate({ x: 0, y: this.leafOffsetY })

      Column({ space: 8 }) {
        Text('欢迎来到数据中心')
          .fontSize(28)
          .fontWeight(FontWeight.Bold)
          .fontColor('#125543')

        Text('核心总览模块 · 一眼看清整体质量与系统状态')
          .fontSize(13)
          .fontColor('#6B8C78')

        Row({ space: 10 }) {
          this.buildTag('工业检测')
          this.buildTag('数据总览')
          this.buildTag('绿色生产')
        }
      }
      .alignItems(HorizontalAlign.Start)
      .padding({ left: 24, top: 18 })
    }
    .width('100%')
    .height(154)
    .backgroundColor('#F6FBF8')
    .borderRadius(26)
    .margin({ left: 18, right: 18, top: 14, bottom: 8 })
  }

  @Builder
  private buildTopBar(): void {
    Row() {
      Column({ space: 6 }) {
        Text(this.getCurrentTitle())
          .fontSize(26)
          .fontWeight(FontWeight.Bold)
          .fontColor('#154F3E')

        Text(this.getCurrentDesc())
          .fontSize(13)
          .fontColor('#6D8A7B')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })
      }
      .alignItems(HorizontalAlign.Start)

      Blank()
    }
    .width('100%')
    .height(96)
    .padding({ left: 22, right: 22, top: 12, bottom: 12 })
    .alignItems(VerticalAlign.Center)
    .margin({ left: 18, right: 18, top: 14, bottom: 10 })
    .backgroundColor('#F6FBF8')
    .borderRadius(26)
  }

  @Builder
  private buildTag(textValue: string): void {
    Row() {
      Text(textValue)
        .fontSize(12)
        .fontColor('#4F6F61')
    }
    .padding({ left: 12, right: 12, top: 6, bottom: 6 })
    .backgroundColor('#FFFFFF')
    .borderRadius(12)
  }

  @Builder
  private buildPageContainer(): void {
    Stack() {
      if (this.currentIndex === 0) {
        CoreOverviewPage()
      } else if (this.currentIndex === 1) {
        ReportPages()
      } else if (this.currentIndex === 2) {
        DefectAnalysisModule()
      } else if (this.currentIndex === 3) {
        DeviceOperationModule()
      } else {
        GreenLinkModule()
      }
    }
    .layoutWeight(1)
    .width('100%')
    .opacity(this.pageOpacity)
    .scale({ x: this.pageScale, y: this.pageScale })
  }

  @Builder
  private buildTabItem(item: BottomTabItem, index: number): void {
    Column({ space: 4 }) {
      if (this.currentIndex === index) {
        Row()
          .width(26)
          .height(4)
          .backgroundColor('#1C9767')
          .borderRadius(2)
      } else {
        Blank()
          .width(26)
          .height(4)
      }

      Row({ space: 8 }) {
        Text(item.icon)
          .fontSize(this.currentIndex === index ? 20 : 18)

        Text(item.title)
          .fontSize(this.currentIndex === index ? 14 : 13)
          .fontWeight(this.currentIndex === index ? FontWeight.Medium : FontWeight.Regular)
          .fontColor(this.currentIndex === index ? '#1C9767' : '#70897C')
      }
      .padding({ left: 14, right: 14, top: 10, bottom: 10 })
      .backgroundColor(this.currentIndex === index ? '#F1FAF5' : 'rgba(0,0,0,0)')
      .borderRadius(18)
    }
    .onClick(() => {
      this.switchTab(index)
    })
  }

  @Builder
  private buildBottomTabBar(): void {
    Row() {
      ForEach(
        this.tabList,
        (item: BottomTabItem, index: number) => {
          this.buildTabItem(item, index)
        },
        (item: BottomTabItem) => item.title
      )
    }
    .width('100%')
    .height(78)
    .padding({ left: 18, right: 18 })
    .justifyContent(FlexAlign.SpaceAround)
    .alignItems(VerticalAlign.Center)
    .backgroundColor('rgba(255,255,255,0.96)')
    .borderRadius({ topLeft: 28, topRight: 28 })
  }

  build(): void {
    Column() {
      if (this.currentIndex === 0) {
        this.buildWelcomeHeader()
      } else {
        this.buildTopBar()
      }

      this.buildPageContainer()
      this.buildBottomTabBar()
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F3F8F5')
  }
}