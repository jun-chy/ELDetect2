import { TraceabilityStatistics, RecordStatus } from '../viewmodel/DataTraceabilityModuleData';
import DataTraceabilityModel from '../viewmodel/DataTraceabilityModuleData';
import { BreakpointConstants } from '../common/BreakpointConstants';
import { MorandiGreenTheme } from '../common/MorandiGreenTheme';

interface StatCardParams {
  title: string;
  value: string;
  subtitle: string;
  color: string;
}

interface StatusBarItemParams {
  label: string;
  count: number;
  percentage: string;
  color: ResourceColor;
}

@Component
export struct DataTraceabilityStatsModule {
  @StorageLink('currentWidthBreakpoint') currentWidthBreakpoint: string = BreakpointConstants.BREAKPOINT_LG;
  @State statistics: TraceabilityStatistics = new TraceabilityStatistics();
  @State isLoading: boolean = true;
  @Prop @Watch('onRefreshKeyChange') refreshKey: number = 0;

  aboutToAppear() {
    this.loadStatistics();
  }

  onRefreshKeyChange() {
    this.loadStatistics();
  }

  private loadStatistics(): void {
    this.isLoading = true;
    DataTraceabilityModel.loadAllRecords().then(() => {
      this.statistics = DataTraceabilityModel.getStatistics();
      this.isLoading = false;
    }).catch(() => {
      this.isLoading = false;
    });
  }

  build() {
    Column({ space: 10 }) {
      Row() {
        Text('数据统计概览')
          .fontSize($r('app.integer.subtitle_text_L'))
          .fontWeight(FontWeight.Bold)
          .fontColor(MorandiGreenTheme.brandPrimary);

        Blank();

        Text('实时更新')
          .fontSize($r('app.integer.body_text_S'))
          .fontColor(MorandiGreenTheme.textMuted);
      }
      .width('100%');

      if (this.isLoading) {
        Column({ space: 10 }) {
          LoadingProgress()
            .width(40)
            .height(40)
            .color(MorandiGreenTheme.brandPrimary);

          Text('正在加载数据…')
            .fontSize($r('app.integer.body_text_S'))
            .fontColor(MorandiGreenTheme.textMuted);
        }
        .width('100%')
        .height(140)
        .justifyContent(FlexAlign.Center);
      } else {
        Grid() {
          GridItem() {
            this.StatCard({
              title: '总检测数',
              value: this.statistics.totalRecords.toString(),
              subtitle: '累计记录',
              color: MorandiGreenTheme.brandPrimaryDeep
            });
          }
          GridItem() {
            this.StatCard({
              title: '正常记录',
              value: this.statistics.normalCount.toString(),
              subtitle: '无缺陷',
              color: MorandiGreenTheme.success
            });
          }
          GridItem() {
            this.StatCard({
              title: '异常记录',
              value: this.statistics.abnormalCount.toString(),
              subtitle: '高风险',
              color: MorandiGreenTheme.danger
            });
          }
          GridItem() {
            this.StatCard({
              title: '待审核',
              value: this.statistics.reviewedCount.toString(),
              subtitle: '需复核',
              color: MorandiGreenTheme.warning
            });
          }
        }
        .columnsTemplate(this.currentWidthBreakpoint === BreakpointConstants.BREAKPOINT_LG ? '1fr 1fr 1fr 1fr' : '1fr 1fr')
        .columnsGap(10)
        .rowsGap(10)
        .width('100%');
      }
    }
    .width('100%')
    .padding(14)
    .backgroundColor(MorandiGreenTheme.softGlow)
    .borderRadius(18)
    .border({ width: 1, color: MorandiGreenTheme.surfaceCardBorder });
  }

  @Builder
  StatCard($$: StatCardParams) {
    Column({ space: 6 }) {
      Text($$.value)
        .fontSize($r('app.integer.title_text_S'))
        .fontWeight(FontWeight.Bold)
        .fontColor($$.color)
        .width('100%');

      Text($$.title)
        .fontSize($r('app.integer.body_text_M'))
        .fontWeight(FontWeight.Medium)
        .fontColor(MorandiGreenTheme.textPrimary)
        .width('100%');

      Text($$.subtitle)
        .fontSize($r('app.integer.caption_text_L'))
        .fontColor(MorandiGreenTheme.textMuted)
        .width('100%');
    }
    .height(112)
    .width('100%')
    .padding(12)
    .alignItems(HorizontalAlign.Start)
    .justifyContent(FlexAlign.Center)
    .backgroundColor(MorandiGreenTheme.surfaceCard)
    .borderRadius(14)
    .border({ width: 1, color: MorandiGreenTheme.surfaceCardBorder });
  }
}

