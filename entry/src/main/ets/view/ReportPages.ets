import { QualityDataHub, ReportSnapshot } from '../util/QualityDataHub'

class ReportActionItem {
  title: string
  icon: string
  primary: boolean

  constructor(title: string, icon: string, primary: boolean) {
    this.title = title
    this.icon = icon
    this.primary = primary
  }
}

class HistoryReportItem {
  name: string
  time: string
  tag: string

  constructor(name: string, time: string, tag: string) {
    this.name = name
    this.time = time
    this.tag = tag
  }
}

class ReportSectionItem {
  title: string
  desc: string
  status: string

  constructor(title: string, desc: string, status: string) {
    this.title = title
    this.desc = desc
    this.status = status
  }
}

class MiniStatItem {
  title: string
  value: string

  constructor(title: string, value: string) {
    this.title = title
    this.value = value
  }
}

@Component
export struct ReportPages {
  @State private dotScale: number = 1
  @StorageLink('qualityDataRefresh') @Watch('onQualityDataRefreshChange') qualityDataRefresh: number = 0
  @State private batchTitle: string = '检测批次报告 --'
  @State private batchNo: string = '#--'
  @State private statusText: string = '待数据'
  @State private formatText: string = 'PDF / Excel'
  @State private lastUpdatedText: string = '暂无'

  private actionList: ReportActionItem[] = [
    new ReportActionItem('生成报告', '📊', true),
    new ReportActionItem('导出 Excel', '📎', false)
  ]

  @State private historyList: HistoryReportItem[] = [
    new HistoryReportItem('暂无历史报告', '等待数据', '--')
  ]

  @State private sectionList: ReportSectionItem[] = []

  @State private statList: MiniStatItem[] = [
    new MiniStatItem('待生成', '0'),
    new MiniStatItem('已归档', '0'),
    new MiniStatItem('本月导出', '0')
  ]

  aboutToAppear(): void {
    animateTo(
      {
        duration: 1800,
        curve: Curve.EaseInOut,
        iterations: -1,
        playMode: PlayMode.Alternate
      },
      () => {
        this.dotScale = 1.15
      }
    )
    this.loadReportSnapshot()
  }

  onQualityDataRefreshChange(): void {
    this.loadReportSnapshot()
  }

  private async loadReportSnapshot(): Promise<void> {
    try {
      const snapshot: ReportSnapshot = await QualityDataHub.getInstance().getReportSnapshot('all')
      this.applyReportSnapshot(snapshot)
    } catch (error) {
      console.error('Failed to load report snapshot:', error)
    }
  }

  private applyReportSnapshot(snapshot: ReportSnapshot): void {
    this.batchTitle = snapshot.batchTitle
    this.batchNo = snapshot.batchNo
    this.statusText = snapshot.statusText
    this.formatText = snapshot.formatText
    this.lastUpdatedText = snapshot.lastUpdatedText

    const sections: ReportSectionItem[] = []
    for (let i = 0; i < snapshot.sectionList.length; i++) {
      const item = snapshot.sectionList[i]
      sections.push(new ReportSectionItem(item.title, item.desc, item.status))
    }
    this.sectionList = sections

    const histories: HistoryReportItem[] = []
    for (let i = 0; i < snapshot.historyReports.length; i++) {
      const item = snapshot.historyReports[i]
      histories.push(new HistoryReportItem(item.name, item.time, item.tag))
    }
    this.historyList = histories.length > 0 ? histories : [new HistoryReportItem('暂无历史报告', '等待数据', '--')]

    const stats: MiniStatItem[] = []
    for (let i = 0; i < snapshot.statList.length; i++) {
      const item = snapshot.statList[i]
      stats.push(new MiniStatItem(item.title, item.value))
    }
    this.statList = stats.length > 0
      ? stats
      : [
        new MiniStatItem('待生成', '0'),
        new MiniStatItem('已归档', '0'),
        new MiniStatItem('本月导出', '0')
      ]
  }

  @Builder
  private buildPageHeader(): void {
    Row() {
      Row({ space: 12 }) {
        Stack() {
          Row()
            .width(50)
            .height(50)
            .backgroundColor('#EEF8F2')
            .borderRadius(16)

          Text('📄')
            .fontSize(24)
        }
        .width(50)
        .height(50)

        Column({ space: 4 }) {
          Text(this.batchTitle)
            .fontSize(25)
            .fontWeight(FontWeight.Bold)
            .fontColor('#154F3E')

          Text('已整合标签校验、缺陷结果、趋势信息与建议内容')
            .fontSize(13)
            .fontColor('#6D8A7B')
        }
        .alignItems(HorizontalAlign.Start)
      }

      Blank()

      Row({ space: 10 }) {
        ForEach(
          this.actionList,
          (item: ReportActionItem) => {
            this.buildTopActionButton(item)
          },
          (item: ReportActionItem) => item.title
        )
      }
    }
    .width('100%')
    .padding({ left: 20, right: 20, top: 18, bottom: 18 })
    .backgroundColor('#FFFFFF')
    .borderRadius(24)
    .shadow({
      radius: 14,
      color: '#12000000',
      offsetX: 0,
      offsetY: 8
    })
  }

