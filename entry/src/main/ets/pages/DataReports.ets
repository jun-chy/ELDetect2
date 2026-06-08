import { DataReportsDashboardModule } from '../view/DataReportsDashboardModule';

@Component
export struct DataReports {
  build() {
    Column() {
      DataReportsDashboardModule()
    }
    .width('100%')
    .height('100%')
    .backgroundColor('#F3FBF6')
  }
}