@Component
export struct StatusDistributionModule {
  @StorageLink('currentWidthBreakpoint') currentWidthBreakpoint: string = BreakpointConstants.BREAKPOINT_LG;
  @State statistics: TraceabilityStatistics = new TraceabilityStatistics();
  @State isLoading: boolean = true;
  @Prop @Watch('onRefreshKeyChange') refreshKey: number = 0;

  aboutToAppear() {
    this.loadStatistics();
  }

  onRefreshKeyChange() {
    this.loadStatistics();
  }

  private loadStatistics(): void {
    this.isLoading = true;
    DataTraceabilityModel.loadAllRecords().then(() => {
      this.statistics = DataTraceabilityModel.getStatistics();
      this.isLoading = false;
    }).catch(() => {
      this.isLoading = false;
    });
  }

  private getStatusLabel(status: RecordStatus): string {
    switch (status) {
      case RecordStatus.NORMAL:
        return '正常';
      case RecordStatus.ABNORMAL:
        return '异常';
      case RecordStatus.REVIEWED:
        return '待审核';
      case RecordStatus.RESOLVED:
        return '已解决';
      default:
        return '未知';
    }
  }

  private getStatusColor(status: RecordStatus): ResourceColor {
    switch (status) {
      case RecordStatus.NORMAL:
        return MorandiGreenTheme.success;
      case RecordStatus.ABNORMAL:
        return MorandiGreenTheme.danger;
      case RecordStatus.REVIEWED:
        return MorandiGreenTheme.warning;
      case RecordStatus.RESOLVED:
        return '#2E6E8E';
      default:
        return MorandiGreenTheme.textMuted;
    }
  }

  private getStatusCount(status: RecordStatus): number {
    switch (status) {
      case RecordStatus.NORMAL:
        return this.statistics.normalCount;
      case RecordStatus.ABNORMAL:
        return this.statistics.abnormalCount;
      case RecordStatus.REVIEWED:
        return this.statistics.reviewedCount;
      case RecordStatus.RESOLVED:
        return this.statistics.resolvedCount;
      default:
        return 0;
    }
  }

  private getPercentage(count: number): string {
    const total: number = this.statistics.filteredRecords > 0 ? this.statistics.filteredRecords : 1;
    const percentage: number = Math.round(count / total * 100);
    return `${percentage}%`;
  }

  build() {
    Column({ space: 10 }) {
      Text('状态分布')
        .fontSize($r('app.integer.subtitle_text_L'))
        .fontWeight(FontWeight.Bold)
        .fontColor(MorandiGreenTheme.brandPrimary)
        .width('100%');

      if (this.isLoading) {
        Column() {
          LoadingProgress()
            .width(36)
            .height(36)
            .color(MorandiGreenTheme.brandPrimary);
        }
        .width('100%')
        .height(120)
        .justifyContent(FlexAlign.Center);
      } else {
        Row({ space: 8 }) {
          ForEach([RecordStatus.NORMAL, RecordStatus.ABNORMAL, RecordStatus.REVIEWED, RecordStatus.RESOLVED],
            (status: RecordStatus) => {
              this.BarChartItem({
                label: this.getStatusLabel(status),
                count: this.getStatusCount(status),
                percentage: this.getPercentage(this.getStatusCount(status)),
                color: this.getStatusColor(status)
              });
            }, (status: RecordStatus) => status.toString());
        }
        .width('100%')
        .height(172)
        .alignItems(VerticalAlign.Bottom);
      }
    }
    .width('100%')
    .padding(14)
    .backgroundColor(MorandiGreenTheme.softGlow)
    .borderRadius(18)
    .border({ width: 1, color: MorandiGreenTheme.surfaceCardBorder });
  }

  @Builder
  BarChartItem($$: StatusBarItemParams) {
    Column({ space: 6 }) {
      Text($$.count.toString())
        .fontSize($r('app.integer.body_text_S'))
        .fontWeight(FontWeight.Bold)
        .fontColor($$.color);

      Column()
        .width(24)
        .height(Math.max((Number($$.percentage.replace('%', '')) / 100) * 90, 6))
        .backgroundColor($$.color)
        .borderRadius({ topLeft: 4, topRight: 4, bottomLeft: 0, bottomRight: 0 });

      Text($$.label)
        .fontSize($r('app.integer.caption_text_L'))
        .fontColor(MorandiGreenTheme.textSecondary);

      Text($$.percentage)
        .fontSize($r('app.integer.caption_text_L'))
        .fontColor(MorandiGreenTheme.textMuted);
    }
    .layoutWeight(1)
    .height('100%')
    .justifyContent(FlexAlign.End)
    .alignItems(HorizontalAlign.Center)
    .padding({ top: 6, bottom: 6 })
    .backgroundColor(MorandiGreenTheme.surfaceCard)
    .borderRadius(12);
  }
}
