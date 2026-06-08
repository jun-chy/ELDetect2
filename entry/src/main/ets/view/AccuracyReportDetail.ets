// ../view/AccuracyReportDetail.ets
@Component
export struct AccuracyReportDetail {
  @Consume('appPathStack') appPathStack: NavPathStack;

  private readonly FRESH_GREEN = '#66BB6A';
  private readonly TEXT_MAIN = '#333333';
  private readonly PAGE_BG = '#F5F7FA';
  private readonly SKY_BLUE_BG = '#E8F4FF';

  build() {
    NavDestination() {
      Column() {
        // 自定义顶部导航栏
        Row() {
          Text('返回')
            .fontSize(16)
            .fontColor(this.TEXT_MAIN)
            .onClick(() => { this.appPathStack.pop(); })
          Text('系统识别准确率')
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.TEXT_MAIN)
            .margin({ left: 16 })
        }
        .width('100%')
        .height(56)
        .padding({ left: 20, right: 20 })
        .backgroundColor(Color.White)

        // 核心圆环数据展示
        Stack() {
          // 环形进度条
          Progress({ value: 99.8, total: 100, type: ProgressType.Ring })
            .width(200)
            .height(200)
            .color(this.FRESH_GREEN)
            .style({ strokeWidth: 15, status: ProgressStatus.PROGRESSING })
            .backgroundColor('#E2E8F0')

          // 内部文字
          Column() {
            Text('99.8%')
              .fontSize(48)
              .fontWeight(FontWeight.Bolder)
              .fontColor(this.FRESH_GREEN)
            Text('综合准确率')
              .fontSize(14)
              .fontColor('#64748B')
              .margin({ top: 8 })
          }
        }
        .margin({ top: 40, bottom: 40 })

        // 细分指标数据网格
        Flex({ wrap: FlexWrap.Wrap, justifyContent: FlexAlign.SpaceBetween }) {
          this.StatCard('检测总数', '1,245', '件', '#E6F7F3')
          this.StatCard('检出缺陷', '8', '件', '#FFF0F0')
          this.StatCard('OCR 误检率', '0.1%', '↓ 0.05%', this.SKY_BLUE_BG)
          this.StatCard('漏检率', '0.05%', '↓ 0.02%', '#F3E8FF') // 浅紫色点缀
        }
        .width('90%')
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.PAGE_BG)
    }
    .hideTitleBar(true)
  }

  @Builder StatCard(title: string, value: string, unit: string, bgColor: string) {
    Column() {
      Text(title)
        .fontSize(14)
        .fontColor('#64748B')
        .margin({ bottom: 8 })
      Row() {
        Text(value)
          .fontSize(24)
          .fontWeight(FontWeight.Bold)
          .fontColor(this.TEXT_MAIN)
        Text(unit)
          .fontSize(12)
          .fontColor('#99ABB4')
          .margin({ left: 4, bottom: 2 }) // 让单位稍微靠下对齐
      }
      .alignItems(VerticalAlign.Bottom)
    }
    .width('47%') // 一行放两个，留出间距
    .height(100)
    .backgroundColor(bgColor)
    .borderRadius(16)
    .padding(16)
    .alignItems(HorizontalAlign.Start)
    .justifyContent(FlexAlign.Center)
    .margin({ bottom: '6%' })
  }
}