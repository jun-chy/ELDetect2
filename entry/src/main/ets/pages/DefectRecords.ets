import { DefectDetailPage, DefectDetailData } from './DefectDetailPage'
import { DetectionRecord } from '../util/DetectionRecord'
import { DefectRecordsDataAdapter } from '../util/DefectRecordsDataAdapter'
import DataTraceabilityModel from '../viewmodel/DataTraceabilityModuleData'
import { DefectRecordsSnapshot, QualityDataHub } from '../util/QualityDataHub'

class TrendPoint {
  time: string = ''
  value: number = 0
  important: boolean = false

  constructor(time: string, value: number, important: boolean) {
    this.time = time
    this.value = value
    this.important = important
  }
}

class DefectTypeItem {
  label: string = ''
  percent: string = ''
  color: string = ''

  constructor(label: string, percent: string, color: string) {
    this.label = label
    this.percent = percent
    this.color = color
  }
}

class DefectRecordItem {
  checked: boolean = false
  id: string = ''
  model: string = ''
  defectType: string = ''
  locationDesc: string = ''
  status: string = ''
  detectTime: string = ''
  defectLevel: string = ''
  deviceName: string = ''
  operatorName: string = ''
  batchNo: string = ''
  remark: string = ''

  constructor(
    checked: boolean,
    id: string,
    model: string,
    defectType: string,
    locationDesc: string,
    status: string,
    detectTime: string,
    defectLevel: string,
    deviceName: string,
    operatorName: string,
    batchNo: string,
    remark: string
  ) {
    this.checked = checked
    this.id = id
    this.model = model
    this.defectType = defectType
    this.locationDesc = locationDesc
    this.status = status
    this.detectTime = detectTime
    this.defectLevel = defectLevel
    this.deviceName = deviceName
    this.operatorName = operatorName
    this.batchNo = batchNo
    this.remark = remark
  }
}

@Component
export struct DefectRecords {
  private scroller: Scroller = new Scroller()

  @State private activeTab: number = 0
  @State private productValue: string = '🏷️全部产品▼'
  @State private typeValue: string = '🐞全部类型▼'
  @State private statusValue: string = '⏳全部状态▼'
  @State private keyword: string = ''
  @State private currentPage: number = 1
  @State private totalPage: number = 1
  @State private totalCount: number = 0
  @State private showDetail: boolean = false
  @State private selectedRecordIndex: number = 0
  @State private cardAppear: boolean = false
  @StorageLink('qualityDataRefresh') @Watch('onQualityDataRefreshChange') qualityDataRefresh: number = 0
  @State private ringPassRateText: string = '0.00%'
  @State private ringQualifiedText: string = '合格 0.00%'
  @State private ringUnqualifiedText: string = '不合格 0.00%'
  @State private overviewSummaryText: string = '暂无检测数据'
  @State private processBarWidth: string = '0%'
  @State private processPendingText: string = '待处理0%'
  @State private processProcessingText: string = '处理中0%'
  @State private processCompletedText: string = '已完成0%'

  @State private trendPoints: TrendPoint[] = [
    new TrendPoint('00:00', 0, false)
  ]

  @State private defectTypes: DefectTypeItem[] = []
  @State private records: DefectRecordItem[] = []

  aboutToAppear(): void {
    this.cardAppear = true
    this.loadDetectionRecords()
    this.loadDefectSnapshot()
  }

  onQualityDataRefreshChange(): void {
    this.loadDetectionRecords()
    this.loadDefectSnapshot()
  }

  async loadDetectionRecords() {
    try {
      await DataTraceabilityModel.loadAllRecords()
      const allRecords: DetectionRecord[] = DataTraceabilityModel.allRecords
      this.records = DefectRecordsDataAdapter.convertRecords(allRecords)
      this.totalCount = this.records.length
      this.totalPage = 1
    } catch (error) {
      console.error('Failed to load detection records:', error)
    }
  }

  private getActiveRange(): 'today' | 'week' | 'month' | 'all' {
    if (this.activeTab === 0) {
      return 'today'
    }
    if (this.activeTab === 1) {
      return 'week'
    }
    if (this.activeTab === 2) {
      return 'month'
    }
    return 'all'
  }

  private async loadDefectSnapshot(): Promise<void> {
    try {
      const snapshot: DefectRecordsSnapshot = await QualityDataHub.getInstance().getDefectRecordsSnapshot(this.getActiveRange())
      this.applyDefectSnapshot(snapshot)
    } catch (error) {
      console.error('Failed to load defect records snapshot:', error)
    }
  }

