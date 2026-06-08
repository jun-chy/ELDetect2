import { DataTraceabilitySearchModule } from '../view/DataTraceabilitySearchModule';
import { DataTraceabilityStatsModule } from '../view/DataTraceabilityStatsModule';
import { StatusDistributionModule } from '../view/DataTraceabilityStatsModule';
import { DataTraceabilityListModule } from '../view/DataTraceabilityListModule';
import { DataTraceabilityExportModule } from '../view/DataTraceabilityExportModule';
import { BreakpointConstants } from '../common/BreakpointConstants';
import { MorandiGreenTheme } from '../common/MorandiGreenTheme';

@Component
export struct DataTraceability {
  @StorageLink('currentWidthBreakpoint') currentWidthBreakpoint: string = BreakpointConstants.BREAKPOINT_LG;
  private scroller: Scroller = new Scroller();
  @State refreshKey: number = 0;

  build() {
    Column() {
      this.PageHeader();

      Scroll(this.scroller) {
        if (this.currentWidthBreakpoint === BreakpointConstants.BREAKPOINT_LG ||
          this.currentWidthBreakpoint === BreakpointConstants.BREAKPOINT_XL) {
          this.TabletLayout();
        } else {
          this.PhoneLayout();
        }
      }
      .scrollable(ScrollDirection.Vertical)
      .scrollBar(BarState.Auto)
      .edgeEffect(EdgeEffect.Spring)
      .layoutWeight(1)
      .width('100%')
    }
    .width('100%')
    .height('100%')
    .padding({ left: 16, right: 16, top: 10, bottom: 8 })
    .backgroundColor(MorandiGreenTheme.bgLayer2)
  }

  @Builder
  PageHeader() {
    Row() {
      Column({ space: 4 }) {
        Text('数据追溯中心')
          .fontSize($r('app.integer.title_text_S'))
          .fontWeight(FontWeight.Bold)
          .fontColor(MorandiGreenTheme.brandPrimary);

        Text('检测记录、状态流转与导出归档')
          .fontSize($r('app.integer.body_text_S'))
          .fontColor(MorandiGreenTheme.textMuted);
      }
      .alignItems(HorizontalAlign.Start);

      Blank();

      Button('刷新数据')
        .height(38)
        .fontSize($r('app.integer.body_text_S'))
        .fontWeight(FontWeight.Medium)
        .fontColor(MorandiGreenTheme.textOnBrand)
        .backgroundColor(MorandiGreenTheme.brandPrimaryDeep)
        .borderRadius(14)
        .onClick(() => {
          this.refreshKey++;
        });
    }
    .width('100%')
    .padding({ left: 18, right: 18, top: 14, bottom: 14 })
    .backgroundColor(MorandiGreenTheme.softGlow)
    .borderRadius(20)
    .border({ width: 1, color: MorandiGreenTheme.surfaceCardBorder })
    .shadow({
      radius: 12,
      color: MorandiGreenTheme.shadowSoft,
      offsetX: 0,
      offsetY: 4
    })
    .margin({ bottom: 12 });
  }

  @Builder
  TabletLayout() {
    Column({ space: 12 }) {
      DataTraceabilitySearchModule({ onFilterChanged: () => this.refreshKey++ });

      Row({ space: 12 }) {
        Column({ space: 12 }) {
          DataTraceabilityStatsModule({ refreshKey: this.refreshKey });
          StatusDistributionModule({ refreshKey: this.refreshKey });
        }
        .layoutWeight(1);

        Column({ space: 12 }) {
          DataTraceabilityListModule({ refreshKey: this.refreshKey });
          DataTraceabilityExportModule();
        }
        .layoutWeight(1);
      }
      .width('100%');
    }
    .width('100%')
    .padding({ bottom: 12 });
  }

  @Builder
  PhoneLayout() {
    Column({ space: 12 }) {
      DataTraceabilitySearchModule({ onFilterChanged: () => this.refreshKey++ });
      DataTraceabilityStatsModule({ refreshKey: this.refreshKey });
      StatusDistributionModule({ refreshKey: this.refreshKey });
      DataTraceabilityListModule({ refreshKey: this.refreshKey });
      DataTraceabilityExportModule();
    }
    .width('100%')
    .padding({ bottom: 12 });
  }
}
