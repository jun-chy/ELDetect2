import { ReportDataService } from '../services/reportService'
import { buildReportDashboard } from '../utils/reportDataUtils'
import { DefectBreakdownItem, DefectTableItem, ReportDashboardViewModel } from '../types'
import { BreakdownBarsWidget, DefectTableWidget, FriendlyStateWidget } from '../components/ReportWidgets'

class DefectDetailRouteParam {
  id: string = ''
  dimension: 'severity' | 'status' | 'owner' = 'severity'
  label: string = ''
}

@Component
export struct ReportDefectAnalysisPage {

  @Consume('appPathStack') appPathStack: NavPathStack
  @State private loading: boolean = true
  @State private actionTip: string = ''
  @State private vm: ReportDashboardViewModel = buildReportDashboard([])

  aboutToAppear(): void {
    this.loadData()
  }

  private async loadData(): Promise<void> {
    this.loading = true
    const ret = await ReportDataService.loadDashboard({ allowMock: true })
    this.vm = ret.data
    this.actionTip = ret.success ? '' : ret.message
    this.loading = false
  }

  private async exportPdf(): Promise<void> {
    const ret = await ReportDataService.exportPdf(this.vm)
    this.actionTip = ret.success ? `PDF 导出成功：${ret.data}` : ret.message
  }

  private async exportExcel(): Promise<void> {
    const ret = await ReportDataService.exportExcel(this.vm)
    this.actionTip = ret.success ? `Excel 导出成功：${ret.data}` : ret.message
  }

  private jumpByDimension(item: DefectBreakdownItem): void {
    if (this.appPathStack) {
      const param: DefectDetailRouteParam = new DefectDetailRouteParam()
      param.dimension = item.dimension
      param.label = item.label
      this.appPathStack.pushPathByName('DefectDetailPage', param)
    }
  }

  private jumpByRow(row: DefectTableItem): void {
    if (this.appPathStack) {
      const param: DefectDetailRouteParam = new DefectDetailRouteParam()
      param.id = row.id
      this.appPathStack.pushPathByName('DefectDetailPage', param)
    }
  }


  @Builder
  private actionButton(icon: string, text: string, primary: boolean, onTap: () => void): void {
    Row({ space: 6 }) {
      Text(icon)
        .fontSize(14)
      Text(text)
        .fontSize(13)
        .fontWeight(FontWeight.Medium)
        .fontColor(primary ? '#FFFFFF' : '#1C9767')
    }
    .height(40)
    .padding({ left: 16, right: 16 })
    .backgroundColor(primary ? '#1C9767' : '#ECF8F3')
    .borderRadius(14)
    .shadow({
      radius: primary ? 8 : 0,
      color: primary ? '#1A1C9767' : '#00000000',
      offsetX: 0,
      offsetY: 4
    })
    .onClick(onTap)
  }

  build(): void {
    Scroll() {
      Column({ space: 16 }) {
        Column({ space: 14 }) {
          Row() {
            Column({ space: 5 }) {
              Text('缺陷分析')
                .fontSize(28)
                .fontWeight(FontWeight.Bold)
                .fontColor('#125543')
              Text('聚焦缺陷结构与优先级，快速定位治理重点')
                .fontSize(12)
                .fontColor('#6D8A7B')
            }
            .alignItems(HorizontalAlign.Start)

            Blank()

            Row({ space: 8 }) {
              this.actionButton('📄', '导出 PDF', true, () => this.exportPdf())
              this.actionButton('📊', '导出 Excel', false, () => this.exportExcel())
            }
          }
          .width('100%')

          Row({ space: 12 }) {
            Column({ space: 4 }) {
              Text('总缺陷数')
                .fontSize(11)
                .fontColor('#8AA194')
              Text(`${this.vm.defect.totalDefects}`)
                .fontSize(24)
                .fontWeight(FontWeight.Bold)
                .fontColor('#154F3E')
            }
            .layoutWeight(1)
            .padding(12)
            .backgroundColor('#F6FBF8')
            .borderRadius(14)
            .alignItems(HorizontalAlign.Start)

            Column({ space: 4 }) {
              Text('分组维度')
                .fontSize(11)
                .fontColor('#8AA194')
              Text('严重程度 / 状态 / 责任人')
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor('#154F3E')
            }
            .layoutWeight(1)
            .padding(12)
            .backgroundColor('#F6FBF8')
            .borderRadius(14)
            .alignItems(HorizontalAlign.Start)
          }
          .width('100%')
        }
        .width('100%')
        .padding(18)
        .backgroundColor('#FFFFFF')
        .borderRadius(22)
        .shadow({
          radius: 12,
          color: '#14000000',
          offsetX: 0,
          offsetY: 8
        })

        if (this.loading) {
          Column({ space: 10 }) {
            LoadingProgress().width(42).height(42)
            Text('正在加载缺陷分析数据...')
              .fontSize(12)
              .fontColor('#7B9487')
          }
          .width('100%')
          .height(200)
          .justifyContent(FlexAlign.Center)
        } else if (this.vm.defect.empty) {
          FriendlyStateWidget({
            title: '暂无缺陷分析数据',
            desc: this.vm.defect.emptyTip
          })
        } else {
          Row({ space: 14 }) {
            Column({ space: 14 }) {
              BreakdownBarsWidget({
                title: '按严重程度下钻',
                list: this.vm.defect.severity,
                onItemClick: (it: DefectBreakdownItem) => this.jumpByDimension(it)
              })
              BreakdownBarsWidget({
                title: '按状态下钻',
                list: this.vm.defect.status,
                onItemClick: (it: DefectBreakdownItem) => this.jumpByDimension(it)
              })
              BreakdownBarsWidget({
                title: '按责任人下钻',
                list: this.vm.defect.owner,
                onItemClick: (it: DefectBreakdownItem) => this.jumpByDimension(it)
              })
            }
            .width('45%')

            Column() {
              DefectTableWidget({
                rows: this.vm.defect.rows,
                onRowClick: (row: DefectTableItem) => this.jumpByRow(row)
              })
            }
            .width('55%')
          }
          .width('100%')
          .alignItems(VerticalAlign.Top)

          if (this.actionTip.length > 0) {
            Row({ space: 8 }) {
              Text('ℹ️').fontSize(14)
              Text(this.actionTip)
                .layoutWeight(1)
                .fontSize(12)
                .fontColor('#557667')
            }
            .width('100%')
            .padding(12)
            .backgroundColor('#EDF8F2')
            .borderRadius(12)
          }
        }

        Blank().height(110)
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
