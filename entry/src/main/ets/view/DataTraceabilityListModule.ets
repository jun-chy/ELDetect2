import { DetectionRecord, SimpleDetectionResult } from '../util/DetectionRecord';
import { RecordStatus } from '../viewmodel/DataTraceabilityModuleData';
import DataTraceabilityModel from '../viewmodel/DataTraceabilityModuleData';
import { BreakpointConstants } from '../common/BreakpointConstants';
import { MorandiGreenTheme } from '../common/MorandiGreenTheme';

interface RecordCardParams {
  record: DetectionRecord;
  index: number;
}

interface DetailItemParams {
  label: string;
  value: string;
  color?: ResourceColor;
}

interface LabelOffsets {
  x: number | null;
  y: number | null;
}

@Component
export struct DataTraceabilityListModule {
  @StorageLink('currentWidthBreakpoint') currentWidthBreakpoint: string = BreakpointConstants.BREAKPOINT_LG;
  @State records: DetectionRecord[] = [];
  @State isLoading: boolean = true;
  @State expandedIds: string[] = [];
  private scroller: Scroller = new Scroller();
  @Prop @Watch('onRefreshKeyChange') refreshKey: number = 0;

  aboutToAppear() {
    this.loadData();
  }

  onRefreshKeyChange() {
    this.loadData();
  }

  private loadData(): void {
    this.isLoading = true;
    DataTraceabilityModel.loadAllRecords().then(() => {
      this.records = DataTraceabilityModel.filteredRecords;
      this.isLoading = false;
    }).catch(() => {
      this.isLoading = false;
    });
  }

  private isExpanded(id: string): boolean {
    return this.expandedIds.includes(id);
  }

  private toggleExpanded(id: string): void {
    const index: number = this.expandedIds.indexOf(id);
    if (index > -1) {
      this.expandedIds.splice(index, 1);
    } else {
      this.expandedIds.push(id);
    }
    this.expandedIds = [...this.expandedIds];
  }

  private formatDisplayTime(timestamp: number): string {
    const date: Date = new Date(timestamp);
    const year: number = date.getFullYear();
    const month: number = date.getMonth() + 1;
    const day: number = date.getDate();
    const hours: number = date.getHours();
    const minutes: number = date.getMinutes();

    const monthStr: string = month < 10 ? '0' + month : '' + month;
    const dayStr: string = day < 10 ? '0' + day : '' + day;
    const hoursStr: string = hours < 10 ? '0' + hours : '' + hours;
    const minutesStr: string = minutes < 10 ? '0' + minutes : '' + minutes;

    return `${year}-${monthStr}-${dayStr} ${hoursStr}:${minutesStr}`;
  }

  private getRecordStatus(record: DetectionRecord): RecordStatus {
    if (record.hasDefects) {
      const hasHighConfidence: boolean = record.detectionResults.some(r => r.conf > 0.8);
      return hasHighConfidence ? RecordStatus.ABNORMAL : RecordStatus.REVIEWED;
    }
    return RecordStatus.NORMAL;
  }

