/**
。
 */

import { CommonConstants } from '../common/CommonConstants';
import { LengthMetrics } from '@ohos.arkui.node';

@Component
export struct ProductModelDetail {
  @Consume('appPathStack') appPathStack: NavPathStack;
  private scroller: Scroller = new Scroller();

  // 核心状态：0代表空调挂机（Wall-mounted），1代表空调柜机（Floor-standing）
  @State selectedTypeIndex: number = 0;

  build() {
    Stack({ alignContent: Alignment.Top }) {
      // ---------------------------------------------------------
      // 1. 全局视觉氛围层：浅薄荷绿与清澈蓝的渐变墙
      // ---------------------------------------------------------
      Row()
        .width(CommonConstants.FULL_PERCENT)
        .height(350)
        .linearGradient({
          angle: 180,
          colors: [
            ['#E6F7F3', 0.0],  // 顶部：浅薄荷绿 (#E6F7F3)
            ['#E8F4FF', 0.5],  // 中间：清澈天蓝色 (#E8F4FF)
            ['#F5F7FA', 1.0]   // 底部：融入极浅灰主背景
          ]
        })

      Scroll(this.scroller) {
        Column({ space: 20 }) {

          // ---------------------------------------------------------
          // 2. 交互切换层：形态选择器
          // ---------------------------------------------------------
          Row() {
            this.SegmentControl()
          }
          .width(CommonConstants.FULL_PERCENT)
          .justifyContent(FlexAlign.Center)
          .margin({ top: 12, bottom: 4 })

          // ---------------------------------------------------------
          // 3. 数据呈现层：卡片组
          // ---------------------------------------------------------

          // 卡片 A：生产档案与标识 (强调工业质检背景)
          Column() {
            Row() {
              this.SectionTitle('生产档案与标识', '#42A5F5') // 科技蓝装饰
              Blank()
              this.StatusTag('验证完成', '#66BB6A', '#E6F7F3') // 清新绿标签
            }
            .width(CommonConstants.FULL_PERCENT)
            .margin({ bottom: 16 })

            // 业务分类标签云
            Row({ space: 8 }) {
              this.TagItem('工业质检', '#F97316', '#FFF7ED') // 橙色点缀：业务类型
              this.TagItem(this.selectedTypeIndex === 0 ? '1.5匹' : '3.0匹', '#42A5F5', '#E8F4FF')
              this.TagItem(this.selectedTypeIndex === 0 ? '壁挂式' : '立柜式', '#66BB6A', '#E6F7F3')
            }
            .width(CommonConstants.FULL_PERCENT)
            .margin({ bottom: 16 })

            Divider().color('#F0F2F5').strokeWidth(1).margin({ bottom: 8 })

            this.InfoRow('产品型号', this.selectedTypeIndex === 0 ? 'KFR-35GW/Visual-Pro' : 'KFR-72LW/AI-Max', true)
            this.InfoRow('适用标签', '中国能效标识 (2020版)')
            this.InfoRow('关联产线', this.selectedTypeIndex === 0 ? '精密总装-A线' : '重型总装-C线')
          }
          .cardStyle()

          // 卡片 B：形态规格与视觉特征 (体现AI检测深度)
          Column() {
            Row() {
              this.SectionTitle('形态规格与AI视觉特征', '#8B5CF6') // 紫色：代表算法与AI
            }
            .width(CommonConstants.FULL_PERCENT)
            .margin({ bottom: 16 })

            // 物理规格网格展示
            Row({ space: 12 }) {
              this.SpecBox('物理尺寸', this.selectedTypeIndex === 0 ? '820×300×190' : '1750×400×400', 'mm')
              this.SpecBox('净重量', this.selectedTypeIndex === 0 ? '10.5' : '32.8', 'kg')
            }
            .width(CommonConstants.FULL_PERCENT)
            .margin({ bottom: 16 })

            Divider().color('#F0F2F5').strokeWidth(1).margin({ bottom: 16 })

            // AI视觉检测重点关注区域 (ROI)
            Text('视觉模型高关注区域 (ROI)')
              .fontSize(13)
              .fontColor('#64748B')
              .width(CommonConstants.FULL_PERCENT)
              .margin({ bottom: 12 })

            Flex({
              wrap: FlexWrap.Wrap,
              space: {
                main: LengthMetrics.vp(8),
                cross: LengthMetrics.vp(8)
              }
            }) {
              if (this.selectedTypeIndex === 0) {
                this.FeatureTag('前壳缝隙闭合度')
                this.FeatureTag('导风板水平状态')
                this.FeatureTag('壁挂背板卡扣')
                this.FeatureTag('右侧能效贴纸')
              } else {
                this.FeatureTag('底部进风栅格')
                this.FeatureTag('触控面板划痕')
                this.FeatureTag('防倾倒底座')
                this.FeatureTag('机身Logo居中度')
              }
            }
            .width(CommonConstants.FULL_PERCENT)
          }
          .cardStyle()

          // 卡片 C：能效标准与基准 (数据可视化)
          Column() {
            Row() {
              this.SectionTitle('能效与检测基准', '#66BB6A')
            }
            .width(CommonConstants.FULL_PERCENT)
            .margin({ bottom: 16 })

            Row({ space: 20 }) {
              // 模拟标准标签图
              Stack() {
                Rect().width(90).height(125).fill('#F8FAFC').radius(12)
                  .border({ width: 1, color: '#E2E8F0' })
                Image($r('app.media.ic_public_app')) // 实际开发请更换为能效标签Icon
                  .width(44).height(44).opacity(0.4)
              }
              .shadow({ radius: 10, color: 'rgba(66, 165, 245, 0.1)', offsetY: 4 })

              Column() {
                this.InfoRow('能效等级', this.selectedTypeIndex === 0 ? '一级能效' : '新一级能效', true, '#42A5F5')
                this.InfoRow('额定制冷量', this.selectedTypeIndex === 0 ? '3500 W' : '7200 W')
                this.InfoRow('APF 目标值', this.selectedTypeIndex === 0 ? '≥ 5.27' : '≥ 4.75', true, '#66BB6A')
                this.InfoRow('检测容差', '± 0.05%')
              }
              .layoutWeight(1)
              .alignItems(HorizontalAlign.Start)
            }
            .width(CommonConstants.FULL_PERCENT)
          }
          .cardStyle()

          // ---------------------------------------------------------
          // 4. 操作触发区
          // ---------------------------------------------------------
          Column() {
            Button('加载模型并开启实时监控')
              .width(CommonConstants.FULL_PERCENT)
              .height(52)
              .type(ButtonType.Normal)
              .borderRadius(14)
              .fontSize(16)
              .fontWeight(FontWeight.Bold)
              .fontColor('#FFFFFF')
              .backgroundColor('#42A5F5')
              .shadow({ radius: 20, color: 'rgba(66, 165, 245, 0.35)', offsetY: 8 })
              .onClick(() => {
                this.appPathStack.pushPathByName('RealTimeMonitoring', null);
              })
          }
          .margin({ top: 10, bottom: 30 })

        }
        .padding({ left: 16, right: 16, top: 10, bottom: 20 })
        .width(CommonConstants.FULL_PERCENT)
      }
      .scrollBar(BarState.Off)
      .edgeEffect(EdgeEffect.Spring)
      .height(CommonConstants.FULL_PERCENT)
    }
    .height(CommonConstants.FULL_PERCENT)
    .backgroundColor('#F5F7FA')
  }

