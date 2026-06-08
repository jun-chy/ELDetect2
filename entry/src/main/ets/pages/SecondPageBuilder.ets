// SecondPageBuilder.ets
import { EmptyPagePathStack } from '../detail/EmptyPagePathStack'
import { SecondPageSearch } from '../detail/SecondPageSearch'
import { ProductModelDetail } from '../view/ProductModelDetail'
import { EnergyGradeDetail } from '../view/EnergyGradeDetail'
import { DataComparisonDetail } from '../view/DataComparisonDetail'
import { AccuracyReportDetail } from '../view/AccuracyReportDetail'

@Component
struct SimplePlaceholderPage {
  @Prop title: string = ''

  build() {
    Column({ space: 16 }) {
      Row()
        .width(64)
        .height(64)
        .borderRadius(32)
        .backgroundColor('#DCECB5')

      Text(this.title)
        .fontSize(28)
        .fontWeight(FontWeight.Bold)
        .fontColor('#125543')

      Text('这是当前功能的第二界面，后续可以继续补充具体功能与布局')
        .fontSize(18)
        .fontColor('#5D756B')
        .textAlign(TextAlign.Center)
        .maxLines(2)
    }
    .width('100%')
    .height('100%')
    .justifyContent(FlexAlign.Center)
    .alignItems(HorizontalAlign.Center)
    .backgroundColor('#FBFFF2')
  }
}
@Builder
export function PageMap(name: string) {
  // 统一的路由分发容器
  NavDestination() {
    if (name === 'SearchPage') {
      SecondPageSearch()
    } else if (name === 'ProductModelDetail') {
      ProductModelDetail()
    } else if (name === 'EnergyGradeDetail') {
      EnergyGradeDetail()
    } else if (name === 'DataComparisonDetail') {
      DataComparisonDetail()
    } else if (name === 'AccuracyReportDetail') {
      AccuracyReportDetail()
    } else if (name === 'DefectDetailPage') {
      SimplePlaceholderPage({ title: '缺陷详情页' })
    } else if (name === 'DefectProcessPage') {
      SimplePlaceholderPage({ title: '处理记录页' })
    } else if (name === 'DefectListMorePage') {
      SimplePlaceholderPage({ title: '更多缺陷记录页' })
    } else if (name === 'ExportReportPage') {
      SimplePlaceholderPage({ title: '导出报表页' })
    } else if (name === 'BatchProcessPage') {
      SimplePlaceholderPage({ title: '批量处理页' })
    } else if (name === 'ArchivePage') {
      SimplePlaceholderPage({ title: '记录归档页' })
    } else {
      EmptyPagePathStack()
    }
  }
  .hideTitleBar(false)
}
