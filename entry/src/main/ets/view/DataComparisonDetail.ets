// ../view/DataComparisonDetail.ets
@Component
export struct DataComparisonDetail {
  @Consume('appPathStack') appPathStack: NavPathStack;

  private readonly SKY_BLUE_BG = '#E8F4FF';
  private readonly MINT_GREEN_BG = '#E6F7F3';
  private readonly FRESH_GREEN = '#66BB6A';
  private readonly TEXT_MAIN = '#333333';
  private readonly PAGE_BG = '#F5F7FA';
  private readonly ALERT_BG = '#FFF0F0'; // 柔和的浅红色，用于突出错误数据
  private readonly ALERT_TEXT = '#FF6B6B';

  build() {
    NavDestination() {
      Column() {
        // 自定义顶部导航栏
        Row() {
          Text('返回') // 如果没有图标，暂用文字
            .fontSize(16)
            .fontColor(this.TEXT_MAIN)
            .onClick(() => { this.appPathStack.pop(); })
          Text('标签数据对比分析')
            .fontSize(20)
            .fontWeight(FontWeight.Bold)
            .fontColor(this.TEXT_MAIN)
            .margin({ left: 16 })
        }
        .width('100%')
        .height(56)
        .padding({ left: 20, right: 20 })
        .backgroundColor(Color.White)

        Scroll() {
          Column({ space: 16 }) {
            // 对比图例说明
            Row({ space: 12 }) {
              Row({ space: 4 }) {
                Circle({ width: 10, height: 10 }).fill(this.FRESH_GREEN)
                Text('匹配一致').fontSize(12).fontColor('#64748B')
              }
              Row({ space: 4 }) {
                Circle({ width: 10, height: 10 }).fill(this.ALERT_TEXT)
                Text('数据异常').fontSize(12).fontColor('#64748B')
              }
            }
            .width('100%')
            .justifyContent(FlexAlign.End)
            .padding({ right: 20, top: 10 })

            // 列表项对比
            this.ComparisonCard('产品型号', 'BCD-216', 'BCD-216', true)
            this.ComparisonCard('生产者名称', '海尔智家股份有限公司', '海尔智家股份有限公司', true)
            // 模拟一个错误数据
            this.ComparisonCard('二维码校验码', 'A8B2C', 'A8B2X', false)
            this.ComparisonCard('能效标准版本', 'GB 12021.2-2015', 'GB 12021.2-2015', true)
          }
          .padding({ bottom: 20 })
        }
        .width('100%')
        .layoutWeight(1)
      }
      .width('100%')
      .height('100%')
      .backgroundColor(this.PAGE_BG)
    }
    .hideTitleBar(true)
  }

  @Builder ComparisonCard(title: string, standardData: string, ocrData: string, isMatch: boolean) {
    Column() {
      Text(title)
        .fontSize(15)
        .fontWeight(FontWeight.Bold)
        .fontColor(this.TEXT_MAIN)
        .width('100%')
        .margin({ bottom: 12 })

      Row() {
        // 标准数据
        Column() {
          Text('标准数据库').fontSize(12).fontColor('#99ABB4').margin({ bottom: 4 })
          Text(standardData).fontSize(14).fontColor(this.TEXT_MAIN)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        .padding(12)
        .backgroundColor(this.SKY_BLUE_BG)
        .borderRadius(8)

        // 分隔区包含比对图标
        Column() {
          Text(isMatch ? '=' : '≠')
            .fontSize(24)
            .fontWeight(FontWeight.Bold)
            .fontColor(isMatch ? this.FRESH_GREEN : this.ALERT_TEXT)
        }
        .width(40)
        .alignItems(HorizontalAlign.Center)

        // OCR识别数据
        Column() {
          Text('实拍OCR识别').fontSize(12).fontColor('#99ABB4').margin({ bottom: 4 })
          Text(ocrData).fontSize(14).fontColor(isMatch ? this.FRESH_GREEN : this.ALERT_TEXT)
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start)
        .padding(12)
        // 匹配成功用薄荷绿，失败用浅红
        .backgroundColor(isMatch ? this.MINT_GREEN_BG : this.ALERT_BG)
        .borderRadius(8)
      }
      .width('100%')
    }
    .width('90%')
    .padding(16)
    .backgroundColor(Color.White)
    .borderRadius(12)
  }
}