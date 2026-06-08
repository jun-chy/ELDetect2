
import { fileIo } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { DetectionRecord, DetectionParam, SimpleDetectionResult } from './DetectionRecord';
import { common } from '@kit.AbilityKit';

interface SerializedDetectionParam {
  modelName: string;
  modelInputHeight: number;
  modelInputWidth: number;
  confThreshold: number;
  maxResults: number;
  nmsThreshold: number;
}

interface SerializedDetectionResult {
  x: number;
  y: number;
  w: number;
  h: number;
  class: number;
  conf: number;
}

interface SerializedDetectionRecord {
  id: string;
  timestamp: number;
  deviceId: string;
  originalImageUri: string;
  renderedImageUri: string;
  detectionParams: SerializedDetectionParam;
  detectionResults: SerializedDetectionResult[];
  hasDefects: boolean;
  defectCount: number;
  labelPosition?: string;
  labelPositionOk?: boolean | null;
  labelOffsetXRatio?: number | null;
  labelOffsetYRatio?: number | null;
  dataSource?: 'CAMERA' | 'VIDEO' | 'IMAGE';
  checksum: string;
}

const TAG: string = 'DetectionRecordStorage';
const DOMAIN: number = 0xFF00;
const QUALITY_REFRESH_KEY: string = 'qualityDataRefresh';
const LEGACY_REFRESH_KEY: string = 'detectionRecordsRefresh';
const REFRESH_NOTIFY_INTERVAL_MS: number = 300;

export class DetectionRecordStorage {
  private static instance: DetectionRecordStorage;
  private baseDir: string;
  private context: common.UIAbilityContext | null = null;
  private lastRefreshNotifyAt: number = 0;

  private constructor() {
    this.baseDir = '/data/storage/el2/base/haps/entry/cache/detection_records';
  }

  public setContext(ctx: common.UIAbilityContext): void {
    this.context = ctx;
    if (ctx && ctx.cacheDir) {
      this.baseDir = `${ctx.cacheDir}/detection_records`;
      hilog.info(DOMAIN, TAG, 'Using context cache dir: %{public}s', this.baseDir);
    }
  }

  public static getInstance(): DetectionRecordStorage {
    if (!DetectionRecordStorage.instance) {
      DetectionRecordStorage.instance = new DetectionRecordStorage();
    }
    return DetectionRecordStorage.instance;
  }

  private async createDirectory(dirPath: string): Promise<void> {
    hilog.info(DOMAIN, TAG, 'Creating directory: %{public}s', dirPath);
    let exists = false;
    try {
      exists = await fileIo.access(dirPath);
    } catch (error) {
      exists = false;
    }

    if (exists) {
      hilog.info(DOMAIN, TAG, 'Directory exists: %{public}s', dirPath);
    } else {
      try {
        await fileIo.mkdir(dirPath);
        hilog.info(DOMAIN, TAG, 'Directory created: %{public}s', dirPath);
      } catch (mkdirError) {
        hilog.error(DOMAIN, TAG, 'Failed to create directory: %{public}s, error: %{public}s', dirPath, String(mkdirError));
        throw new Error(`Failed to create directory ${dirPath}: ${String(mkdirError)}`);
      }
    }
  }

  private getDateDir(timestamp: number): string {
    const date: Date = new Date(timestamp);
    const year: number = date.getFullYear();
    const month: number = date.getMonth() + 1;
    const day: number = date.getDate();
    const monthStr: string = month < 10 ? '0' + month : '' + month;
    const dayStr: string = day < 10 ? '0' + day : '' + day;
    return `${this.baseDir}/${year}-${monthStr}-${dayStr}`;
  }

  private serializeRecord(record: DetectionRecord): string {
    const detectionParams: SerializedDetectionParam = {
      modelName: record.detectionParams.modelName,
      modelInputHeight: record.detectionParams.modelInputHeight,
      modelInputWidth: record.detectionParams.modelInputWidth,
      confThreshold: record.detectionParams.confThreshold,
      maxResults: record.detectionParams.maxResults,
      nmsThreshold: record.detectionParams.nmsThreshold
    };

    const resultsArray: SerializedDetectionResult[] = [];
    for (let i = 0; i < record.detectionResults.length; i++) {
      const result = record.detectionResults[i];
      const serializedResult: SerializedDetectionResult = {
        x: result.x,
        y: result.y,
        w: result.w,
        h: result.h,
        class: result.class,
        conf: result.conf
      };
      resultsArray.push(serializedResult);
    }

    const obj: SerializedDetectionRecord = {
      id: record.id,
      timestamp: record.timestamp,
      deviceId: record.deviceId,
      originalImageUri: record.originalImageUri,
      renderedImageUri: record.renderedImageUri,
      detectionParams: detectionParams,
      detectionResults: resultsArray,
      hasDefects: record.hasDefects,
      defectCount: record.defectCount,
      labelPosition: record.labelPosition,
      labelPositionOk: record.labelPositionOk,
      labelOffsetXRatio: record.labelOffsetXRatio,
      labelOffsetYRatio: record.labelOffsetYRatio,
      dataSource: record.dataSource,
      checksum: ''
    };

    return JSON.stringify(obj);
  }