  // =========================================================
  // 辅助构建子组件 (Reusable Builders)
  // =========================================================

  // 形态切换器：采用胶囊式平滑切换设计
  @Builder
  SegmentControl() {
    Row() {
      this.SegmentItem('壁挂式 (KFR-35)', 0)
      this.SegmentItem('立柜式 (KFR-72)', 1)
    }
    .width('85%')
    .height(40)
    .backgroundColor('rgba(0,0,0,0.05)')
    .borderRadius(12)
    .padding(3)
  }

  @Builder
  SegmentItem(text: string, index: number) {
    Text(text)
      .layoutWeight(1)
      .textAlign(TextAlign.Center)
      .fontSize(13)
      .fontColor(this.selectedTypeIndex === index ? '#42A5F5' : '#64748B')
      .fontWeight(this.selectedTypeIndex === index ? FontWeight.Bold : FontWeight.Normal)
      .height(CommonConstants.FULL_PERCENT)
      .backgroundColor(this.selectedTypeIndex === index ? '#FFFFFF' : 'transparent')
      .borderRadius(9)
      .shadow(this.selectedTypeIndex === index ? { radius: 6, color: 'rgba(0,0,0,0.08)', offsetY: 2 } : null)
      .onClick(() => {
        this.getUIContext()?.animateTo({ duration: 350, curve: Curve.FastOutSlowIn }, () => {
          this.selectedTypeIndex = index;
        })
      })
  }

