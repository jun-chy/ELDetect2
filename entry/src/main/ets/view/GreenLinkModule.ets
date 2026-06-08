class GreenMetricItem {
  title: string
  value: string
  desc: string
  icon: string

  constructor(title: string, value: string, desc: string, icon: string) {
    this.title = title
    this.value = value
    this.desc = desc
    this.icon = icon
  }
}

class EfficiencyItem {
  level: string
  count: string
  color: string
  barWidth: string

  constructor(level: string, count: string, color: string, barWidth: string) {
    this.level = level
    this.count = count
    this.color = color
    this.barWidth = barWidth
  }
}

class MonthlySectionItem {
  title: string
  content: string

  constructor(title: string, content: string) {
    this.title = title
    this.content = content
  }
}

class StatisticRowItem {
  label: string
  value: string

  constructor(label: string, value: string) {
    this.label = label
    this.value = value
  }
}

@Component
export struct GreenLinkModule {
  @State private subPage: number = 0
  // 0: 主页
  // 1: 绿色生产月报页
  // 2: 绿色统计数据页

  private metricList: GreenMetricItem[] = [
    new GreenMetricItem('合规率', '98.5%', '标签识别与等级判定稳定', '📊'),
    new GreenMetricItem('返修减少', '240 件 / 月', '绿色质控联动后返修下降', '♻️'),
    new GreenMetricItem('碳减排', '1.28 t CO₂', '按月估算的减排收益', '🌱')
  ]

  private efficiencyLevel: EfficiencyItem[] = [
    new EfficiencyItem('一级', '5420 件', '#1C9767', '88%'),
    new EfficiencyItem('二级', '2310 件', '#32B46F', '63%'),
    new EfficiencyItem('三级', '1280 件', '#67C98F', '46%'),
    new EfficiencyItem('四级', '760 件', '#95D9B1', '28%'),
    new EfficiencyItem('五级', '320 件', '#CBEBD8', '14%')
  ]

  private monthlyReportList: MonthlySectionItem[] = [
    new MonthlySectionItem(
      '月报摘要',
      '本月绿色联动运行整体稳定，高能效产品保持较高占比，标签识别准确率和绿色筛选效果较好。'
    ),
    new MonthlySectionItem(
      '绿色表现',
      '一级、二级能效产品占比达到 72%，说明本月高能效产品结构稳定；四、五级占比较低，低能效产品控制效果较好。'
    ),
    new MonthlySectionItem(
      '核心结果',
      '返修减少 240 件 / 月，预计月度碳减排收益为 1.28 t CO₂，绿色质控联动效果较为明显。'
    ),
    new MonthlySectionItem(
      '后续建议',
      '建议继续保持高能效批次的贴标精度，并对三级以下产品建立重点预警复核机制。'
    )
  ]

  private statisticRows: StatisticRowItem[] = [
    new StatisticRowItem('一级能效数量', '5420 件'),
    new StatisticRowItem('二级能效数量', '2310 件'),
    new StatisticRowItem('三级能效数量', '1280 件'),
    new StatisticRowItem('四级能效数量', '760 件'),
    new StatisticRowItem('五级能效数量', '320 件'),
    new StatisticRowItem('高能效占比', '72%'),
    new StatisticRowItem('中间等级占比', '19%'),
    new StatisticRowItem('低能效占比', '9%'),
    new StatisticRowItem('合规率', '98.5%'),
    new StatisticRowItem('返修减少', '240 件 / 月'),
    new StatisticRowItem('碳减排', '1.28 t CO₂')
  ]

  @Builder
  private buildMetricCard(item: GreenMetricItem): void {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        Text(item.icon)
          .fontSize(18)

        Text(item.title)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor('#125543')
      }

      Text(item.value)
        .fontSize(26)
        .fontWeight(FontWeight.Bold)
        .fontColor('#1C9767')

