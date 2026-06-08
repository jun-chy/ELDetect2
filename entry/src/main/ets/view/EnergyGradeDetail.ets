// ../view/EnergyGradeDetail.ets
@Component
export struct EnergyGradeDetail {
  @Consume('appPathStack') appPathStack: NavPathStack;

  // 马卡龙配色常量
  private readonly MINT_GREEN_BG = '#E6F7F3';
  private readonly FRESH_GREEN = '#66BB6A';
  private readonly TEXT_MAIN = '#333333';
  private readonly PAGE_BG = '#F5F7FA';

  build() {
    NavDestination() {
      Column() {
        // --- 自定义顶部导航栏 ---
        Row() {
          Image($r('sys.media.ohos_ic_back'))
            .width(24)
            .height(24)
            .fillColor(this.TEXT_MAIN)
            .onClick(() => {
              this.appPathStack.pop();
            })
          Text('能效等级详情')
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.TEXT_MAIN)
            .margin({ left: 16 })
        }
        .width('100%')
        .height(56)
        .padding({ left: 20, right: 20 })
        .backgroundColor(Color.White)

        // --- 核心能效等级展示卡片 ---
        Column({ space: 10 }) {
          Text('综合能效评级')
            .fontSize(16)
            .fontColor('#64748B')

          Text('1级')
            .fontSize(64)
            .fontWeight(FontWeight.Bolder)
            .fontColor(this.FRESH_GREEN)
            .textShadow({ radius: 4, color: 'rgba(102, 187, 106, 0.3)', offsetX: 0, offsetY: 4 })

          Text('优于国家标准 15%')
            .fontSize(14)
            .fontColor(this.FRESH_GREEN)
            .padding({ top: 4, bottom: 4, left: 12, right: 12 })
            .backgroundColor('#D4F0D6') // 更浅的绿色作为背景
            .borderRadius(12)
        }
        .width('90%')
        .margin({ top: 20 })
        .padding(30)
        .backgroundColor(this.MINT_GREEN_BG)
        .borderRadius(16)

        // --- 详细参数列表 ---
        Column({ space: 12 }) {
          this.ParameterItem('24h综合耗电量', '0.56 kW·h', '标准值: 0.65 kW·h')
          this.ParameterItem('冷藏室容积', '216 L', '达标')
          this.ParameterItem('冷冻室容积', '108 L', '达标')
          this.ParameterItem('能效指数(EEI)', '38.5%', '标准值: ≤ 40%')
        }
        .width('90%')
        .margin({ top: 20 })
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.PAGE_BG)
    }
    .hideTitleBar(true) // 隐藏系统自带的标题栏，使用我们的自定义导航
  }

  // 封装参数列表项组件
  @Builder ParameterItem(title: string, value: string, subText: string) {
    Row() {
      Column() {
        Text(title).fontSize(15).fontColor(this.TEXT_MAIN).fontWeight(FontWeight.Medium)
        Text(subText).fontSize(12).fontColor('#99ABB4').margin({ top: 4 })
      }
      .alignItems(HorizontalAlign.Start)

      Blank() // 撑开中间空间

      Text(value)
        .fontSize(16)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.FRESH_GREEN)
    }
    .width('100%')
    .padding(16)
    .backgroundColor(Color.White)
    .borderRadius(12)
  }
}