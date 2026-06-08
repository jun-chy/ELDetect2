
import { fileIo } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { DetectionRecord } from './DetectionRecord';

const TAG: string = 'DetectionRecordExporter';
const DOMAIN: number = 0xFF00;

interface DetectionResultExport {
  x: number;
  y: number;
  w: number;
  h: number;
  class: number;
  conf: number;
  confPercent: string;
}

interface DetectionParamsExport {
  modelName: string;
  modelInputHeight: number;
  modelInputWidth: number;
  confThreshold: number;
  maxResults: number;
  nmsThreshold: number;
}

interface RecordDataExport {
  id: string;
  timestamp: number;
  formattedTime: string;
  deviceId: string;
  originalImageUri: string;
  renderedImageUri: string;
  hasDefects: boolean;
  defectCount: number;
  detectionParams: DetectionParamsExport;
  detectionResults: DetectionResultExport[];
}

export class DetectionRecordExporter {
  private static instance: DetectionRecordExporter;
  private exportDir: string;

  private constructor() {
    this.exportDir = '/data/storage/el2/base/cache/exports';
  }

  public static getInstance(): DetectionRecordExporter {
    if (!DetectionRecordExporter.instance) {
      DetectionRecordExporter.instance = new DetectionRecordExporter();
    }
    return DetectionRecordExporter.instance;
  }

  private async ensureExportDirExists(): Promise<void> {
    let exists = false;
    try {
      exists = await fileIo.access(this.exportDir);
    } catch {
      exists = false;
    }
    
    if (!exists) {
      try {
        await fileIo.mkdir(this.exportDir);
        hilog.info(DOMAIN, TAG, 'Created export directory: %{public}s', this.exportDir);
      } catch (error) {
        hilog.error(DOMAIN, TAG, 'Failed to create export directory: %{public}s', String(error));
      }
    }
  }

  private formatTimestamp(timestamp: number): string {
    const date: Date = new Date(timestamp);
    const year: number = date.getFullYear();
    const month: number = date.getMonth() + 1;
    const day: number = date.getDate();
    const hours: number = date.getHours();
    const minutes: number = date.getMinutes();
    const seconds: number = date.getSeconds();

    const monthStr: string = month < 10 ? '0' + month : '' + month;
    const dayStr: string = day < 10 ? '0' + day : '' + day;
    const hoursStr: string = hours < 10 ? '0' + hours : '' + hours;
    const minutesStr: string = minutes < 10 ? '0' + minutes : '' + minutes;
    const secondsStr: string = seconds < 10 ? '0' + seconds : '' + seconds;

    return `${year}-${monthStr}-${dayStr} ${hoursStr}:${minutesStr}:${secondsStr}`;
  }

  private escapeCsvValue(value: string): string {
    if (value.includes(',') || value.includes('"') || value.includes('\n')) {
      return '"' + value.replace(/"/g, '""') + '"';
    }
    return value;
  }

  public async exportToCsv(records: DetectionRecord[]): Promise<string> {
    await this.ensureExportDirExists();

    const csvLines: string[] = [];
    csvLines.push('ID,检测时间,设备ID,原始图片URI,渲染图片URI,是否有缺陷,缺陷数量,模型名称,置信度阈值,缺陷详情');

    for (let i = 0; i < records.length; i++) {
      const record: DetectionRecord = records[i];
      const defectDetails: string[] = [];

      for (let j = 0; j < record.detectionResults.length; j++) {
        const result = record.detectionResults[j];
        defectDetails.push(`类型${result.class}:置信度${(result.conf * 100).toFixed(1)}%`);
      }

      const line: string = [
        this.escapeCsvValue(record.id),
        this.escapeCsvValue(this.formatTimestamp(record.timestamp)),
        this.escapeCsvValue(record.deviceId),
        this.escapeCsvValue(record.originalImageUri),
        this.escapeCsvValue(record.renderedImageUri),
        record.hasDefects ? '是' : '否',
        record.defectCount.toString(),
        this.escapeCsvValue(record.detectionParams.modelName),
        (record.detectionParams.confThreshold * 100).toFixed(1) + '%',
        this.escapeCsvValue(defectDetails.join('; '))
      ].join(',');

      csvLines.push(line);
    }

    const csvContent: string = csvLines.join('\n');
    const fileName: string = `detection_records_${Date.now()}.csv`;
    const filePath: string = `${this.exportDir}/${fileName}`;

    let file: fileIo.File | undefined = undefined;
    try {
      file = fileIo.openSync(filePath, fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
      fileIo.writeSync(file.fd, csvContent);
      hilog.info(DOMAIN, TAG, 'Exported CSV: %{public}s', filePath);
      return filePath;
    } finally {
      if (file) {
        fileIo.closeSync(file);
      }
    }
  }
  public async exportToJson(records: DetectionRecord[]): Promise<string> {
    await this.ensureExportDirExists();

    const exportData: RecordDataExport[] = [];
    for (let i = 0; i < records.length; i++) {
      const record: DetectionRecord = records[i];
      const detectionParamsExport: DetectionParamsExport = {
        modelName: record.detectionParams.modelName,
        modelInputHeight: record.detectionParams.modelInputHeight,
        modelInputWidth: record.detectionParams.modelInputWidth,
        confThreshold: record.detectionParams.confThreshold,
        maxResults: record.detectionParams.maxResults,
        nmsThreshold: record.detectionParams.nmsThreshold
      };

      const resultsArray: DetectionResultExport[] = [];
      for (let j = 0; j < record.detectionResults.length; j++) {
        const result = record.detectionResults[j];
        const detectionResult: DetectionResultExport = {
          x: result.x,
          y: result.y,
          w: result.w,
          h: result.h,
          class: result.class,
          conf: result.conf,
          confPercent: (result.conf * 100).toFixed(1) + '%'
        };
        resultsArray.push(detectionResult);
      }

      const recordData: RecordDataExport = {
        id: record.id,
        timestamp: record.timestamp,
        formattedTime: this.formatTimestamp(record.timestamp),
        deviceId: record.deviceId,
        originalImageUri: record.originalImageUri,
        renderedImageUri: record.renderedImageUri,
        hasDefects: record.hasDefects,
        defectCount: record.defectCount,
        detectionParams: detectionParamsExport,
        detectionResults: resultsArray
      };
      exportData.push(recordData);
    }

    const jsonContent: string = JSON.stringify(exportData, null, 2);
    const fileName: string = `detection_records_${Date.now()}.json`;
    const filePath: string = `${this.exportDir}/${fileName}`;

    let file: fileIo.File | undefined = undefined;
    try {
      file = fileIo.openSync(filePath, fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
      fileIo.writeSync(file.fd, jsonContent);
      hilog.info(DOMAIN, TAG, 'Exported JSON: %{public}s', filePath);
      return filePath;
    } finally {
      if (file) {
        fileIo.closeSync(file);
      }
    }
  }
}

export default DetectionRecordExporter.getInstance();