  private deserializeRecord(jsonStr: string): DetectionRecord {
    const obj: SerializedDetectionRecord = JSON.parse(jsonStr) as SerializedDetectionRecord;
    let parsedTimestamp: number = Number(obj.timestamp);
    if (!isFinite(parsedTimestamp) || parsedTimestamp <= 0) {
      parsedTimestamp = Date.parse(String(obj.timestamp));
    }
    if (!isFinite(parsedTimestamp) || parsedTimestamp <= 0) {
      parsedTimestamp = Date.now();
    }
    if (parsedTimestamp < 1000000000000) {
      parsedTimestamp = parsedTimestamp * 1000;
    } else if (parsedTimestamp > 1000000000000000) {
      parsedTimestamp = Math.floor(parsedTimestamp / 1000);
    }

    const detectionParams: DetectionParam = new DetectionParam(
      obj.detectionParams.modelName,
      obj.detectionParams.modelInputHeight,
      obj.detectionParams.modelInputWidth,
      obj.detectionParams.confThreshold,
      obj.detectionParams.maxResults,
      obj.detectionParams.nmsThreshold
    );

    const detectionResults: SimpleDetectionResult[] = [];
    for (let i = 0; i < obj.detectionResults.length; i++) {
      const resultObj: SerializedDetectionResult = obj.detectionResults[i];
      detectionResults.push(new SimpleDetectionResult(
        resultObj.x,
        resultObj.y,
        resultObj.w,
        resultObj.h,
        resultObj.class,
        resultObj.conf
      ));
    }

    return new DetectionRecord(
      obj.id,
      parsedTimestamp,
      obj.deviceId,
      obj.originalImageUri,
      obj.renderedImageUri,
      detectionParams,
      detectionResults,
      obj.labelPosition || '--',
      obj.labelPositionOk ?? null,
      obj.labelOffsetXRatio ?? null,
      obj.labelOffsetYRatio ?? null,
      obj.dataSource ?? 'IMAGE'
    );
  }