  @Builder
  private buildTopActionButton(item: ReportActionItem): void {
    Row({ space: 8 }) {
      Text(item.icon)
        .fontSize(15)

      Text(item.title)
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor(item.primary ? '#FFFFFF' : '#1C9767')
    }
    .height(40)
    .padding({ left: 18, right: 18 })
    .backgroundColor(item.primary ? '#1C9767' : '#ECF8F3')
    .borderRadius(14)
  }

  @Builder
  private buildStatusOverviewBar(): void {
    Row({ space: 12 }) {
      this.buildOverviewPill('当前状态', this.statusText, true)
      this.buildOverviewPill('输出格式', this.formatText, false)
      this.buildOverviewPill('批次编号', this.batchNo, false)
      this.buildOverviewPill('最近更新', this.lastUpdatedText, false)
    }
    .width('100%')
  }

  @Builder
  private buildOverviewPill(title: string, value: string, highlight: boolean): void {
    Column({ space: 4 }) {
      Text(title)
        .fontSize(11)
        .fontColor('#8AA194')

      if (highlight) {
        Row({ space: 8 }) {
          Row()
            .width(8)
            .height(8)
            .backgroundColor('#1C9767')
            .borderRadius(4)
            .scale({ x: this.dotScale, y: this.dotScale })

          Text(value)
            .fontSize(16)
            .fontWeight(FontWeight.Bold)
            .fontColor('#1C9767')
        }
      } else {
        Text(value)
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor('#154F3E')
      }
    }
    .layoutWeight(1)
    .padding({ left: 14, right: 14, top: 12, bottom: 12 })
    .backgroundColor('#FFFFFF')
    .borderRadius(18)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  private buildLeftMainPanel(): void {
    Column({ space: 16 }) {
      this.buildMainWorkspaceCard()
      this.buildSectionPanel()
    }
    .width('68%')
  }

  @Builder
  private buildMainWorkspaceCard(): void {
    Column({ space: 16 }) {
      Row() {
        Row({ space: 12 }) {
          Stack() {
            Row()
              .width(56)
              .height(56)
              .backgroundColor('#EEF8F2')
              .borderRadius(18)

            Text('🗂️')
              .fontSize(24)
          }
          .width(56)
          .height(56)

          Column({ space: 4 }) {
            Text('主报告工作台')
              .fontSize(20)
              .fontWeight(FontWeight.Bold)
              .fontColor('#154F3E')

            Text('当前批次报告已完成内容聚合，可直接生成与导出')
              .fontSize(13)
              .fontColor('#6D8A7B')
          }
          .alignItems(HorizontalAlign.Start)
        }

        Blank()

        Column({ space: 8 }) {
          Row({ space: 8 }) {
            Row()
              .width(8)
              .height(8)
              .backgroundColor('#1C9767')
              .borderRadius(4)
              .scale({ x: this.dotScale, y: this.dotScale })

            Text(this.statusText)
              .fontSize(12)
              .fontColor('#1C9767')
          }
          .padding({ left: 10, right: 10, top: 6, bottom: 6 })
          .backgroundColor('#ECF8F3')
          .borderRadius(12)

          Text(`批次 ${this.batchNo}`)
            .fontSize(12)
            .fontColor('#8AA194')
        }
        .alignItems(HorizontalAlign.End)
      }
      .width('100%')
      .alignItems(VerticalAlign.Center)

      Row({ space: 12 }) {
        this.buildMiniHeadStat('报告模块', `${this.sectionList.length} 项`)
        this.buildMiniHeadStat('输出格式', this.formatText)
        this.buildMiniHeadStat('最近更新', this.lastUpdatedText)
      }
      .width('100%')
    }
    .width('100%')
    .padding(22)
    .backgroundColor('#FFFFFF')
    .borderRadius(24)
    .shadow({
      radius: 14,
      color: '#12000000',
      offsetX: 0,
      offsetY: 8
    })
  }

  @Builder
  private buildMiniHeadStat(title: string, value: string): void {
    Column({ space: 6 }) {
      Text(title)
        .fontSize(12)
        .fontColor('#8AA194')

      Text(value)
        .fontSize(20)
        .fontWeight(FontWeight.Bold)
        .fontColor('#154F3E')
    }
    .layoutWeight(1)
    .padding(16)
    .backgroundColor('#F7FBF8')
    .borderRadius(18)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  private buildSectionPanel(): void {
    Column({ space: 14 }) {
      Row() {
        Text('报告内容结构')
          .fontSize(19)
          .fontWeight(FontWeight.Bold)
          .fontColor('#154F3E')

        Blank()

        Text(`${this.sectionList.length} 个已纳入模块`)
          .fontSize(12)
          .fontColor('#8AA194')
      }
      .width('100%')

      Column({ space: 12 }) {
        ForEach(
          this.sectionList,
          (item: ReportSectionItem, index: number) => {
            this.buildReportFlowCard(item, index)
          },
          (item: ReportSectionItem) => item.title
        )
      }
      .width('100%')
    }
    .width('100%')
    .padding(22)
    .backgroundColor('#FFFFFF')
    .borderRadius(24)
    .shadow({
      radius: 14,
      color: '#12000000',
      offsetX: 0,
      offsetY: 8
    })
  }

  @Builder
  private buildReportFlowCard(item: ReportSectionItem, index: number): void {
    Row({ space: 14 }) {
      Column() {
        Text(`${index + 1}`)
          .fontSize(14)
          .fontWeight(FontWeight.Bold)
          .fontColor('#FFFFFF')
      }
      .width(30)
      .height(30)
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
      .backgroundColor('#1C9767')
      .borderRadius(15)

      Column({ space: 4 }) {
        Text(item.title)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor('#244B3D')

        Text(item.desc)
          .fontSize(12)
          .fontColor('#7B9487')
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Text(item.status)
        .fontSize(12)
        .fontColor('#1C9767')
        .padding({ left: 10, right: 10, top: 6, bottom: 6 })
        .backgroundColor('#EEF8F2')
        .borderRadius(12)
    }
    .width('100%')
    .padding({ left: 16, right: 16, top: 16, bottom: 16 })
    .backgroundColor('#F8FCF9')
    .borderRadius(18)
  }

  @Builder
  private buildRightPanel(): void {
    Column({ space: 16 }) {
      this.buildHistoryPanel()
      this.buildRightStatPanel()
    }
    .width('32%')
  }

  @Builder
  private buildHistoryPanel(): void {
    Column({ space: 16 }) {
      Row() {
        Text('历史报告')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor('#154F3E')

        Blank()

        Text('最近 3 条')
          .fontSize(12)
          .fontColor('#8AA194')
      }
      .width('100%')

      Column({ space: 10 }) {
        ForEach(
          this.historyList,
          (item: HistoryReportItem) => {
            this.buildHistoryItem(item)
          },
          (item: HistoryReportItem) => item.name
        )
      }
      .width('100%')
    }
    .width('100%')
    .padding(20)
    .backgroundColor('#FFFFFF')
    .borderRadius(24)
    .shadow({
      radius: 14,
      color: '#12000000',
      offsetX: 0,
      offsetY: 8
    })
  }

  @Builder
  private buildHistoryItem(item: HistoryReportItem): void {
    Row() {
      Column({ space: 4 }) {
        Text(item.name)
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor('#244B3D')
          .maxLines(1)
          .textOverflow({ overflow: TextOverflow.Ellipsis })

        Text(item.time)
          .fontSize(12)
          .fontColor('#7B9487')
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Row() {
        Text(item.tag)
          .fontSize(12)
          .fontColor('#1C9767')
      }
      .padding({ left: 10, right: 10, top: 6, bottom: 6 })
      .backgroundColor('#ECF8F3')
      .borderRadius(12)
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 14, bottom: 14 })
    .backgroundColor('#F9FCFA')
    .borderRadius(16)
  }

  @Builder
  private buildRightStatPanel(): void {
    Column({ space: 12 }) {
      Text('当前输出概览')
        .fontSize(18)
        .fontWeight(FontWeight.Bold)
        .fontColor('#154F3E')

      Row({ space: 10 }) {
        ForEach(
          this.statList,
          (item: MiniStatItem) => {
            this.buildSideStatCard(item)
          },
          (item: MiniStatItem) => item.title
        )
      }
      .width('100%')

      Text('系统支持批次检测报告的生成、导出与归档，当前报告结构完整，可直接进入输出流程。')
        .fontSize(13)
        .lineHeight(22)
        .fontColor('#6D8A7B')
        .padding(14)
        .backgroundColor('#F7FBF8')
        .borderRadius(16)
    }
    .width('100%')
    .padding(20)
    .backgroundColor('#FFFFFF')
    .borderRadius(24)
    .shadow({
      radius: 14,
      color: '#12000000',
      offsetX: 0,
      offsetY: 8
    })
  }

  @Builder
  private buildSideStatCard(item: MiniStatItem): void {
    Column({ space: 6 }) {
      Text(item.title)
        .fontSize(11)
        .fontColor('#8AA194')

      Text(item.value)
        .fontSize(21)
        .fontWeight(FontWeight.Bold)
        .fontColor('#154F3E')
    }
    .layoutWeight(1)
    .padding({ top: 14, bottom: 14, left: 10, right: 10 })
    .backgroundColor('#F7FBF8')
    .borderRadius(16)
    .alignItems(HorizontalAlign.Center)
  }

  build(): void {
    Scroll() {
      Column({ space: 16 }) {
        this.buildPageHeader()
        this.buildStatusOverviewBar()

        Row({ space: 16 }) {
          this.buildLeftMainPanel()
          this.buildRightPanel()
        }
        .width('100%')
        .alignItems(VerticalAlign.Top)

        Blank()
          .height(84)
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 10, bottom: 0 })
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
    .backgroundColor('#F3F8F5')
  }
}
