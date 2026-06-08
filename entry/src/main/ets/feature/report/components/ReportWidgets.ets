import { DefectBreakdownItem, DefectTableItem, OverviewMetricCard } from '../types'

@Component
export struct MiniTrendChart {
  @Prop points: number[] = []
  @Prop color: string = '#1C9767'

  build() {
    Row({ space: 4 }) {
      ForEach(this.points, (p: number, i: number) => {
        Column()
          .width(6)
          .height(Math.max(8, Math.round((p / 100) * 28)))
          .backgroundColor(this.color)
          .opacity(0.18 + (i + 1) / Math.max(1, this.points.length) * 0.82)
          .borderRadius(4)
      }, (p: number, i: number) => `${i}_${p}`)
    }
    .alignItems(VerticalAlign.Bottom)
    .height(30)
  }
}

@Component
export struct OverviewMetricCardWidget {
  @Prop card: OverviewMetricCard = {
    title: '--', value: '--', yoyText: '--', momText: '--', trendPoints: [0], accentColor: '#1C9767', backgroundColor: '#EAF7EF'
  }

  build() {
    Column({ space: 8 }) {
      Text(this.card.title)
        .fontSize(14)
        .fontColor('#567363')

      Text(this.card.value)
        .fontSize(24)
        .fontWeight(FontWeight.Bold)
        .fontColor('#133F33')

      Row({ space: 8 }) {
        Text(this.card.yoyText)
          .fontSize(11)
          .fontColor(this.card.accentColor)
        Text(this.card.momText)
          .fontSize(11)
          .fontColor('#6D8A7B')
      }

      MiniTrendChart({ points: this.card.trendPoints, color: this.card.accentColor })
    }
    .width('100%')
    .padding(16)
    .backgroundColor(this.card.backgroundColor)
    .borderRadius(18)
    .alignItems(HorizontalAlign.Start)
  }
}

@Component
export struct BreakdownBarsWidget {
  @Prop title: string = '--'
  @Prop list: DefectBreakdownItem[] = []
  onItemClick: (item: DefectBreakdownItem) => void = () => {}



  build() {
    Column({ space: 10 }) {
      Text(this.title)
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .fontColor('#125543')

      ForEach(this.list, (item: DefectBreakdownItem) => {
        Row({ space: 10 }) {
          Text(item.label)
            .fontSize(13)
            .fontColor('#355B4A')
            .width('28%')
            .maxLines(1)
            .textOverflow({ overflow: TextOverflow.Ellipsis })

          Stack() {
            Row()
              .width('100%')
              .height(10)
              .backgroundColor('#E7F2EC')
              .borderRadius(8)
            Row()
              .width(item.percentText)
              .height(10)
              .backgroundColor(item.color)
              .borderRadius(8)
          }
          .width('48%')
          .height(10)

          Text(`${item.count}`)
            .fontSize(13)
            .fontWeight(FontWeight.Medium)
            .fontColor('#1C9767')
            .width('10%')

          Text(item.percentText)
            .fontSize(12)
            .fontColor('#6D8A7B')
            .width('14%')
        }
        .width('100%')
        .onClick(() => this.onItemClick(item))

      }, (item: DefectBreakdownItem) => `${item.dimension}_${item.label}`)
    }
    .width('100%')
    .padding(16)
    .backgroundColor('#FFFFFF')
    .borderRadius(20)
  }
}

@Component
export struct DefectTableWidget {
  @Prop rows: DefectTableItem[] = []
  onRowClick: (row: DefectTableItem) => void = () => {}

  private levelColor(level: string): string {
    return level === '高' ? '#E96A6A' : '#E2A33C'
  }

  private statusColor(status: string): string {
    return status === '待处理' ? '#4A90E2' : '#2BAE72'
  }

  build() {
    Column({ space: 12 }) {
      Row() {
        Text('缺陷明细')
          .fontSize(17)
          .fontWeight(FontWeight.Bold)
          .fontColor('#125543')

        Blank()

        Text(`${this.rows.length} 条记录`)
          .fontSize(12)
          .fontColor('#8AA194')
      }
      .width('100%')

      Row() {
        Text('编号').width('20%').fontSize(12).fontColor('#7B9487').fontWeight(FontWeight.Medium)
        Text('类型').width('18%').fontSize(12).fontColor('#7B9487').fontWeight(FontWeight.Medium)
        Text('等级').width('12%').fontSize(12).fontColor('#7B9487').fontWeight(FontWeight.Medium)
        Text('状态').width('16%').fontSize(12).fontColor('#7B9487').fontWeight(FontWeight.Medium)
        Text('责任人').width('18%').fontSize(12).fontColor('#7B9487').fontWeight(FontWeight.Medium)
        Text('时间').width('16%').fontSize(12).fontColor('#7B9487').fontWeight(FontWeight.Medium)
      }
      .width('100%')
      .padding({ left: 10, right: 10, top: 10, bottom: 10 })
      .backgroundColor('#F7FBF8')
      .borderRadius(12)

      List() {
        ForEach(this.rows, (row: DefectTableItem, index: number) => {
          ListItem() {
            Row() {
              Text(row.id.slice(0, 10)).width('20%').fontSize(12).fontColor('#355B4A')
              Text(row.defectType).width('18%').fontSize(12).fontColor('#355B4A')
              Text(row.defectLevel).width('12%').fontSize(12).fontColor(this.levelColor(row.defectLevel))
              Text(row.status).width('16%').fontSize(12).fontColor(this.statusColor(row.status))
              Text(row.owner).width('18%').fontSize(12).fontColor('#355B4A')
              Text(row.detectTime.slice(5)).width('16%').fontSize(12).fontColor('#6D8A7B')
            }
            .width('100%')
            .padding({ left: 10, right: 10, top: 12, bottom: 12 })
            .backgroundColor(index % 2 === 0 ? '#FFFFFF' : '#FAFDFA')
            .borderRadius(10)
            .onClick(() => this.onRowClick(row))
          }
        }, (row: DefectTableItem) => row.id)
      }
      .height(332)
      .scrollBar(BarState.Auto)
      .divider({ strokeWidth: 6, color: '#00000000' })
    }
    .width('100%')
    .padding(18)
    .backgroundColor('#FFFFFF')
    .borderRadius(20)
    .shadow({
      radius: 10,
      color: '#12000000',
      offsetX: 0,
      offsetY: 6
    })
  }
}

@Component
export struct FriendlyStateWidget {
  @Prop title: string = '暂无数据'
  @Prop desc: string = '请稍后重试'

  build() {
    Column({ space: 8 }) {
      Text('📭').fontSize(26)
      Text(this.title)
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .fontColor('#244B3D')
      Text(this.desc)
        .fontSize(13)
        .fontColor('#6D8A7B')
    }
    .width('100%')
    .height(180)
    .justifyContent(FlexAlign.Center)
  }
}
