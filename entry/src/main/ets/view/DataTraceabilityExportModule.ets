import DataTraceabilityModel from '../viewmodel/DataTraceabilityModuleData';
import { DetectionRecordExporter } from '../util/DetectionRecordExporter';
import { BreakpointConstants } from '../common/BreakpointConstants';
import { MorandiGreenTheme } from '../common/MorandiGreenTheme';

@Component
export struct DataTraceabilityExportModule {
  @StorageLink('currentWidthBreakpoint') currentWidthBreakpoint: string = BreakpointConstants.BREAKPOINT_LG;
  @State isExporting: boolean = false;
  @State exportMessage: string = '';
  @State showExportResult: boolean = false;

  private async exportToCsv(): Promise<void> {
    if (this.isExporting) {
      return;
    }
    this.isExporting = true;
    this.exportMessage = '正在导出 CSV...';

    try {
      const records = DataTraceabilityModel.filteredRecords;
      if (records.length === 0) {
        this.exportMessage = '当前无可导出数据';
        this.showExportResult = true;
        return;
      }
      const filePath = await DetectionRecordExporter.getInstance().exportToCsv(records);
      this.exportMessage = `CSV 导出成功：${filePath}`;
      this.showExportResult = true;
    } catch (error) {
      this.exportMessage = 'CSV 导出失败，请稍后重试';
      this.showExportResult = true;
    } finally {
      this.isExporting = false;
    }
  }

  private async exportToJson(): Promise<void> {
    if (this.isExporting) {
      return;
    }
    this.isExporting = true;
    this.exportMessage = '正在导出 JSON...';

    try {
      const records = DataTraceabilityModel.filteredRecords;
      if (records.length === 0) {
        this.exportMessage = '当前无可导出数据';
        this.showExportResult = true;
        return;
      }
      const filePath = await DetectionRecordExporter.getInstance().exportToJson(records);
      this.exportMessage = `JSON 导出成功：${filePath}`;
      this.showExportResult = true;
    } catch (error) {
      this.exportMessage = 'JSON 导出失败，请稍后重试';
      this.showExportResult = true;
    } finally {
      this.isExporting = false;
    }
  }

  build() {
    Column({ space: 10 }) {
      Text('数据导出')
        .fontSize($r('app.integer.subtitle_text_L'))
        .fontWeight(FontWeight.Bold)
        .fontColor(MorandiGreenTheme.brandPrimary)
        .width('100%');

      Row({ space: 10 }) {
        Button() {
          Row({ space: 8 }) {
            if (this.isExporting) {
              LoadingProgress()
                .width(18)
                .height(18)
                .color('#FFFFFF');
            }
            Text('导出 CSV')
              .fontSize($r('app.integer.body_text_M'))
              .fontWeight(FontWeight.Medium)
              .fontColor('#FFFFFF');
          }
        }
        .height(44)
        .layoutWeight(1)
        .borderRadius(12)
        .enabled(!this.isExporting)
        .backgroundColor(MorandiGreenTheme.brandPrimaryDeep)
        .onClick(() => {
          this.exportToCsv();
        });

        Button() {
          Row({ space: 8 }) {
            if (this.isExporting) {
              LoadingProgress()
                .width(18)
                .height(18)
                .color('#FFFFFF');
            }
            Text('导出 JSON')
              .fontSize($r('app.integer.body_text_M'))
              .fontWeight(FontWeight.Medium)
              .fontColor('#FFFFFF');
          }
        }
        .height(44)
        .layoutWeight(1)
        .borderRadius(12)
        .enabled(!this.isExporting)
        .backgroundColor(MorandiGreenTheme.success)
        .onClick(() => {
          this.exportToJson();
        });
      }
      .width('100%');

      if (this.showExportResult) {
        Text(this.exportMessage)
          .fontSize($r('app.integer.body_text_S'))
          .fontColor(this.exportMessage.includes('成功') ? MorandiGreenTheme.success : MorandiGreenTheme.danger)
          .width('100%')
          .maxLines(2)
          .textOverflow({ overflow: TextOverflow.Ellipsis });
      }
    }
    .width('100%')
    .padding(14)
    .backgroundColor(MorandiGreenTheme.softGlow)
    .borderRadius(18)
    .border({ width: 1, color: MorandiGreenTheme.surfaceCardBorder });
  }
}
