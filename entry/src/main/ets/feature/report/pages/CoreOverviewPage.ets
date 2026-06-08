import { ReportDataService } from '../services/reportService'
import { buildReportDashboard } from '../utils/reportDataUtils'
import { OverviewMetricCard, ReportDashboardViewModel } from '../types'

import { FriendlyStateWidget, OverviewMetricCardWidget } from '../components/ReportWidgets'

@Component
export struct ReportCoreOverviewPage {
  @State private loading: boolean = true
  @State private errorTip: string = ''
  @State private vm: ReportDashboardViewModel = buildReportDashboard([])

  aboutToAppear(): void {
    this.loadData()
  }

  private async loadData(): Promise<void> {
    this.loading = true
    const ret = await ReportDataService.loadDashboard({ allowMock: true })
    this.vm = ret.data
    this.errorTip = ret.success ? '' : ret.message
    this.loading = false
  }

  build() {
    Scroll() {
      Column({ space: 16 }) {
        Row() {
          Column({ space: 4 }) {
            Text('核心概览')
              .fontSize(24)
              .fontWeight(FontWeight.Bold)
              .fontColor('#125543')
            Text(`最近更新：${this.vm.updatedAtText}`)
              .fontSize(12)
              .fontColor('#6D8A7B')
          }
          .alignItems(HorizontalAlign.Start)
          Blank()
          Button('刷新')
            .height(34)
            .fontSize(13)
            .backgroundColor('#ECF8F3')
            .fontColor('#1C9767')
            .onClick(() => this.loadData())
        }
        .width('100%')

        if (this.loading) {
          Column() {
            LoadingProgress().width(42).height(42)
          }
          .width('100%')
          .height(180)
          .justifyContent(FlexAlign.Center)
        } else if (this.vm.overview.empty) {
          FriendlyStateWidget({
            title: '暂无概览数据',
            desc: this.errorTip || this.vm.overview.emptyTip
          })
        } else {
          Grid() {
            ForEach(this.vm.overview.cards, (card: OverviewMetricCard) => {
              GridItem() {
                OverviewMetricCardWidget({ card: card })
              }
            }, (card: OverviewMetricCard) => card.title)

          }
          .columnsTemplate('1fr 1fr')
          .columnsGap(12)
          .rowsGap(12)
          .width('100%')

          if (this.errorTip.length > 0) {
            Text(`提示：${this.errorTip}`)
              .fontSize(12)
              .fontColor('#F08C47')
              .width('100%')
          }
        }

        Blank().height(110)
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 20, bottom: 0 })
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
    .backgroundColor('#F3F8F5')
  }
}