  private getStatusText(status: RecordStatus): string {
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

  private getLabelPositionText(record: DetectionRecord): string {
    const parsedOk: boolean | null = this.getLabelOk(record);
    if (parsedOk === true) {
      return '位置合规';
    }
    if (parsedOk === false) {
      return '位置偏差';
    }
    return '未判定';
  }

  private getLabelPositionColor(record: DetectionRecord): ResourceColor {
    const parsedOk: boolean | null = this.getLabelOk(record);
    if (parsedOk === true) {
      return MorandiGreenTheme.success;
    }
    if (parsedOk === false) {
      return MorandiGreenTheme.danger;
    }
    return MorandiGreenTheme.textMuted;
  }

  private getLabelOffsetText(record: DetectionRecord): string {
    const offsets = this.getLabelOffsets(record);
    const x: number | null = offsets.x;
    const y: number | null = offsets.y;
    if (x === null || y === null) {
      return '--';
    }
    return `水平${x}% / 垂直${y}%`;
  }

  private getLabelOk(record: DetectionRecord): boolean | null {
    if (record.labelPositionOk !== null && record.labelPositionOk !== undefined) {
      return record.labelPositionOk;
    }
    const msg: string = record.labelPosition || '';
    if (!msg) {
      return null;
    }
    if (msg.includes('无法判定') || msg.includes('未判定')) {
      return null;
    }
    if (msg.startsWith('位置合规') || msg.includes('位置合规')) {
      return true;
    }
    if (msg.startsWith('位置偏差') || msg.includes('位置偏差')) {
      return false;
    }
    return null;
  }

  private getLabelOffsets(record: DetectionRecord): LabelOffsets {
    if (record.labelOffsetXRatio !== null && record.labelOffsetXRatio !== undefined &&
      record.labelOffsetYRatio !== null && record.labelOffsetYRatio !== undefined) {
      return { x: record.labelOffsetXRatio, y: record.labelOffsetYRatio } as LabelOffsets;
    }
    const msg: string = record.labelPosition || '';
    if (!msg) {
      return { x: null, y: null } as LabelOffsets;
    }
    const match = msg.match(/水平偏移\s*([0-9.]+)%\s*\/\s*垂直偏移\s*([0-9.]+)%/);
    if (!match || match.length < 3) {
      return { x: null, y: null } as LabelOffsets;
    }
    const x = Number(match[1]);
    const y = Number(match[2]);
    if (!isFinite(x) || !isFinite(y)) {
      return { x: null, y: null } as LabelOffsets;
    }
    return { x, y } as LabelOffsets;
  }

  build() {
    Column({ space: 10 }) {
      Row() {
        Text('检测记录列表')
          .fontSize($r('app.integer.subtitle_text_L'))
          .fontWeight(FontWeight.Bold)
          .fontColor(MorandiGreenTheme.brandPrimary);

        Blank();

        Text(`共 ${this.records.length} 条`)
          .fontSize($r('app.integer.body_text_S'))
          .fontColor(MorandiGreenTheme.textMuted);
      }
      .width('100%');

      if (this.isLoading) {
        Column({ space: 10 }) {
          LoadingProgress()
            .width(42)
            .height(42)
            .color(MorandiGreenTheme.brandPrimary);

          Text('记录加载中…')
            .fontSize($r('app.integer.body_text_S'))
            .fontColor(MorandiGreenTheme.textMuted);
        }
        .width('100%')
        .height(180)
        .justifyContent(FlexAlign.Center);
      } else if (this.records.length === 0) {
        Column({ space: 8 }) {
          Text('暂无检测记录')
            .fontSize($r('app.integer.body_text_L'))
            .fontWeight(FontWeight.Medium)
            .fontColor(MorandiGreenTheme.textSecondary);

          Text('请先执行检测，追溯数据将自动同步到此处')
            .fontSize($r('app.integer.body_text_S'))
            .fontColor(MorandiGreenTheme.textMuted);
        }
        .width('100%')
        .height(180)
        .justifyContent(FlexAlign.Center);
      } else {
        List({ scroller: this.scroller }) {
          ForEach(this.records, (record: DetectionRecord, index: number) => {
            ListItem() {
              this.RecordCard({
                record: record,
                index: index
              });
            }
            .padding({ bottom: 10 });
          }, (record: DetectionRecord) => record.id);
        }
        .width('100%')
        .height(this.currentWidthBreakpoint === BreakpointConstants.BREAKPOINT_LG ? 520 : 420)
        .scrollBar(BarState.Auto)
        .edgeEffect(EdgeEffect.Spring);
      }
    }
    .width('100%')
    .padding(14)
    .backgroundColor(MorandiGreenTheme.softGlow)
    .borderRadius(18)
    .border({ width: 1, color: MorandiGreenTheme.surfaceCardBorder });
  }

  @Builder
  RecordCard($$: RecordCardParams) {
    Column({ space: 10 }) {
      Row() {
        Column({ space: 4 }) {
          Text($$.record.id.substring(0, 8))
            .fontSize($r('app.integer.body_text_M'))
            .fontWeight(FontWeight.Medium)
            .fontColor(MorandiGreenTheme.textPrimary)
            .width('100%');

          Text(this.formatDisplayTime($$.record.timestamp))
            .fontSize($r('app.integer.caption_text_L'))
            .fontColor(MorandiGreenTheme.textMuted)
            .width('100%');
        }
        .layoutWeight(1)
        .alignItems(HorizontalAlign.Start);

        Text(this.getStatusText(this.getRecordStatus($$.record)))
          .fontSize($r('app.integer.caption_text_L'))
          .fontWeight(FontWeight.Medium)
          .padding({ left: 10, right: 10, top: 5, bottom: 5 })
          .borderRadius(999)
          .backgroundColor(`${this.getStatusColor(this.getRecordStatus($$.record))}1A`)
          .fontColor(this.getStatusColor(this.getRecordStatus($$.record)));
      }
      .width('100%');

      Row() {
        this.DetailItem({ label: '缺陷', value: $$.record.hasDefects ? `${$$.record.defectCount} 个` : '无', color: $$.record.hasDefects ? MorandiGreenTheme.danger : MorandiGreenTheme.success });
        this.DetailItem({ label: '模型', value: $$.record.detectionParams.modelName });
        this.DetailItem({ label: '标签定位', value: this.getLabelPositionText($$.record), color: this.getLabelPositionColor($$.record) });
      }
      .width('100%');

      Row() {
        Text(this.getLabelOffsetText($$.record))
          .fontSize($r('app.integer.caption_text_L'))
          .fontColor(MorandiGreenTheme.textMuted);

        Blank();

        Text(this.isExpanded($$.record.id) ? '收起详情' : '展开详情')
          .fontSize($r('app.integer.body_text_S'))
          .fontWeight(FontWeight.Medium)
          .fontColor(MorandiGreenTheme.brandPrimaryDeep)
          .onClick(() => {
            this.toggleExpanded($$.record.id);
          });
      }
      .width('100%');

      if (this.isExpanded($$.record.id)) {
        Column({ space: 6 }) {
          Divider()
            .color(MorandiGreenTheme.surfaceCardBorder);

          this.DetailItem({ label: '设备ID', value: $$.record.deviceId || '--' });
          this.DetailItem({ label: '输入尺寸', value: `${$$.record.detectionParams.modelInputWidth}x${$$.record.detectionParams.modelInputHeight}` });
          this.DetailItem({ label: '阈值', value: `${($$.record.detectionParams.confThreshold * 100).toFixed(1)}%` });

          if ($$.record.detectionResults.length > 0) {
            Text('检测结果')
              .fontSize($r('app.integer.body_text_S'))
              .fontWeight(FontWeight.Medium)
              .fontColor(MorandiGreenTheme.textSecondary)
              .width('100%')
              .margin({ top: 2 });

            ForEach($$.record.detectionResults, (result: SimpleDetectionResult, index: number) => {
              Row() {
                Text(`#${index + 1}`)
                  .fontSize($r('app.integer.caption_text_L'))
                  .fontColor(MorandiGreenTheme.textMuted)
                  .width(42);

                Text(`类型${result.class}`)
                  .fontSize($r('app.integer.body_text_S'))
                  .fontColor(MorandiGreenTheme.textPrimary)
                  .width(82);

                Text(`置信度 ${(result.conf * 100).toFixed(1)}%`)
                  .fontSize($r('app.integer.body_text_S'))
                  .fontColor(MorandiGreenTheme.textSecondary)
                  .layoutWeight(1);
              }
              .width('100%')
              .padding({ top: 4, bottom: 4 });
            }, (result: SimpleDetectionResult, index: number) => index.toString());
          }
        }
        .width('100%')
        .padding({ left: 10, right: 10, top: 8, bottom: 8 })
        .backgroundColor('#FFFFFF')
        .borderRadius(10)
        .border({ width: 1, color: MorandiGreenTheme.surfaceCardBorder });
      }
    }
    .width('100%')
    .padding(12)
    .backgroundColor(MorandiGreenTheme.surfaceCard)
    .borderRadius(14)
    .border({ width: 1, color: MorandiGreenTheme.surfaceCardBorder });
  }

  @Builder
  DetailItem($$: DetailItemParams) {
    Row() {
      Text($$.label)
        .fontSize($r('app.integer.caption_text_L'))
        .fontColor(MorandiGreenTheme.textMuted)
        .width(66);

      Text($$.value)
        .fontSize($r('app.integer.body_text_S'))
        .fontColor($$.color ? $$.color : MorandiGreenTheme.textPrimary)
        .fontWeight(FontWeight.Medium)
        .layoutWeight(1)
        .maxLines(1)
        .textOverflow({ overflow: TextOverflow.Ellipsis });
    }
    .layoutWeight(1)
    .margin({ right: 8 });
  }
}