      Text(item.desc)
        .fontSize(12)
        .lineHeight(18)
        .fontColor('#7A9185')
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .layoutWeight(1)
    .height(128)
    .padding({ left: 18, right: 18, top: 16, bottom: 16 })
    .backgroundColor('#FFFFFF')
    .borderRadius(22)
    .shadow({
      radius: 12,
      color: '#10000000',
      offsetX: 0,
      offsetY: 6
    })
    .alignItems(HorizontalAlign.Start)
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  private buildMetricSection(): void {
    Row({ space: 14 }) {
      ForEach(
        this.metricList,
        (item: GreenMetricItem) => {
          this.buildMetricCard(item)
        },
        (item: GreenMetricItem) => item.title
      )
    }
    .width('100%')
  }

  @Builder
  private buildEfficiencyRow(item: EfficiencyItem): void {
    Row() {
      Text(item.level)
        .width('10%')
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor('#125543')

      Stack() {
        Row()
          .width('100%')
          .height(18)
          .backgroundColor('#E8F3ED')
          .borderRadius(10)

        Row()
          .width(item.barWidth)
          .height(18)
          .backgroundColor(item.color)
          .borderRadius(10)
      }
      .width('70%')
      .height(18)

      Blank()

      Text(item.count)
        .fontSize(14)
        .fontColor('#355B4A')
    }
    .width('100%')
  }

  @Builder
  private buildDistributionPanel(): void {
    Column({ space: 16 }) {
      Row() {
        Text('🌍 能效等级分布')
          .fontSize(22)
          .fontWeight(FontWeight.Bold)
          .fontColor('#125543')

        Blank()

        Text('当前批次统计')
          .fontSize(12)
          .fontColor('#8AA194')
      }
      .width('100%')

      Column({ space: 12 }) {
        ForEach(
          this.efficiencyLevel,
          (item: EfficiencyItem) => {
            this.buildEfficiencyRow(item)
          },
          (item: EfficiencyItem) => item.level
        )
      }
      .width('100%')

      Row({ space: 10 }) {
        this.buildMiniTag('一级、二级产品占比较高')
        this.buildMiniTag('整体能效结构较稳定')
        this.buildMiniTag('五级占比较低')
      }
      .width('100%')
    }
    .width('100%')
    .padding({ left: 22, right: 22, top: 20, bottom: 18 })
    .backgroundColor('#FFFFFF')
    .borderRadius(26)
    .shadow({
      radius: 14,
      color: '#10000000',
      offsetX: 0,
      offsetY: 6
    })
  }

  @Builder
  private buildMiniTag(textValue: string): void {
    Row() {
      Text(textValue)
        .fontSize(12)
        .fontColor('#4E7363')
    }
    .padding({ left: 12, right: 12, top: 7, bottom: 7 })
    .backgroundColor('#F3FAF6')
    .borderRadius(14)
  }

  @Builder
  private buildSummaryPanel(): void {
    Column({ space: 12 }) {
      Text('💚 绿色分析摘要')
        .fontSize(19)
        .fontWeight(FontWeight.Bold)
        .fontColor('#125543')

      Text('当前批次中，一、二级能效产品占比保持在较高水平，说明整体贴标准确率与产品能效结构较稳定；三级产品占比处于可控范围，四、五级占比较低，表明绿色联动策略已初步体现出质量筛选与过程优化效果。')
        .fontSize(13)
        .lineHeight(23)
        .fontColor('#355B4A')

      Row({ space: 10 }) {
        this.buildSmallSummaryCard('高能效占比', '72%')
        this.buildSmallSummaryCard('中间等级', '19%')
        this.buildSmallSummaryCard('低能效占比', '9%')
      }
      .width('100%')
    }
    .width('52%')
    .height(230)
    .padding(20)
    .backgroundColor('#FFFFFF')
    .borderRadius(24)
    .shadow({
      radius: 12,
      color: '#10000000',
      offsetX: 0,
      offsetY: 6
    })
    .justifyContent(FlexAlign.SpaceBetween)
  }