  private applyDefectSnapshot(snapshot: DefectRecordsSnapshot): void {
    this.ringPassRateText = snapshot.passRateText
    this.ringQualifiedText = snapshot.ringBreakdown.qualifiedPercentText
    this.ringUnqualifiedText = snapshot.ringBreakdown.unqualifiedPercentText
    this.overviewSummaryText = this.summaryTextByPassRate(snapshot.passRate, snapshot.totalCount)
    this.processBarWidth = `${snapshot.processProgress.barPercent}%`
    this.processPendingText = `待处理${snapshot.processProgress.pendingPercent}%`
    this.processProcessingText = `处理中${snapshot.processProgress.processingPercent}%`
    this.processCompletedText = `已完成${snapshot.processProgress.completedPercent}%`

    const trendPoints: TrendPoint[] = []
    for (let i = 0; i < snapshot.trendSeries.length; i++) {
      const item = snapshot.trendSeries[i]
      trendPoints.push(new TrendPoint(item.time, item.value, item.important))
    }
    if (trendPoints.length > 0) {
      this.trendPoints = trendPoints
    } else {
      this.trendPoints = [new TrendPoint('00:00', 0, false)]
    }

    const defectTypes: DefectTypeItem[] = []
    for (let i = 0; i < snapshot.defectTypeDistribution.length; i++) {
      const item = snapshot.defectTypeDistribution[i]
      defectTypes.push(new DefectTypeItem(item.label, item.percentText, item.color))
    }
    this.defectTypes = defectTypes
  }

  private summaryTextByPassRate(passRate: number, totalCount: number): string {
    if (totalCount <= 0) {
      return '暂无检测数据'
    }
    if (passRate >= 90) {
      return '当前检测结果以合格项为主'
    }
    if (passRate >= 70) {
      return '当前检测结果存在一定波动'
    }
    return '当前不合格占比较高，建议优先排查'
  }

  private trendAxisLabelWidth(): number {
    return 30
  }

  private trendPlotTop(): number {
    return 8
  }

  private trendPlotHeight(): number {
    return 150
  }

  private trendPlotBottom(): number {
    return this.trendPlotTop() + this.trendPlotHeight()
  }

  private trendInterval(): number {
    return 56
  }

  private trendPointStartX(): number {
    return this.trendAxisLabelWidth() + 12
  }

  private trendChartWidth(): number {
    const pointCount: number = Math.max(1, this.trendPoints.length)
    const contentWidth: number = this.trendPointStartX() + (pointCount - 1) * this.trendInterval() + 48
    return Math.max(320, contentWidth)
  }

  private trendTimeLabelOffsetX(label: string): number {
    const textLength: number = label ? label.length : 0
    return Math.max(10, Math.min(18, textLength * 4))
  }


  private trendCanvasHeight(): number {
    return this.trendPlotBottom() + 30
  }

  private trendPointX(index: number): number {
    return this.trendPointStartX() + index * this.trendInterval()
  }

  private trendPointY(value: number): number {
    const clamped: number = Math.max(0, Math.min(100, value))
    return this.trendPlotTop() + ((100 - clamped) / 100) * this.trendPlotHeight()
  }

  private trendPairIndexes(): number[] {
    const result: number[] = []
    for (let i = 0; i < this.trendPoints.length - 1; i++) {
      result.push(i)
    }
    return result
  }

  private trendLineStepCount(): number {
    return 18
  }

  private trendLineStepIndexes(): number[] {
    const result: number[] = []
    for (let i = 0; i <= this.trendLineStepCount(); i++) {
      result.push(i)
    }
    return result
  }

  private trendLineRatio(step: number): number {
    return step / this.trendLineStepCount()
  }

  private trendPairStartY(index: number): number {
    return this.trendPointY(this.trendPoints[index].value)
  }

  private trendPairEndY(index: number): number {
    return this.trendPointY(this.trendPoints[index + 1].value)
  }

  private trendLineDotX(index: number, step: number): number {
    return this.trendPointX(index) + this.trendInterval() * this.trendLineRatio(step)
  }

  private trendLineDotY(index: number, step: number): number {
    return this.trendPairStartY(index) +
      (this.trendPairEndY(index) - this.trendPairStartY(index)) * this.trendLineRatio(step)
  }




