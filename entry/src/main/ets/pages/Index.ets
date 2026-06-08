import { BreakpointConstants } from '../common/BreakpointConstants';
import { HomePage } from './HomePage';
import { DefectRecords } from './DefectRecords';
import { RealTimeMonitoring } from './RealTimeMonitoring';
import { DataReports } from './DataReports';
import { DataTraceability } from './DataTraceability';
import { ModelManagement } from './ModelManagement';
import { PageMap } from './SecondPageBuilder';

@Entry
@Component
struct Index {
  @State currentIndex: number = 0;
  private tabsController: TabsController = new TabsController();
  @Provide('appPathStack') appPathStack: NavPathStack = new NavPathStack();
  @StorageLink('currentWidthBreakpoint') currentWidthBreakpoint: string = BreakpointConstants.BREAKPOINT_SM;

  @Builder
  tabBuilder(title: string, targetIndex: number, icon: Resource) {
    Column() {
      Column({ space: 6 }) {
        Image(icon)
          .width('26vp')
          .height('26vp')
          .objectFit(ImageFit.Contain)
          .fillColor(this.currentIndex === targetIndex ? '#1FC46D' : '#4B4B4B')

        Text(title)
          .fontSize('13vp')
          .fontWeight(this.currentIndex === targetIndex ? FontWeight.Bold : FontWeight.Medium)
          .fontColor(this.currentIndex === targetIndex ? '#1FC46D' : '#4B4B4B')
          .textAlign(TextAlign.Center)
      }
      .width('100%')
      .height('92vp')
      .justifyContent(FlexAlign.Center)
      .alignItems(HorizontalAlign.Center)
      .backgroundColor(this.currentIndex === targetIndex ? '#DFF5E7' : Color.Transparent)
      .borderRadius(18)
    }
    .width('100%')
    .padding({ left: 10, right: 10, top: 4, bottom: 4 })
    .onClick(() => {
      this.currentIndex = targetIndex;
      this.tabsController.changeIndex(targetIndex);
      AppStorage.setOrCreate('mainTabIndex', targetIndex);
    })
  }

  build() {
    Navigation(this.appPathStack) {
      Tabs({
        barPosition: BarPosition.Start,
        controller: this.tabsController,
        index: this.currentIndex
      }) {
        TabContent() {
          HomePage({})
        }.tabBar(this.tabBuilder('首页', 0, $r("app.media.lib_icon_8")))

        TabContent() {
          RealTimeMonitoring()
        }.tabBar(this.tabBuilder('缺陷检测', 1, $r("app.media.lib_icon_3")))

        TabContent() {
          DefectRecords()
        }.tabBar(this.tabBuilder('缺陷记录', 2, $r("app.media.lib_icon_6")))

        TabContent() {
          DataReports()
        }.tabBar(this.tabBuilder('数据报告', 3, $r("app.media.lib_icon_4")))

        TabContent() {
          DataTraceability()
        }.tabBar(this.tabBuilder('数据追溯', 4, $r("app.media.lib_icon_1")))

        TabContent() {
          ModelManagement()
        }.tabBar(this.tabBuilder('模型管理', 5, $r("app.media.lib_icon_5")))
      }
      .vertical(true)
      .barWidth('120vp')
      .barHeight('100%')
      .barMode(BarMode.Fixed)
      .scrollable(false)
      .barBackgroundColor('#F6FBF5')
      .padding({ left: 8, right: 8, top: 18, bottom: 18 })
      .divider({ strokeWidth: 0 })
      .onChange((index: number) => {
        this.currentIndex = index
        AppStorage.setOrCreate('mainTabIndex', index)
      })
    }
    .backgroundColor('#EFFAED')
    .navDestination(PageMap)
    .hideTitleBar(true)
    .mode(NavigationMode.Stack)
  }
}
