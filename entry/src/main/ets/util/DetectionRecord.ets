import { DetectionResult } from './Yolov8DetectFunction';

export class DetectionParam {
  modelName: string;
  modelInputHeight: number;
  modelInputWidth: number;
  confThreshold: number;
  maxResults: number;
  nmsThreshold: number;

  constructor(
    modelName: string,
    modelInputHeight: number,
    modelInputWidth: number,
    confThreshold: number,
    maxResults: number,
    nmsThreshold: number
  ) {
    this.modelName = modelName;
    this.modelInputHeight = modelInputHeight;
    this.modelInputWidth = modelInputWidth;
    this.confThreshold = confThreshold;
    this.maxResults = maxResults;
    this.nmsThreshold = nmsThreshold;
  }
}

export class SimpleDetectionResult {
  x: number;
  y: number;
  w: number;
  h: number;
  class: number;
  conf: number;

  constructor(x: number, y: number, w: number, h: number, classValue: number, conf: number) {
    this.x = x;
    this.y = y;
    this.w = w;
    this.h = h;
    this.class = classValue;
    this.conf = conf;
  }
}

export class DetectionRecord {
  id: string;
  timestamp: number;
  deviceId: string;
  originalImageUri: string;
  renderedImageUri: string;
  detectionParams: DetectionParam;
  detectionResults: SimpleDetectionResult[];
  hasDefects: boolean;
  defectCount: number;
  labelPosition: string;
  labelPositionOk: boolean | null;
  labelOffsetXRatio: number | null;
  labelOffsetYRatio: number | null;
  dataSource: 'CAMERA' | 'VIDEO' | 'IMAGE';

  constructor(
    id: string,
    timestamp: number,
    deviceId: string,
    originalImageUri: string,
    renderedImageUri: string,
    detectionParams: DetectionParam,
    detectionResults: SimpleDetectionResult[],
    labelPosition: string = '--',
    labelPositionOk: boolean | null = null,
    labelOffsetXRatio: number | null = null,
    labelOffsetYRatio: number | null = null,
    dataSource: 'CAMERA' | 'VIDEO' | 'IMAGE' = 'IMAGE'
  ) {
    this.id = id;
    this.timestamp = timestamp;
    this.deviceId = deviceId;
    this.originalImageUri = originalImageUri;
    this.renderedImageUri = renderedImageUri;
    this.detectionParams = detectionParams;
    this.detectionResults = detectionResults;
    this.hasDefects = detectionResults.length > 0;
    this.defectCount = detectionResults.length;
    this.labelPosition = labelPosition;
    this.labelPositionOk = labelPositionOk;
    this.labelOffsetXRatio = labelOffsetXRatio;
    this.labelOffsetYRatio = labelOffsetYRatio;
    this.dataSource = dataSource;
  }

  static fromDetectionResults(
    originalImageUri: string,
    renderedImageUri: string,
    detectionParams: DetectionParam,
    results: DetectionResult[],
    labelPosition: string = '--',
    labelPositionOk: boolean | null = null,
    labelOffsetXRatio: number | null = null,
    labelOffsetYRatio: number | null = null,
    dataSource: 'CAMERA' | 'VIDEO' | 'IMAGE' = 'IMAGE'
  ): DetectionRecord {
    const simpleResults: SimpleDetectionResult[] = [];
    for (let i = 0; i < results.length; i++) {
      const result = results[i];
      simpleResults.push(new SimpleDetectionResult(
        result.x,
        result.y,
        result.w,
        result.h,
        result.class,
        result.conf
      ));
    }
    const id = `record_${Date.now()}_${Math.random().toString(36).substr(2, 9)}`;
    return new DetectionRecord(
      id,
      Date.now(),
      'device_001',
      originalImageUri,
      renderedImageUri,
      detectionParams,
      simpleResults,
      labelPosition,
      labelPositionOk,
      labelOffsetXRatio,
      labelOffsetYRatio,
      dataSource
    );
  }
}