  private getCurrentDetail(): DefectDetailData {
    let item: DefectRecordItem = this.records[this.selectedRecordIndex]
    return new DefectDetailData(
      item.id,
      item.model,
      item.defectType,
      item.locationDesc,
      item.status,
      item.detectTime,
      item.defectLevel,
      item.deviceName,
      item.operatorName,
      item.batchNo,
      item.remark
    )
  }

  private getStatusTextColor(status: string): string {
    if (status.indexOf('待处理') >= 0) {
      return '#A66B00'
    }
    if (status.indexOf('处理中') >= 0) {
      return '#117D56'
    }
    return '#0B7A4E'
  }

  private getStatusBgColor(status: string): string {
    if (status.indexOf('待处理') >= 0) {
      return '#FFF5DD'
    }
    if (status.indexOf('处理中') >= 0) {
      return '#E8F8F1'
    }
    return '#EAF7F0'
  }

  private resetFilters(): void {
    this.productValue = '🏷️全部产品▼'
    this.typeValue = '🐞全部类型▼'
    this.statusValue = '⏳全部状态▼'
    this.keyword = ''
  }

  private toggleRecord(index: number): void {
    this.records[index].checked = !this.records[index].checked
    this.records = [...this.records]
  }

  private openDetail(index: number): void {
    this.selectedRecordIndex = index
    this.showDetail = true
  }

  private closeDetail(): void {
    this.showDetail = false
  }

  @Builder
  private buildTopTabs(): void {
    Row() {
      this.buildTabItem('今日', 0)
      this.buildTabItem('本周', 1)
      this.buildTabItem('本月', 2)
      this.buildTabItem('自定义', 3)
    }
    .width('100%')
    .height(52)
    .padding({ left: 12, right: 12 })
    .backgroundColor('#EAF3EA')
    .borderRadius(18)
    .justifyContent(FlexAlign.SpaceAround)
  }

  @Builder
  private buildTabItem(label: string, index: number): void {
    Column({ space: 6 }) {
      Text(label)
        .fontSize(16)
        .fontWeight(this.activeTab === index ? FontWeight.Bold : FontWeight.Medium)
        .fontColor(this.activeTab === index ? '#17362B' : '#6D7B74')

      Row()
        .width(34)
        .height(3)
        .borderRadius(2)
        .backgroundColor(this.activeTab === index ? '#117D56' : '#EAF3EA')
    }
    .onClick(() => {
      this.activeTab = index
      this.loadDefectSnapshot()
    })
  }

  @Builder
  private buildOverviewCard(): void {
    Column({ space: 12 }) {
      Row() {
        Column({ space: 4 }) {
          Text('缺陷记录统计概览')
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor('#17362B')

          Text('当前检测结果分类概览')
            .fontSize(12)
            .fontColor('#8A9791')
        }
        .alignItems(HorizontalAlign.Start)

        Text('˅')
          .fontSize(16)
          .fontColor('#7D8A84')
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)

      Stack({ alignContent: Alignment.Center }) {
        Row()
          .width(150)
          .height(150)
          .borderRadius(75)
          .backgroundColor('#EAF7F0')

        Row()
          .width(120)
          .height(120)
          .borderRadius(60)
          .backgroundColor('#FFFFFF')

        Row()
          .width(150)
          .height(150)
          .borderRadius(75)
          .linearGradient({
            angle: 270,
            colors: [['#008E6B', 0.0], ['#46B065', 0.6], ['#81C570', 1.0]]
          })
          .opacity(0.95)

        Row()
          .width(118)
          .height(118)
          .borderRadius(59)
          .backgroundColor('#FFFFFF')

        Text(this.ringPassRateText)
          .fontSize(24)
          .fontWeight(FontWeight.Bold)
          .fontColor('#1E2F29')
      }
      .width('100%')
      .height(180)

      Row({ space: 18 }) {
        Row({ space: 8 }) {
          Text('●').fontColor('#2DBF6A').fontSize(16)
          Text(this.ringQualifiedText).fontSize(14).fontColor('#50625A')
        }

        Row({ space: 8 }) {
          Text('●').fontColor('#DCE5EF').fontSize(16)
          Text(this.ringUnqualifiedText).fontSize(14).fontColor('#50625A')
        }
      }

      Column({ space: 6 }) {
        Text('检测结果分类')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor('#2A3A34')

        Text(this.overviewSummaryText)
          .fontSize(13)
          .fontColor('#7A8A84')
      }
    }
    .width('32%')
    .padding(20)
    .backgroundColor('#FFFFFF')
    .borderRadius(26)
  }