  @Builder
  private buildSmallSummaryCard(title: string, value: string): void {
    Column({ space: 6 }) {
      Text(title)
        .fontSize(12)
        .fontColor('#8AA194')

      Text(value)
        .fontSize(21)
        .fontWeight(FontWeight.Bold)
        .fontColor('#125543')
    }
    .layoutWeight(1)
    .padding(14)
    .backgroundColor('#F7FBF8')
    .borderRadius(16)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  private buildSuggestionPanel(): void {
    Column({ space: 12 }) {
      Text('🌱 绿色联动建议')
        .fontSize(19)
        .fontWeight(FontWeight.Bold)
        .fontColor('#125543')

      this.buildSuggestionRow('1', '继续保持高能效产品批次的贴标精度，减少后期复检和返修')
      this.buildSuggestionRow('2', '针对三级以下产品建立预警复核机制，降低误判与流转损耗')
      this.buildSuggestionRow('3', '将能效等级结果与缺陷分析联动，优先排查低等级产品中的异常批次')
    }
    .width('48%')
    .height(230)
    .padding(20)
    .backgroundColor('#EAF7EF')
    .borderRadius(24)
    .justifyContent(FlexAlign.SpaceBetween)
  }

  @Builder
  private buildSuggestionRow(indexText: string, content: string): void {
    Row({ space: 12 }) {
      Row() {
        Text(indexText)
          .fontSize(13)
          .fontWeight(FontWeight.Bold)
          .fontColor('#FFFFFF')
      }
      .width(26)
      .height(26)
      .justifyContent(FlexAlign.Center)
      .alignItems(VerticalAlign.Center)
      .backgroundColor('#1C9767')
      .borderRadius(13)

      Text(content)
        .fontSize(13)
        .lineHeight(22)
        .fontColor('#355B4A')
    }
    .width('100%')
    .alignItems(VerticalAlign.Top)
  }

  @Builder
  private buildActionSection(): void {
    Column({ space: 14 }) {
      Row() {
        Text('📄 操作区')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor('#125543')

        Blank()
      }
      .width('100%')

      Row({ space: 14 }) {
        Button('生成绿色生产月报')
          .layoutWeight(1)
          .height(46)
          .backgroundColor('#1C9767')
          .fontColor('#FFFFFF')
          .fontSize(15)
          .borderRadius(16)
          .onClick(() => {
            this.subPage = 1
          })

        Button('导出绿色统计数据')
          .layoutWeight(1)
          .height(46)
          .backgroundColor('#ECF8F3')
          .fontColor('#1C9767')
          .fontSize(15)
          .borderRadius(16)
          .onClick(() => {
            this.subPage = 2
          })
      }
      .width('100%')
    }
    .width('100%')
    .padding(20)
    .backgroundColor('#FFFFFF')
    .borderRadius(24)
    .shadow({
      radius: 12,
      color: '#10000000',
      offsetX: 0,
      offsetY: 6
    })
  }

  @Builder
  private buildBackBar(title: string, subTitle: string): void {
    Row() {
      Button('← 返回')
        .height(38)
        .backgroundColor('#ECF8F3')
        .fontColor('#1C9767')
        .borderRadius(12)
        .onClick(() => {
          this.subPage = 0
        })

      Column({ space: 4 }) {
        Text(title)
          .fontSize(24)
          .fontWeight(FontWeight.Bold)
          .fontColor('#125543')

        Text(subTitle)
          .fontSize(13)
          .fontColor('#7A9185')
      }
      .margin({ left: 12 })
      .alignItems(HorizontalAlign.Start)

      Blank()
    }
    .width('100%')
    .padding({ left: 18, right: 18, top: 16, bottom: 16 })
    .backgroundColor('#FFFFFF')
    .borderRadius(22)
    .shadow({
      radius: 12,
      color: '#10000000',
      offsetX: 0,
      offsetY: 6
    })
  }

  @Builder
  private buildMonthlyPage(): void {
    Column({ space: 16 }) {
      this.buildBackBar('绿色生产月报', '2026年04月 · 月报预览')

      this.buildMonthlyHeroCard()

      Row({ space: 14 }) {
        this.buildMonthlyStatCard('高能效占比', '72%')
        this.buildMonthlyStatCard('返修减少', '240 件 / 月')
        this.buildMonthlyStatCard('碳减排', '1.28 t CO₂')
      }
      .width('100%')

      ForEach(
        this.monthlyReportList,
        (item: MonthlySectionItem) => {
          this.buildMonthlySectionCard(item)
        },
        (item: MonthlySectionItem) => item.title
      )
    }
    .width('100%')
  }

  @Builder
  private buildMonthlyHeroCard(): void {
    Column({ space: 12 }) {
      Text('本月绿色联动总体运行良好')
        .fontSize(22)
        .fontWeight(FontWeight.Bold)
        .fontColor('#125543')

      Text('高能效产品占比较高，标签识别与等级判定稳定，绿色质控联动对返修控制和减排收益提升明显。')
        .fontSize(14)
        .lineHeight(24)
        .fontColor('#4F6F61')
    }
    .width('100%')
    .padding(22)
    .backgroundColor('#EAF7EF')
    .borderRadius(24)
  }

  @Builder
  private buildMonthlyStatCard(title: string, value: string): void {
    Column({ space: 8 }) {
      Text(title)
        .fontSize(13)
        .fontColor('#7A9185')

      Text(value)
        .fontSize(24)
        .fontWeight(FontWeight.Bold)
        .fontColor('#1C9767')
    }
    .layoutWeight(1)
    .padding(18)
    .backgroundColor('#FFFFFF')
    .borderRadius(20)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  private buildMonthlySectionCard(item: MonthlySectionItem): void {
    Column({ space: 8 }) {
      Text(item.title)
        .fontSize(18)
        .fontWeight(FontWeight.Bold)
        .fontColor('#125543')

      Text(item.content)
        .fontSize(14)
        .lineHeight(24)
        .fontColor('#4F6F61')
    }
    .width('100%')
    .padding(20)
    .backgroundColor('#FFFFFF')
    .borderRadius(22)
  }

  @Builder
  private buildStatisticPage(): void {
    Column({ space: 16 }) {
      this.buildBackBar('绿色统计数据', '当前批次 · 统计明细')

      Column({ space: 10 }) {
        Text('统计说明')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor('#125543')

        Text('本页汇总当前批次的能效等级分布、绿色指标结果及相关统计信息，可用于导出、归档和后续复核。')
          .fontSize(14)
          .lineHeight(24)
          .fontColor('#4F6F61')
      }
      .width('100%')
      .padding(20)
      .backgroundColor('#EAF7EF')
      .borderRadius(24)

      Column({ space: 10 }) {
        ForEach(
          this.statisticRows,
          (item: StatisticRowItem, index: number) => {
            Row() {
              Text(item.label)
                .fontSize(14)
                .fontColor('#355B4A')

              Blank()

              Text(item.value)
                .fontSize(14)
                .fontWeight(FontWeight.Medium)
                .fontColor('#125543')
            }
            .width('100%')
            .padding({ left: 16, right: 16, top: 14, bottom: 14 })
            .backgroundColor(index % 2 === 0 ? '#F7FBF8' : '#FFFFFF')
            .borderRadius(14)
          },
          (item: StatisticRowItem) => item.label
        )
      }
      .width('100%')
      .padding(18)
      .backgroundColor('#FFFFFF')
      .borderRadius(22)
    }
    .width('100%')
  }

  @Builder
  private buildMainPage(): void {
    Column({ space: 16 }) {
      this.buildMetricSection()
      this.buildDistributionPanel()

      Row({ space: 16 }) {
        this.buildSummaryPanel()
        this.buildSuggestionPanel()
      }
      .width('100%')
      .alignItems(VerticalAlign.Top)

      this.buildActionSection()
    }
    .width('100%')
  }

  build(): void {
    Scroll() {
      Column({ space: 16 }) {
        if (this.subPage === 0) {
          this.buildMainPage()
        } else if (this.subPage === 1) {
          this.buildMonthlyPage()
        } else {
          this.buildStatisticPage()
        }

        Blank()
          .height(92)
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