  @Builder
  SectionTitle(title: string, accentColor: string) {
    Row({ space: 8 }) {
      Rect().width(4).height(18).radius(2).fill(accentColor)
      Text(title).fontSize(17).fontWeight(FontWeight.Bold).fontColor('#1E293B')
    }
  }

  @Builder
  StatusTag(text: string, color: string, bg: string) {
    Text(text)
      .fontSize(11)
      .fontColor(color)
      .backgroundColor(bg)
      .padding({ left: 10, right: 10, top: 5, bottom: 5 })
      .borderRadius(20)
      .fontWeight(FontWeight.Bold)
  }

  @Builder
  TagItem(text: string, color: string, bg: string) {
    Text(text)
      .fontSize(11)
      .fontColor(color)
      .backgroundColor(bg)
      .padding({ left: 8, right: 8, top: 4, bottom: 4 })
      .borderRadius(6)
  }

  @Builder
  InfoRow(label: string, value: string, isHighlight: boolean = false, highlightColor: string = '#1E293B') {
    Row() {
      Text(label).fontSize(14).fontColor('#64748B')
      Blank()
      Text(value)
        .fontSize(14)
        .fontColor(isHighlight ? highlightColor : '#1E293B')
        .fontWeight(isHighlight ? FontWeight.Bold : FontWeight.Medium)
    }
    .width(CommonConstants.FULL_PERCENT)
    .padding({ top: 12, bottom: 12 })
  }

  @Builder
  SpecBox(label: string, value: string, unit: string) {
    Column({ space: 4 }) {
      Text(label).fontSize(12).fontColor('#94A3B8')
      Row({ space: 4 }) {
        Text(value).fontSize(18).fontWeight(FontWeight.Bold).fontColor('#1E293B')
        Text(unit).fontSize(12).fontColor('#64748B').margin({ top: 4 })
      }
    }
    .layoutWeight(1)
    .alignItems(HorizontalAlign.Start)
    .padding(14)
    .backgroundColor('#F8FAFC')
    .borderRadius(10)
    .border({ width: 1, color: '#F1F5F9' })
  }

  @Builder
  FeatureTag(text: string) {
    Row() {
      Circle({ width: 6, height: 6 }).fill('#8B5CF6').margin({ right: 8 })
      Text(text).fontSize(12).fontColor('#475569')
    }
    .padding({ left: 12, right: 14, top: 8, bottom: 8 })
    .backgroundColor('#F1F5F9')
    .borderRadius(20)
  }
}

// ---------------------------------------------------------
// 5. 全局共享样式扩展
// ---------------------------------------------------------
@Styles function cardStyle() {
  .width(CommonConstants.FULL_PERCENT)
  .padding(20)
  .backgroundColor('#FFFFFF')
  .borderRadius(20)
  .shadow({
    radius: 20,
    color: 'rgba(66, 165, 245, 0.06)',
    offsetY: 8
  })
}

@Builder
export function ProductModelDetailBuilder() {
  ProductModelDetail()
}