  @Builder
  private buildTrendCard(): void {
    Column({ space: 12 }) {
      Row() {
        Column({ space: 4 }) {
          Text('缺陷趋势分析')
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor('#17362B')

          Text('按时间展示缺陷变化趋势')
            .fontSize(12)
            .fontColor('#8A9791')
        }
        .alignItems(HorizontalAlign.Start)

        Text('˅')
          .fontSize(16)
          .fontColor('#7D8A84')
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)

      Scroll() {
        Stack({ alignContent: Alignment.TopStart }) {
          ForEach([100, 80, 60, 40, 20, 0], (item: number) => {
            Row() {
              Text(item.toString())
                .fontSize(12)
                .fontColor('#85938D')
                .width(this.trendAxisLabelWidth())

              Row()
                .width(this.trendChartWidth() - this.trendAxisLabelWidth())
                .height(1)
                .backgroundColor('#E6EEEA')
            }
            .position({ x: 0, y: this.trendPointY(item) })
          })

          ForEach(this.trendPairIndexes(), (index: number) => {
            ForEach(this.trendLineStepIndexes(), (step: number) => {
              Row()
                .width(3)
                .height(3)
                .borderRadius(1.5)
                .backgroundColor('#117D56')
                .position({
                  x: this.trendLineDotX(index, step) - 1.5,
                  y: this.trendLineDotY(index, step) - 1.5
                })
            }, (step: number) => `${index}_${step}`)
          })



          ForEach(this.trendPoints, (point: TrendPoint, index: number) => {
            Circle({ width: point.important ? 12 : 10, height: point.important ? 12 : 10 })
              .fill(point.important ? '#117D56' : '#4FB68E')
              .position({
                x: this.trendPointX(index) - (point.important ? 6 : 5),
                y: this.trendPointY(point.value) - (point.important ? 6 : 5)
              })

            Text(point.time)
              .fontSize(10)
              .fontColor('#7D8A84')
              .position({
                x: this.trendPointX(index) - this.trendTimeLabelOffsetX(point.time),
                y: this.trendPlotBottom() + 10
              })

          })
        }
        .width(this.trendChartWidth())
        .height(this.trendCanvasHeight())
      }
      .width('100%')
      .height(this.trendCanvasHeight())
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off)


      Row({ space: 20 }) {
        Row({ space: 8 }) {
          Text('●').fontColor('#117D56').fontSize(16)
          Text('缺陷总量').fontSize(13).fontColor('#50625A')
        }

        Row({ space: 8 }) {
          Text('●').fontColor('#4FB68E').fontSize(16)
          Text('重点缺陷').fontSize(13).fontColor('#50625A')
        }
      }
    }
    .width('32%')
    .padding(20)
    .backgroundColor('#FFFFFF')
    .borderRadius(26)
  }

  @Builder
  private buildTypeCard(): void {
    Column({ space: 12 }) {
      Row() {
        Column({ space: 4 }) {
          Text('主要缺陷类型')
            .fontSize(18)
            .fontWeight(FontWeight.Bold)
            .fontColor('#17362B')

          Text('三类主要缺陷占比与处理进度')
            .fontSize(12)
            .fontColor('#8A9791')
        }
        .alignItems(HorizontalAlign.Start)

        Text('˅')
          .fontSize(16)
          .fontColor('#7D8A84')
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)

      Row() {
        Stack({ alignContent: Alignment.Center }) {
          Row()
            .width(142)
            .height(142)
            .borderRadius(71)
            .linearGradient({
              angle: 270,
              colors: [['#008E6B', 0.0], ['#46B065', 0.35], ['#81C570', 0.7], ['#DCECB5', 1.0]]
            })

          Row()
            .width(102)
            .height(102)
            .borderRadius(51)
            .backgroundColor('#FFFFFF')
        }
        .width(160)
        .height(160)

        Column({ space: 12 }) {
          ForEach(this.defectTypes, (item: DefectTypeItem) => {
            Row({ space: 10 }) {
              Row()
                .width(12)
                .height(12)
                .borderRadius(6)
                .backgroundColor(item.color)

              Text(item.label + ' ' + item.percent)
                .fontSize(15)
                .fontColor('#3D4E48')
            }
          })
        }
        .alignItems(HorizontalAlign.Start)
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)

      Column({ space: 10 }) {
        Text('缺陷处理进度')
          .fontSize(16)
          .fontWeight(FontWeight.Bold)
          .fontColor('#2A3A34')

        Stack({ alignContent: Alignment.Start }) {
          Row()
            .width('100%')
            .height(10)
            .borderRadius(10)
            .backgroundColor('#E8F0EC')

          Row()
            .width(this.processBarWidth)
            .height(10)
            .borderRadius(10)
            .linearGradient({
              angle: 0,
              colors: [['#117D56', 0.0], ['#4FB68E', 1.0]]
            })
        }
        .width('100%')

        Row() {
          Text(this.processPendingText)
            .fontSize(13)
            .fontColor('#6B7D76')

          Text(this.processProcessingText)
            .fontSize(13)
            .fontColor('#6B7D76')

          Text(this.processCompletedText)
            .fontSize(13)
            .fontColor('#6B7D76')
        }
        .width('100%')
        .justifyContent(FlexAlign.SpaceBetween)
      }
    }
    .width('32%')
    .padding(20)
    .backgroundColor('#FFFFFF')
    .borderRadius(26)
  }

  @Builder
  private buildToolbarButton(textValue: string, widthValue: number): void {
    Row() {
      Text(textValue)
        .fontSize(14)
        .fontColor('#31423B')
    }
    .height(40)
    .width(widthValue)
    .padding({ left: 12, right: 12 })
    .backgroundColor('#FFFFFF')
    .borderRadius(12)
    .border({
      width: 1,
      color: '#DCE7E2'
    })
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  private buildHeaderCell(label: string, weight: number): void {
    Text(label)
      .fontSize(14)
      .fontWeight(FontWeight.Medium)
      .fontColor('#556760')
      .layoutWeight(weight)
      .textAlign(TextAlign.Start)
  }

  @Builder
  private buildActionButton(icon: string, label: string): void {
    Row({ space: 6 }) {
      Text(icon)
        .fontSize(16)

      Text(label)
        .fontSize(14)
        .fontWeight(FontWeight.Medium)
        .fontColor('#117D56')
    }
    .height(40)
    .padding({ left: 14, right: 14 })
    .backgroundColor('#F1FBF5')
    .borderRadius(12)
  }

  @Builder
  private buildRecordRow(item: DefectRecordItem, index: number): void {
    Row() {
      Text(item.checked ? '☑' : '□')
        .fontSize(18)
        .fontColor(item.checked ? '#117D56' : '#95A59D')
        .width(42)
        .textAlign(TextAlign.Center)
        .onClick(() => {
          this.toggleRecord(index)
        })

      Text(item.id)
        .fontSize(14)
        .fontColor('#22322C')
        .layoutWeight(1.0)

      Text(item.model)
        .fontSize(14)
        .fontColor('#22322C')
        .layoutWeight(1.2)

      Text(item.defectType)
        .fontSize(14)
        .fontColor('#22322C')
        .layoutWeight(1.0)

      Text(item.locationDesc)
        .fontSize(14)
        .fontColor('#22322C')
        .layoutWeight(1.4)

      Row() {
        Text(item.status)
          .fontSize(13)
          .fontColor(this.getStatusTextColor(item.status))
          .padding({ left: 10, right: 10, top: 5, bottom: 5 })
          .backgroundColor(this.getStatusBgColor(item.status))
          .borderRadius(999)
      }
      .layoutWeight(1.1)
      .justifyContent(FlexAlign.Start)

      Text(item.detectTime)
        .fontSize(14)
        .fontColor('#4F615B')
        .layoutWeight(1.5)

      Row() {
        Text('查看')
          .fontSize(14)
          .fontWeight(FontWeight.Medium)
          .fontColor('#117D56')
      }
      .layoutWeight(0.8)
      .onClick(() => {
        this.openDetail(index)
      })
    }
    .width('100%')
    .height(56)
    .padding({ left: 6, right: 12 })
    .backgroundColor('#FFFFFF')
    .border({
      width: {
        bottom: 1
      },
      color: '#EDF3EF'
    })
  }

  @Builder
  private buildMainTable(): void {
    Column({ space: 18 }) {
      Row() {
        Row({ space: 10 }) {
          Text('🌿')
            .fontSize(22)

          Text('缺陷记录明细表')
            .fontSize(24)
            .fontWeight(FontWeight.Bold)
            .fontColor('#18352A')
        }

        Row({ space: 12 }) {
          this.buildActionButton('📄', '导出')
          this.buildActionButton('📤', '批量')
        }
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)

      Row({ space: 12 }) {
        this.buildToolbarButton(this.productValue, 132)
        this.buildToolbarButton(this.typeValue, 124)
        this.buildToolbarButton(this.statusValue, 124)
        this.buildToolbarButton('🕐今天', 88)
        this.buildToolbarButton('📅本周', 88)

        TextInput({ placeholder: '🔍搜索', text: this.keyword })
          .width(180)
          .height(40)
          .fontSize(14)
          .backgroundColor('#FFFFFF')
          .borderRadius(12)
          .border({
            width: 1,
            color: '#DCE7E2'
          })
          .onChange((value: string) => {
            this.keyword = value
          })

        Row() {
          Text('🗑️重置')
            .fontSize(14)
            .fontColor('#5A7068')
        }
        .height(40)
        .padding({ left: 14, right: 14 })
        .backgroundColor('#F8FBF9')
        .borderRadius(12)
        .border({
          width: 1,
          color: '#DCE7E2'
        })
        .onClick(() => {
          this.resetFilters()
        })
      }
      .width('100%')

      Column({ space: 0 }) {
        Row() {
          Text('□')
            .fontSize(18)
            .fontColor('#95A59D')
            .width(42)
            .textAlign(TextAlign.Center)

          this.buildHeaderCell('🆔 ID', 1.0)
          this.buildHeaderCell('🏷️ 型号', 1.2)
          this.buildHeaderCell('🐞 类型', 1.0)
          this.buildHeaderCell('📍 位置描述', 1.4)
          this.buildHeaderCell('⏳ 状态', 1.1)
          this.buildHeaderCell('🕐 检测时间', 1.5)
          this.buildHeaderCell('详情', 0.8)
        }
        .width('100%')
        .height(54)
        .padding({ left: 6, right: 12 })
        .backgroundColor('#F7FAF8')
        .borderRadius({
          topLeft: 16,
          topRight: 16,
          bottomLeft: 0,
          bottomRight: 0
        })

        ForEach(this.records, (item: DefectRecordItem, index: number) => {
          this.buildRecordRow(item, index)
        })

        if (this.records.length === 0) {
          Row() {
            Column({ space: 12 }) {
              Text('📭')
                .fontSize(48)

              Text('暂无检测记录')
                .fontSize(18)
                .fontWeight(FontWeight.Medium)
                .fontColor('#6D7B74')

              Text('请先进行检测操作，记录将自动显示在此处')
                .fontSize(14)
                .fontColor('#95A59D')
            }
            .width('100%')
            .height(200)
            .justifyContent(FlexAlign.Center)
          }
          .width('100%')
          .backgroundColor('#FAFCFB')
        }

        Row() {
          Text('📄 共' + this.totalCount.toString() + '条')
            .fontSize(14)
            .fontColor('#5C7068')

          Text('第' + this.currentPage.toString() + '/' + this.totalPage.toString() + '页')
            .fontSize(14)
            .fontColor('#5C7068')
        }
        .width('100%')
        .height(54)
        .padding({ left: 16, right: 16 })
        .backgroundColor('#FFFFFF')
        .justifyContent(FlexAlign.SpaceBetween)
        .borderRadius({
          topLeft: 0,
          topRight: 0,
          bottomLeft: 16,
          bottomRight: 16
        })
      }
      .width('100%')
      .backgroundColor('#FFFFFF')
    }
    .width('100%')
    .padding(20)
    .backgroundColor('#FFFFFF')
    .borderRadius(26)
  }

  build() {
    Column() {
      if (this.showDetail) {
        DefectDetailPage({
          detail: this.getCurrentDetail(),
          onBack: (): void => {
            this.closeDetail()
          }
        })
      } else {
        Scroll(this.scroller) {
          Column({ space: 18 }) {
            this.buildTopTabs()

            Row({ space: 16 }) {
              this.buildOverviewCard()
              this.buildTrendCard()
              this.buildTypeCard()
            }
            .width('100%')
            .opacity(this.cardAppear ? 1 : 0.92)

            this.buildMainTable()
          }
          .width('100%')
          .padding({ left: 20, right: 20, top: 12, bottom: 20 })
        }
        .width('100%')
        .height('100%')
        .backgroundColor('#F3FBF6')
        .scrollBar(BarState.Off)
      }
    }
    .width('100%')
    .height('100%')
  }
}