  private async loadRecordFromFile(filePath: string): Promise<DetectionRecord | null> {
    let file: fileIo.File | undefined = undefined;
    try {
      file = fileIo.openSync(filePath, fileIo.OpenMode.READ_ONLY);
      const stat: fileIo.Stat = fileIo.statSync(file.fd);
      const buffer: ArrayBuffer = new ArrayBuffer(stat.size);
      fileIo.readSync(file.fd, buffer);
      const uint8Array = new Uint8Array(buffer);
      const jsonStr: string = Array.from(uint8Array).map(code => String.fromCharCode(code)).join('');
      return this.deserializeRecord(jsonStr);
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'Error loading record from %{public}s: %{public}s', filePath, String(error));
      return null;
    } finally {
      if (file) {
        fileIo.closeSync(file);
      }
    }
  }

  public async saveRecord(record: DetectionRecord): Promise<void> {
    hilog.info(DOMAIN, TAG, '========================================');
    hilog.info(DOMAIN, TAG, 'Saving record: %{public}s', record.id);
    hilog.info(DOMAIN, TAG, 'Base dir: %{public}s', this.baseDir);

    try {
      await this.createDirectory(this.baseDir);
      hilog.info(DOMAIN, TAG, 'Base dir ready');
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'Failed to create base dir: %{public}s', String(error));
      throw new Error(`Failed to create base directory: ${String(error)}`);
    }

    const dateDir: string = this.getDateDir(record.timestamp);
    try {
      await this.createDirectory(dateDir);
      hilog.info(DOMAIN, TAG, 'Date dir ready: %{public}s', dateDir);
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'Failed to create date dir: %{public}s', String(error));
      throw new Error(`Failed to create date directory: ${String(error)}`);
    }

    const filePath: string = `${dateDir}/${record.id}.json`;
    const jsonStr: string = this.serializeRecord(record);
    hilog.info(DOMAIN, TAG, 'Writing to: %{public}s', filePath);

    let file: fileIo.File | undefined = undefined;
    try {
      file = fileIo.openSync(filePath, fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
      hilog.info(DOMAIN, TAG, 'File opened, fd: %{public}d', file.fd);

      fileIo.writeSync(file.fd, jsonStr);
      hilog.info(DOMAIN, TAG, 'Data written');

      fileIo.closeSync(file);
      file = undefined;

      hilog.info(DOMAIN, TAG, 'File saved successfully');

      const relativePath = `${this.getDateDir(record.timestamp).replace(this.baseDir + '/', '')}/${record.id}.json`;
      await this.addToIndex(relativePath);
      hilog.info(DOMAIN, TAG, 'Record added to index: %{public}s', relativePath);
      this.notifyRecordChanged();
    } catch (error) {
      if (file) {
        try {
          fileIo.closeSync(file);
        } catch (closeError) {
          hilog.warn(DOMAIN, TAG, 'Failed to close file: %{public}s', String(closeError));
        }
      }

      const errorMsg: string = `Failed to save record: ${String(error)}`;
      hilog.error(DOMAIN, TAG, '%{public}s', errorMsg);
      throw new Error(errorMsg);
    }
  }

  public async loadAllRecords(): Promise<DetectionRecord[]> {
    const records: DetectionRecord[] = [];

    try {
      await this.createDirectory(this.baseDir);

      const indexFilePath = `${this.baseDir}/records_index.json`;
      let recordFiles: string[] = [];
      try {
        const indexFile = fileIo.openSync(indexFilePath, fileIo.OpenMode.READ_ONLY);
        const indexContent = fileIo.readTextSync(indexFilePath);
        fileIo.closeSync(indexFile);
        recordFiles = JSON.parse(indexContent) as string[];
      } catch (error) {
        hilog.info(DOMAIN, TAG, 'Index file not found or empty, starting fresh');
      }

      recordFiles.sort((a: string, b: string) => {
        const timestampA: number = this.extractTimestampFromPath(a);
        const timestampB: number = this.extractTimestampFromPath(b);
        return timestampB - timestampA;
      });

      for (let i = 0; i < recordFiles.length; i++) {
        const filePath: string = `${this.baseDir}/${recordFiles[i]}`;
        try {
          const record: DetectionRecord | null = await this.loadRecordFromFile(filePath);
          if (record) {
            records.push(record);
          }
        } catch (e) {
          hilog.error(DOMAIN, TAG, 'Error loading record: %{public}s', String(e));
          await this.removeFromIndex(recordFiles[i]);
        }
      }
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'Error loading records: %{public}s', String(error));
    }

    return records;
  }

  public async deleteRecord(recordId: string): Promise<boolean> {
    try {
      const indexFilePath = `${this.baseDir}/records_index.json`;
      let recordFiles: string[] = [];
      try {
        const indexFile = fileIo.openSync(indexFilePath, fileIo.OpenMode.READ_ONLY);
        const indexContent = fileIo.readTextSync(indexFilePath);
        fileIo.closeSync(indexFile);
        recordFiles = JSON.parse(indexContent) as string[];
      } catch (error) {
        hilog.info(DOMAIN, TAG, 'Index file not found, no records to delete');
        return false;
      }

      const targetFile = recordFiles.find(file => file.includes(`/${recordId}.json`));
      if (!targetFile) {
        hilog.warn(DOMAIN, TAG, 'Record not found: %{public}s', recordId);
        return false;
      }

      const filePath: string = `${this.baseDir}/${targetFile}`;

      try {
        await fileIo.unlink(filePath);
        hilog.info(DOMAIN, TAG, 'Deleted record: %{public}s', filePath);

        await this.removeFromIndex(targetFile);
        this.notifyRecordChanged();
        return true;
      } catch (error) {
        hilog.error(DOMAIN, TAG, 'Error deleting record: %{public}s', String(error));
        return false;
      }
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'Error in deleteRecord: %{public}s', String(error));
    }
    return false;
  }

  public async cleanupRecordsOlderThan(maxAgeMs: number): Promise<number> {
    if (maxAgeMs <= 0) {
      return 0;
    }

    await this.createDirectory(this.baseDir);
    const indexFilePath = `${this.baseDir}/records_index.json`;
    let recordFiles: string[] = [];
    try {
      const indexFile = fileIo.openSync(indexFilePath, fileIo.OpenMode.READ_ONLY);
      const indexContent = fileIo.readTextSync(indexFilePath);
      fileIo.closeSync(indexFile);
      recordFiles = JSON.parse(indexContent) as string[];
    } catch (_) {
      return 0;
    }

    const cutoff: number = Date.now() - maxAgeMs;
    const kept: string[] = [];
    let removedCount: number = 0;

    for (let i: number = 0; i < recordFiles.length; i++) {
      const relativePath: string = recordFiles[i];
      const ts: number = this.extractTimestampFromPath(relativePath);
      if (ts >= cutoff) {
        kept.push(relativePath);
        continue;
      }

      const fullPath: string = `${this.baseDir}/${relativePath}`;
      try {
        await fileIo.unlink(fullPath);
      } catch (_) {
      }
      removedCount += 1;
    }

    try {
      const updatedIndexFile = fileIo.openSync(
        indexFilePath,
        fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC
      );
      fileIo.writeSync(updatedIndexFile.fd, JSON.stringify(kept));
      fileIo.closeSync(updatedIndexFile);
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'Failed to update cleanup index: %{public}s', String(error));
    }

    if (removedCount > 0) {
      hilog.info(DOMAIN, TAG, 'Cleanup old records done, removed=%{public}d', removedCount);
      this.notifyRecordChanged();
    }
    return removedCount;
  }

  private extractTimestampFromPath(filePath: string): number {
    const dateMatch = filePath.match(/\/(\d{4}-\d{2}-\d{2})\//);
    if (dateMatch && dateMatch[1]) {
      const dateStr = dateMatch[1];
      const date = new Date(dateStr);
      return date.getTime();
    }

    hilog.warn(DOMAIN, TAG, 'Could not extract timestamp from path: %{public}s', filePath);
    return Date.now();
  }

  private async addToIndex(filePath: string): Promise<void> {
    const indexFilePath = `${this.baseDir}/records_index.json`;
    let recordFiles: string[] = [];

    try {
      const indexFile = fileIo.openSync(indexFilePath, fileIo.OpenMode.READ_ONLY);
      const indexContent = fileIo.readTextSync(indexFilePath);
      fileIo.closeSync(indexFile);
      recordFiles = JSON.parse(indexContent) as string[];
    } catch (error) {
      hilog.info(DOMAIN, TAG, 'Creating new index file');
      recordFiles = [];
    }

    if (!recordFiles.includes(filePath)) {
      recordFiles.push(filePath);
    }

    const updatedIndexFile = fileIo.openSync(indexFilePath, fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
    fileIo.writeSync(updatedIndexFile.fd, JSON.stringify(recordFiles));
    fileIo.closeSync(updatedIndexFile);

    hilog.info(DOMAIN, TAG, 'Added to index: %{public}s, total records: %{public}d', filePath, recordFiles.length);
  }

  private async removeFromIndex(filePath: string): Promise<void> {
    const indexFilePath = `${this.baseDir}/records_index.json`;
    try {
      const indexFile = fileIo.openSync(indexFilePath, fileIo.OpenMode.READ_ONLY);
      const indexContent = fileIo.readTextSync(indexFilePath);
      fileIo.closeSync(indexFile);

      let recordFiles: string[] = JSON.parse(indexContent) as string[];
      recordFiles = recordFiles.filter((file: string) => file !== filePath);

      const updatedIndexFile = fileIo.openSync(indexFilePath, fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC);
      fileIo.writeSync(updatedIndexFile.fd, JSON.stringify(recordFiles));
      fileIo.closeSync(updatedIndexFile);

      hilog.info(DOMAIN, TAG, 'Removed from index: %{public}s', filePath);
    } catch (error) {
      hilog.error(DOMAIN, TAG, 'Error removing from index: %{public}s', String(error));
      throw new Error(String(error));
    }
  }

  private notifyRecordChanged(): void {
    const now: number = Date.now();
    if (now - this.lastRefreshNotifyAt < REFRESH_NOTIFY_INTERVAL_MS) {
      return;
    }
    this.lastRefreshNotifyAt = now;

    const qualityValue = (AppStorage.get(QUALITY_REFRESH_KEY) as number) || 0;
    AppStorage.setOrCreate(QUALITY_REFRESH_KEY, qualityValue + 1);

    const legacyValue = (AppStorage.get(LEGACY_REFRESH_KEY) as number) || 0;
    AppStorage.setOrCreate(LEGACY_REFRESH_KEY, legacyValue + 1);
  }
}

export default DetectionRecordStorage.getInstance();
