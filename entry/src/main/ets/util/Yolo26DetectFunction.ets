import { mindSporeLite } from '@kit.MindSporeLiteKit'
import { image } from '@kit.ImageKit';
import { fileIo } from '@kit.CoreFileKit';
import { hilog } from '@kit.PerformanceAnalysisKit';
import { resourceManager } from '@kit.LocalizationKit';
import { DetectionRecord, DetectionParam } from './DetectionRecord';
import DetectionRecordStorage from './DetectionRecordStorage';
import { BusinessError } from '@ohos.base';
import { DetectionModelId, DetectionOutputFormat, DetectionModelConfig, DEFAULT_YOLO26_MODEL_ID, getYolo26ModelConfig } from '../util/DetectionTypes';
import { RuntimeModelKey, getRuntimeModelItem } from '../util/ModelRuntimeCache'

export interface DetectionResult {
  x: number;
  y: number;
  w: number;
  h: number;
  class: number;
  conf: number;
}

export interface DetectOneImageOptions {
  uri: string;
  modelId?: DetectionModelId;
  modelName?: string;
  modelInputHeight?: number;
  modelInputWidth?: number;
  confThreshold?: number;
  maxResults?: number;
  nmsThreshold?: number;
  resMgr?: resourceManager.ResourceManager;
}

export interface RenderDetectionImageOptions {
  pixelMap: image.PixelMap;
  detections: DetectionResult[];
  lineWidth?: number;
}

interface LetterboxInfo {
  sourceWidth: number;
  sourceHeight: number;
  scale: number;
  padX: number;
  padY: number;
  contentWidth: number;
  contentHeight: number;
}

export interface PreprocessResult {
  tensor: Float32Array;
  pixelMap: image.PixelMap;
  letterboxInfo: LetterboxInfo;
}

export interface DetectImageRenderResult {
  detections: DetectionResult[];
  renderedImageUri: string;
}

const YOLO26_CLASS_COUNT: number = 6;

// YOLO26 end-to-end 默认输出: [1, 300, 6]
const YOLO26_MAX_DETECTIONS: number = 300;
const YOLO26_DET_ELEMENT_COUNT: number = 6;

// 回退到传统输出时，仍然可能是 [1, 4 + nc, 8400]
const YOLO_LEGACY_NUM_BOXES: number = 8400;
const YOLO_LEGACY_OUTPUT_CHANNELS: number = 4 + YOLO26_CLASS_COUNT;

let gCachedYolo26Model: mindSporeLite.Model | null = null
let gCachedYolo26ModelName: string = ''
let gCachedYolo26Context: mindSporeLite.Context | null = null

function getYolo26RuntimeKeyByModelId(modelId?: DetectionModelId): RuntimeModelKey {
  const finalModelId: DetectionModelId = modelId ?? DEFAULT_YOLO26_MODEL_ID

  switch (finalModelId) {
    case DetectionModelId.YOLO26NC1:
      return RuntimeModelKey.YOLO26_NC1

    case DetectionModelId.YOLO26NC1_FP16:
      return RuntimeModelKey.YOLO26_NC1_FP16

    case DetectionModelId.YOLO26NC1_INT8:
      return RuntimeModelKey.YOLO26_NC1_INT8

    case DetectionModelId.YOLO26NC1C2:
      return RuntimeModelKey.YOLO26_NC1C2

    case DetectionModelId.YOLO26NC1C2_FP16:
      return RuntimeModelKey.YOLO26_NC1C2_FP16

    case DetectionModelId.YOLO26NC1C2_INT8:
      return RuntimeModelKey.YOLO26_NC1C2_INT8

    case DetectionModelId.YOLO26SC1C2C3:
      return RuntimeModelKey.YOLO26_SC1C2C3

    case DetectionModelId.YOLO26SC1C2C3_FP16:
      return RuntimeModelKey.YOLO26_SC1C2C3_FP16

    case DetectionModelId.YOLO26SC1C2C3_INT8:
      return RuntimeModelKey.YOLO26_SC1C2C3_INT8

    default:
      return RuntimeModelKey.YOLO26_NC1
  }
}


function createYoloContext(): mindSporeLite.Context {
  let context: mindSporeLite.Context = {};
  context.target = ['cpu'];
  context.cpu = {};
  context.cpu.threadNum = 2;
  context.cpu.threadAffinityMode = 1;
  context.cpu.precisionMode = 'enforce_fp32';
  return context;
}

async function getOrCreateCachedYolo26Model(
  modelBuffer: ArrayBuffer,
  modelName: string
): Promise<mindSporeLite.Model> {
  if (gCachedYolo26Model !== null && gCachedYolo26ModelName === modelName) {
    hilog.info(0xFF00, 'Yolo26Detect', '%{public}s', `reuse cached model: ${modelName}`)
    return gCachedYolo26Model
  }

  gCachedYolo26Context = createYoloContext()
  gCachedYolo26Model = await mindSporeLite.loadModelFromBuffer(modelBuffer, gCachedYolo26Context)
  gCachedYolo26ModelName = modelName

  hilog.info(0xFF00, 'Yolo26Detect', '%{public}s', `create cached model success: ${modelName}`)
  return gCachedYolo26Model
}

async function runYoloModelByKey(
  modelKey: RuntimeModelKey,
  inputBuffer: ArrayBuffer
): Promise<mindSporeLite.MSTensor[]> {
  const item = getRuntimeModelItem(modelKey)
  const modelInputs: mindSporeLite.MSTensor[] = item.model.getInputs()

  if (modelInputs.length === 0) {
    throw new Error('模型输入为空')
  }

  modelInputs[0].setData(inputBuffer)

  hilog.info(0xFF00, 'Yolo26Detect', '%{public}s', `predict start: ${item.modelName}`)
  const outputs: mindSporeLite.MSTensor[] = await item.model.predict(modelInputs)
  hilog.info(0xFF00, 'Yolo26Detect', '%{public}s', `predict end: ${item.modelName}`)

  return outputs
}

export function loadModelBufferByName(
  modelName: string,
  resMgr: resourceManager.ResourceManager
): ArrayBuffer {
  try {
    hilog.info(0xFF00, 'YoloDetect', '%{public}s', `start load model: ${modelName}`)

    const rawFileContent = resMgr.getRawFileContentSync(modelName)
    if (!rawFileContent || rawFileContent.byteLength === 0) {
      throw new Error(`raw file content is empty, modelName=${modelName}`)
    }

    hilog.info(
      0xFF00,
      'YoloDetect',
      '%{public}s',
      `model loaded success, size=${rawFileContent.byteLength}`
    )

    return rawFileContent.buffer.slice(
      rawFileContent.byteOffset,
      rawFileContent.byteOffset + rawFileContent.byteLength
    ) as ArrayBuffer
  } catch (error) {
    const errText: string = JSON.stringify(error)
    hilog.error(
      0xFF00,
      'YoloDetect',
      '%{public}s',
      `load model failed, modelName=${modelName}, error=${errText}`
    )
    throw new Error(`模型文件加载失败: modelName=${modelName}, error=${errText}`)
  }
}

export async function clearCachedYolo26Model(): Promise<void> {
  try {
    if (gCachedYolo26Model) {
      const modelObj = gCachedYolo26Model as Object as Record<string, Object>
      const releaseFunc = modelObj['release']
      if (typeof releaseFunc === 'function') {
        await (releaseFunc as () => Promise<void>)()
      }
    }
  } catch (error) {
    hilog.error(0xFF00, 'Yolo26Detect', '%{public}s', `clear cached model failed: ${JSON.stringify(error)}`)
  } finally {
    gCachedYolo26Model = null
    gCachedYolo26ModelName = ''
    gCachedYolo26Context = null
  }
}

async function preprocessImage(
  uri: string,
  modelInputHeight: number,
  modelInputWidth: number
): Promise<PreprocessResult> {
  if (!uri) {
    throw new Error('无效的图片 URI');
  }

  let file: fileIo.File | undefined = undefined;
  let imageSource: image.ImageSource | undefined = undefined;
  let pixelMap: image.PixelMap | undefined = undefined;

  try {
    hilog.info(0xFF00, 'YoloDetect', '%{public}s', `preprocess start, uri=${uri}`);

    file = fileIo.openSync(uri, fileIo.OpenMode.READ_ONLY);
    imageSource = image.createImageSource(file.fd);

    const srcInfo: image.ImageInfo = await imageSource.getImageInfo();
    const sourceWidth: number = srcInfo.size.width;
    const sourceHeight: number = srcInfo.size.height;
    hilog.info(
      0xFF00,
      'YoloDetect',
      '%{public}s',
      `origin image size=${sourceWidth}x${sourceHeight}`
    );

    pixelMap = await imageSource.createPixelMap({
      editable: true
    });

    const rgbaBuffer: ArrayBuffer = new ArrayBuffer(sourceWidth * sourceHeight * 4);
    await pixelMap.readPixelsToBuffer(rgbaBuffer);

    const rgba: Uint8Array = new Uint8Array(rgbaBuffer);
    const letterboxInfo: LetterboxInfo = createLetterboxInfo(
      sourceWidth,
      sourceHeight,
      modelInputWidth,
      modelInputHeight
    );
    const tensor: Float32Array = buildLetterboxTensor(
      rgba,
      letterboxInfo,
      modelInputWidth,
      modelInputHeight
    );

    hilog.info(
      0xFF00,
      'YoloDetect',
      '%{public}s',
      `preprocess finished, scale=${letterboxInfo.scale}, pad=${letterboxInfo.padX},${letterboxInfo.padY}`
    );

    return {
      tensor: tensor,
      pixelMap: pixelMap,
      letterboxInfo: letterboxInfo
    };
  } catch (error) {
    const errText: string = JSON.stringify(error);
    hilog.error(0xFF00, 'YoloDetect', '%{public}s', `preprocess image failed: ${errText}`);
    throw new Error(`图片预处理失败: ${errText}, uri=${uri}`);
  } finally {
    if (imageSource) {
      try {
        await imageSource.release();
      } catch (error) {
      }
    }

    if (file) {
      try {
        fileIo.closeSync(file);
      } catch (error) {
      }
    }
  }
}

function createLetterboxInfo(
  sourceWidth: number,
  sourceHeight: number,
  modelInputWidth: number,
  modelInputHeight: number
): LetterboxInfo {
  const scaleX: number = modelInputWidth / sourceWidth;
  const scaleY: number = modelInputHeight / sourceHeight;
  const scale: number = Math.min(scaleX, scaleY);
  const contentWidth: number = Math.max(1, Math.round(sourceWidth * scale));
  const contentHeight: number = Math.max(1, Math.round(sourceHeight * scale));
  const padX: number = Math.floor((modelInputWidth - contentWidth) / 2);
  const padY: number = Math.floor((modelInputHeight - contentHeight) / 2);

  return {
    sourceWidth,
    sourceHeight,
    scale,
    padX,
    padY,
    contentWidth,
    contentHeight
  };
}

function clampCoordinate(value: number, min: number, max: number): number {
  if (value < min) {
    return min;
  }
  if (value > max) {
    return max;
  }
  return value;
}

function sampleNearestRgba(
  rgba: Uint8Array,
  sourceWidth: number,
  sourceHeight: number,
  x: number,
  y: number,
  channelOffset: number
): number {
  const srcX: number = Math.round(clampCoordinate(x, 0, sourceWidth - 1));
  const srcY: number = Math.round(clampCoordinate(y, 0, sourceHeight - 1));
  const index: number = (srcY * sourceWidth + srcX) * 4 + channelOffset;
  return rgba[index];
}

function buildLetterboxTensor(
  rgba: Uint8Array,
  info: LetterboxInfo,
  modelInputWidth: number,
  modelInputHeight: number
): Float32Array {
  const planeSize: number = modelInputHeight * modelInputWidth;
  const fillValue: number = 114 / 255.0;
  const tensor: Float32Array = new Float32Array(planeSize * 3);
  tensor.fill(fillValue);

  let y: number = 0;
  while (y < info.contentHeight) {
    const dstY: number = y + info.padY;
    const srcY: number = (y + 0.5) / info.scale - 0.5;

    let x: number = 0;
    while (x < info.contentWidth) {
      const dstX: number = x + info.padX;
      const srcX: number = (x + 0.5) / info.scale - 0.5;
      const pixelIndex: number = dstY * modelInputWidth + dstX;

      tensor[pixelIndex] = sampleNearestRgba(rgba, info.sourceWidth, info.sourceHeight, srcX, srcY, 0) / 255.0;
      tensor[planeSize + pixelIndex] = sampleNearestRgba(rgba, info.sourceWidth, info.sourceHeight, srcX, srcY, 1) / 255.0;
      tensor[planeSize * 2 + pixelIndex] = sampleNearestRgba(rgba, info.sourceWidth, info.sourceHeight, srcX, srcY, 2) / 255.0;
      x += 1;
    }

    y += 1;
  }

  return tensor;
}

function mapDetectionFromLetterbox(det: DetectionResult, info: LetterboxInfo): DetectionResult | null {
  const x1: number = clampCoordinate((det.x - info.padX) / info.scale, 0, info.sourceWidth);
  const y1: number = clampCoordinate((det.y - info.padY) / info.scale, 0, info.sourceHeight);
  const x2: number = clampCoordinate((det.x + det.w - info.padX) / info.scale, 0, info.sourceWidth);
  const y2: number = clampCoordinate((det.y + det.h - info.padY) / info.scale, 0, info.sourceHeight);
  const width: number = x2 - x1;
  const height: number = y2 - y1;

  if (width <= 1 || height <= 1) {
    return null;
  }

  return {
    x: x1,
    y: y1,
    w: width,
    h: height,
    class: det.class,
    conf: det.conf
  };
}

function mapDetectionsFromLetterbox(detections: DetectionResult[], info: LetterboxInfo): DetectionResult[] {
  const mapped: DetectionResult[] = [];
  let i: number = 0;
  while (i < detections.length) {
    const refined: DetectionResult | null = mapDetectionFromLetterbox(detections[i], info);
    if (refined !== null) {
      mapped.push(refined);
    }
    i += 1;
  }
  return mapped;
}

function float32ArrayToArrayBuffer(data: Float32Array): ArrayBuffer {
  const buffer: ArrayBuffer = new ArrayBuffer(data.length * 4);
  const view: Float32Array = new Float32Array(buffer);
  let i: number = 0;
  while (i < data.length) {
    view[i] = data[i];
    i += 1;
  }
  return buffer;
}

function clamp(value: number, min: number, max: number): number {
  if (value < min) {
    return min;
  }
  if (value > max) {
    return max;
  }
  return value;
}

function computeIoU(a: DetectionResult, b: DetectionResult): number {
  const ax1: number = a.x;
  const ay1: number = a.y;
  const ax2: number = a.x + a.w;
  const ay2: number = a.y + a.h;

  const bx1: number = b.x;
  const by1: number = b.y;
  const bx2: number = b.x + b.w;
  const by2: number = b.y + b.h;

  const interX1: number = Math.max(ax1, bx1);
  const interY1: number = Math.max(ay1, by1);
  const interX2: number = Math.min(ax2, bx2);
  const interY2: number = Math.min(ay2, by2);

  const interW: number = Math.max(0, interX2 - interX1);
  const interH: number = Math.max(0, interY2 - interY1);
  const interArea: number = interW * interH;

  if (interArea <= 0) {
    return 0;
  }

  const areaA: number = Math.max(0, a.w) * Math.max(0, a.h);
  const areaB: number = Math.max(0, b.w) * Math.max(0, b.h);
  const unionArea: number = areaA + areaB - interArea;

  if (unionArea <= 0) {
    return 0;
  }

  return interArea / unionArea;
}

function applyNms(
  detections: DetectionResult[],
  iouThreshold: number,
  maxResults: number
): DetectionResult[] {
  const sorted: DetectionResult[] = detections.slice().sort((a: DetectionResult, b: DetectionResult) => {
    return b.conf - a.conf;
  });

  const kept: DetectionResult[] = [];

  let i: number = 0;
  while (i < sorted.length) {
    const current: DetectionResult = sorted[i];
    kept.push(current);

    if (kept.length >= maxResults) {
      break;
    }

    const remaining: DetectionResult[] = [];
    let j: number = i + 1;
    while (j < sorted.length) {
      const candidate: DetectionResult = sorted[j];

      // 一般按同类别做 NMS
      if (candidate.class !== current.class) {
        remaining.push(candidate);
        j += 1;
        continue;
      }

      const iou: number = computeIoU(current, candidate);
      if (iou < iouThreshold) {
        remaining.push(candidate);
      }

      j += 1;
    }

    sorted.length = 0;
    let k: number = 0;
    while (k < remaining.length) {
      sorted.push(remaining[k]);
      k += 1;
    }
    i = 0;
  }

  return kept;
}

function parseLegacyOutputs(
  outputs: mindSporeLite.MSTensor[],
  config: DetectionModelConfig,
  confThreshold: number,
  maxResults: number,
  nmsThreshold: number,
  modelInputWidth: number,
  modelInputHeight: number
): DetectionResult[] {
  const detections: DetectionResult[] = [];

  if (outputs.length === 0) {
    hilog.error(0xFF00, 'MultiModelDetect', '%{public}s', '模型输出为空');
    return detections;
  }

  const rawData: ArrayBuffer = outputs[0].getData() as ArrayBuffer;
  const out: Float32Array = new Float32Array(rawData);

  const classCount: number = config.classNames.length;
  const numBoxes: number = config.legacyNumBoxes;
  const outputChannels: number = 4 + classCount;
  const expectedLength: number = outputChannels * numBoxes;

  hilog.info(
    0xFF00,
    'MultiModelDetect',
    '%{public}s',
    `parseLegacyOutputs, actual=${out.length}, expected=${expectedLength}`
  );

  if (out.length !== expectedLength) {
    hilog.error(
      0xFF00,
      'MultiModelDetect',
      '%{public}s',
      `传统输出长度异常，实际=${out.length}，期望=${expectedLength}`
    );
    return detections;
  }

  let j: number = 0;
  while (j < numBoxes) {
    const centerX: number = out[0 * numBoxes + j];
    const centerY: number = out[1 * numBoxes + j];
    const width: number = out[2 * numBoxes + j];
    const height: number = out[3 * numBoxes + j];

    let maxClassScore: number = 0;
    let classIndex: number = 0;

    let k: number = 0;
    while (k < classCount) {
      const score: number = out[(4 + k) * numBoxes + j];
      if (score > maxClassScore) {
        maxClassScore = score;
        classIndex = k;
      }
      k += 1;
    }

    const finalConf: number = maxClassScore;

    if (finalConf >= confThreshold && width > 0 && height > 0) {
      let x: number = centerX - width / 2;
      let y: number = centerY - height / 2;
      let w: number = width;
      let h: number = height;

      const x2: number = x + w;
      const y2: number = y + h;

      const clippedX1: number = clamp(x, 0, modelInputWidth);
      const clippedY1: number = clamp(y, 0, modelInputHeight);
      const clippedX2: number = clamp(x2, 0, modelInputWidth);
      const clippedY2: number = clamp(y2, 0, modelInputHeight);

      w = clippedX2 - clippedX1;
      h = clippedY2 - clippedY1;

      if (w > 1 && h > 1) {
        detections.push({
          x: clippedX1,
          y: clippedY1,
          w: w,
          h: h,
          class: classIndex,
          conf: finalConf
        });
      }
    }

    j += 1;
  }

  return applyNms(detections, nmsThreshold, maxResults);
}

function parseEnd2EndOutputs(
  outputs: mindSporeLite.MSTensor[],
  config: DetectionModelConfig,
  confThreshold: number,
  maxResults: number,
  modelInputWidth: number,
  modelInputHeight: number
): DetectionResult[] {
  const detections: DetectionResult[] = [];

  if (outputs.length === 0) {
    hilog.error(0xFF00, 'MultiModelDetect', '%{public}s', '模型输出为空');
    return detections;
  }

  const rawData: ArrayBuffer = outputs[0].getData() as ArrayBuffer;
  const out: Float32Array = new Float32Array(rawData);

  const detElementCount: number = 6;
  const expectedLength: number = config.end2endDetCount * detElementCount;

  hilog.info(
    0xFF00,
    'MultiModelDetect',
    '%{public}s',
    `parseEnd2EndOutputs, actual=${out.length}, expected=${expectedLength}`
  );

  if (out.length % detElementCount !== 0) {
    hilog.error(
      0xFF00,
      'MultiModelDetect',
      '%{public}s',
      `端到端输出长度非法: ${out.length}`
    );
    return detections;
  }

  const detCount: number = Math.floor(out.length / detElementCount);

  let i: number = 0;
  while (i < detCount) {
    const base: number = i * detElementCount;

    const rawX1: number = out[base + 0];
    const rawY1: number = out[base + 1];
    const rawX2: number = out[base + 2];
    const rawY2: number = out[base + 3];
    const conf: number = out[base + 4];
    const rawClassId: number = out[base + 5];

    if (
      !isFinite(rawX1) ||
        !isFinite(rawY1) ||
        !isFinite(rawX2) ||
        !isFinite(rawY2) ||
        !isFinite(conf) ||
        !isFinite(rawClassId)
    ) {
      i += 1;
      continue;
    }

    if (conf < confThreshold) {
      i += 1;
      continue;
    }

    const x1Value: number = Math.min(rawX1, rawX2);
    const y1Value: number = Math.min(rawY1, rawY2);
    const x2Value: number = Math.max(rawX1, rawX2);
    const y2Value: number = Math.max(rawY1, rawY2);

    const clippedX1: number = clamp(x1Value, 0, modelInputWidth);
    const clippedY1: number = clamp(y1Value, 0, modelInputHeight);
    const clippedX2: number = clamp(x2Value, 0, modelInputWidth);
    const clippedY2: number = clamp(y2Value, 0, modelInputHeight);

    const w: number = clippedX2 - clippedX1;
    const h: number = clippedY2 - clippedY1;
    const classId: number = Math.max(0, Math.floor(rawClassId + 0.5));

    if (w > 1 && h > 1) {
      detections.push({
        x: clippedX1,
        y: clippedY1,
        w: w,
        h: h,
        class: classId,
        conf: conf
      });
    }

    i += 1;
  }

  detections.sort((a: DetectionResult, b: DetectionResult) => {
    return b.conf - a.conf;
  });

  if (detections.length > maxResults) {
    return detections.slice(0, maxResults);
  }

  return detections;
}

function parseOutputsByModel(
  outputs: mindSporeLite.MSTensor[],
  config: DetectionModelConfig,
  confThreshold: number,
  maxResults: number,
  nmsThreshold: number,
  modelInputWidth: number,
  modelInputHeight: number
): DetectionResult[] {
  if (outputs.length === 0) {
    return [];
  }

  const rawData: ArrayBuffer = outputs[0].getData() as ArrayBuffer;
  const out: Float32Array = new Float32Array(rawData);

  const classCount: number = config.classNames.length;
  const legacyExpectedLength: number = (4 + classCount) * config.legacyNumBoxes;
  const end2endExpectedLength: number = config.end2endDetCount * 6;

  hilog.info(
    0xFF00,
    'MultiModelDetect',
    '%{public}s',
    `parseOutputsByModel: model=${config.modelFileName}, out.length=${out.length}, format=${config.outputFormat}`
  );

  if (config.outputFormat === DetectionOutputFormat.LEGACY_8400_XYWH) {
    return parseLegacyOutputs(
      outputs,
      config,
      confThreshold,
      maxResults,
      nmsThreshold,
      modelInputWidth,
      modelInputHeight
    );
  }

  if (config.outputFormat === DetectionOutputFormat.END2END_300_XYXY) {
    return parseEnd2EndOutputs(
      outputs,
      config,
      confThreshold,
      maxResults,
      modelInputWidth,
      modelInputHeight
    );
  }

  // AUTO
  if (out.length === end2endExpectedLength) {
    hilog.info(0xFF00, 'MultiModelDetect', '%{public}s', 'AUTO -> end2end parser');
    return parseEnd2EndOutputs(
      outputs,
      config,
      confThreshold,
      maxResults,
      modelInputWidth,
      modelInputHeight
    );
  }

  if (out.length === legacyExpectedLength) {
    hilog.info(0xFF00, 'MultiModelDetect', '%{public}s', 'AUTO -> legacy parser');
    return parseLegacyOutputs(
      outputs,
      config,
      confThreshold,
      maxResults,
      nmsThreshold,
      modelInputWidth,
      modelInputHeight
    );
  }

  hilog.error(
    0xFF00,
    'MultiModelDetect',
    '%{public}s',
    `AUTO parser failed, unknown output length=${out.length}, legacy=${legacyExpectedLength}, end2end=${end2endExpectedLength}`
  );

  return [];
}

export async function detectOneImage(options: DetectOneImageOptions): Promise<DetectionResult[]> {
  const uri: string = options.uri;
  const modelId: DetectionModelId = options.modelId ?? DEFAULT_YOLO26_MODEL_ID;
  const modelConfig: DetectionModelConfig = getYolo26ModelConfig(modelId);

  const modelName: string = options.modelName ?? modelConfig.modelFileName;
  const modelInputHeight: number = options.modelInputHeight ?? modelConfig.inputHeight;
  const modelInputWidth: number = options.modelInputWidth ?? modelConfig.inputWidth;
  const confThreshold: number = options.confThreshold ?? modelConfig.confThreshold;
  const maxResults: number = options.maxResults ?? modelConfig.maxResults;
  const nmsThreshold: number = options.nmsThreshold ?? modelConfig.nmsThreshold;
  const modelKey: RuntimeModelKey = getYolo26RuntimeKeyByModelId(modelId);

  if (!uri) {
    throw new Error('uri is required');
  }

  try {
    const preprocessResult: PreprocessResult = await preprocessImage(
      uri,
      modelInputHeight,
      modelInputWidth
    )

    const inputBuffer: ArrayBuffer = float32ArrayToArrayBuffer(preprocessResult.tensor)
    const outputs: mindSporeLite.MSTensor[] = await runYoloModelByKey(modelKey, inputBuffer)

    const detectionsInModelSpace: DetectionResult[] = parseOutputsByModel(
      outputs,
      modelConfig,
      confThreshold,
      maxResults,
      nmsThreshold,
      modelInputWidth,
      modelInputHeight
    )

    return mapDetectionsFromLetterbox(
      detectionsInModelSpace,
      preprocessResult.letterboxInfo
    )
  } catch (error) {
    const errText: string = JSON.stringify(error);
    hilog.error(0xFF00, 'Yolo26Detect', '%{public}s', `detectOneImage failed: ${errText}`);
    throw new Error(`detectOneImage failed: ${errText}`);
  }
}


function getColorByClassId(classId: number): number[] {
  const colors: number[][] = [
    [37, 99, 235, 255],
    [22, 163, 74, 255],
    [220, 38, 38, 255],
    [217, 119, 6, 255],
    [124, 58, 237, 255],
    [8, 145, 178, 255]
  ];
  if (classId >= 0 && classId < colors.length) {
    return colors[classId];
  }
  return [37, 99, 235, 255];
}

function drawRectOnRgba(
  rgba: Uint8Array,
  imageWidth: number,
  imageHeight: number,
  x1: number,
  y1: number,
  x2: number,
  y2: number,
  r: number,
  g: number,
  b: number,
  a: number,
  lineWidth: number
): void {
  let t = 0;
  while (t < lineWidth) {
    drawHorizontalLine(rgba, imageWidth, imageHeight, x1, x2, y1 + t, r, g, b, a);
    drawHorizontalLine(rgba, imageWidth, imageHeight, x1, x2, y2 - t, r, g, b, a);
    drawVerticalLine(rgba, imageWidth, imageHeight, x1 + t, y1, y2, r, g, b, a);
    drawVerticalLine(rgba, imageWidth, imageHeight, x2 - t, y1, y2, r, g, b, a);
    t += 1;
  }
}

function drawHorizontalLine(
  rgba: Uint8Array,
  imageWidth: number,
  imageHeight: number,
  x1: number,
  x2: number,
  y: number,
  r: number,
  g: number,
  b: number,
  a: number
): void {
  if (y < 0 || y >= imageHeight) {
    return;
  }
  let x = x1;
  while (x <= x2) {
    if (x >= 0 && x < imageWidth) {
      const idx = (y * imageWidth + x) * 4;
      rgba[idx] = r;
      rgba[idx + 1] = g;
      rgba[idx + 2] = b;
      rgba[idx + 3] = a;
    }
    x += 1;
  }
}

function drawVerticalLine(
  rgba: Uint8Array,
  imageWidth: number,
  imageHeight: number,
  x: number,
  y1: number,
  y2: number,
  r: number,
  g: number,
  b: number,
  a: number
): void {
  if (x < 0 || x >= imageWidth) {
    return;
  }
  let y = y1;
  while (y <= y2) {
    if (y >= 0 && y < imageHeight) {
      const idx = (y * imageWidth + x) * 4;
      rgba[idx] = r;
      rgba[idx + 1] = g;
      rgba[idx + 2] = b;
      rgba[idx + 3] = a;
    }
    y += 1;
  }
}




export async function renderDetectionResultPixelMap(
  options: RenderDetectionImageOptions
): Promise<image.PixelMap> {
  const pixelMap: image.PixelMap = options.pixelMap;
  const detections: DetectionResult[] = options.detections;
  const lineWidth: number = options.lineWidth ?? 4;

  if (!pixelMap) {
    throw new Error('pixelMap is required');
  }

  const info: image.ImageInfo = await pixelMap.getImageInfo();
  const imageWidth: number = info.size.width;
  const imageHeight: number = info.size.height;

  hilog.info(
    0xFF00,
    'YoloDetect',
    '%{public}s',
    `render start, detections=${detections.length}, size=${imageWidth}x${imageHeight}`
  );

  const rgbaBuffer: ArrayBuffer = new ArrayBuffer(imageWidth * imageHeight * 4);
  await pixelMap.readPixelsToBuffer(rgbaBuffer);
  const rgba: Uint8Array = new Uint8Array(rgbaBuffer);

  let i = 0;
  while (i < detections.length) {
    const det = detections[i];

    const x1: number = Math.max(0, Math.min(imageWidth - 1, Math.floor(det.x)));
    const y1: number = Math.max(0, Math.min(imageHeight - 1, Math.floor(det.y)));
    const x2: number = Math.max(0, Math.min(imageWidth - 1, Math.floor(det.x + det.w)));
    const y2: number = Math.max(0, Math.min(imageHeight - 1, Math.floor(det.y + det.h)));

    const color: number[] = getColorByClassId(det.class);

    drawRectOnRgba(
      rgba,
      imageWidth,
      imageHeight,
      x1,
      y1,
      x2,
      y2,
      color[0],
      color[1],
      color[2],
      color[3],
      lineWidth
    );

    hilog.info(
      0xFF00,
      'YoloDetect',
      '%{public}s',
      `draw box[${i}] class=${det.class}, conf=${det.conf}, rect=(${x1},${y1},${x2},${y2})`
    );

    i += 1;
  }

  await pixelMap.writeBufferToPixels(rgbaBuffer);

  if (detections.length > 0) {
    const det = detections[0];
    const x: number = Math.max(0, Math.min(imageWidth - 1, Math.floor(det.x)));
    const y: number = Math.max(0, Math.min(imageHeight - 1, Math.floor(det.y)));
    const verifyBuffer: ArrayBuffer = new ArrayBuffer(imageWidth * imageHeight * 4);
    await pixelMap.readPixelsToBuffer(verifyBuffer);
    const verifyRgba: Uint8Array = new Uint8Array(verifyBuffer);
    const idx: number = (y * imageWidth + x) * 4;

    hilog.info(
      0xFF00,
      'YoloDetect',
      '%{public}s',
      `verify pixel=(${x},${y}) rgba=(${verifyRgba[idx]},${verifyRgba[idx + 1]},${verifyRgba[idx + 2]},${verifyRgba[idx + 3]})`
    );
  }

  hilog.info(0xFF00, 'YoloDetect', '%{public}s', 'render finished(use same pixelMap)');
  return pixelMap;
}

export async function detectOneImageAndRender(
  options: DetectOneImageOptions
): Promise<DetectImageRenderResult> {
  const uri: string = options.uri;
  const modelId: DetectionModelId = options.modelId ?? DEFAULT_YOLO26_MODEL_ID;
  const modelConfig: DetectionModelConfig = getYolo26ModelConfig(modelId);

  const modelName: string = options.modelName ?? modelConfig.modelFileName;
  const modelInputHeight: number = options.modelInputHeight ?? modelConfig.inputHeight;
  const modelInputWidth: number = options.modelInputWidth ?? modelConfig.inputWidth;
  const confThreshold: number = options.confThreshold ?? modelConfig.confThreshold;
  const maxResults: number = options.maxResults ?? modelConfig.maxResults;
  const nmsThreshold: number = options.nmsThreshold ?? modelConfig.nmsThreshold;
  const modelKey: RuntimeModelKey = getYolo26RuntimeKeyByModelId(modelId);

  if (!uri) {
    throw new Error('uri is required');
  }

  const preprocessResult: PreprocessResult = await preprocessImage(
    uri,
    modelInputHeight,
    modelInputWidth
  );

  const inputBuffer: ArrayBuffer = float32ArrayToArrayBuffer(preprocessResult.tensor);
  const outputs: mindSporeLite.MSTensor[] = await runYoloModelByKey(modelKey, inputBuffer);

  const detections: DetectionResult[] = mapDetectionsFromLetterbox(
    parseOutputsByModel(
      outputs,
      modelConfig,
      confThreshold,
      maxResults,
      nmsThreshold,
      modelInputWidth,
      modelInputHeight
    ),
    preprocessResult.letterboxInfo
  );

  const renderedPixelMap: image.PixelMap = await renderDetectionResultPixelMap({
    pixelMap: preprocessResult.pixelMap,
    detections: detections,
    lineWidth: 4
  });

  const fileName = `detect_result_${Date.now()}.png`;
  const renderedImageUri: string = await savePixelMapToCacheFile(renderedPixelMap, fileName);

  const displayUri = renderedImageUri.startsWith('file://')
    ? renderedImageUri
    : `file://${renderedImageUri}`;

  try {
    const detectionParams: DetectionParam = new DetectionParam(
      modelName,
      modelInputHeight,
      modelInputWidth,
      confThreshold,
      maxResults,
      nmsThreshold
    );
    const record: DetectionRecord = DetectionRecord.fromDetectionResults(
      uri,
      displayUri,
      detectionParams,
      detections
    );
    await DetectionRecordStorage.saveRecord(record);
  } catch (error) {
    const errText: string = JSON.stringify(error);
    hilog.error(0xFF00, 'Yolo26Detect', '%{public}s', `save record failed: ${errText}`);
  }

  return {
    detections: detections,
    renderedImageUri: displayUri
  };
}

async function savePixelMapToCacheFile(
  pixelMap: image.PixelMap,
  fileName: string
): Promise<string> {
  const packer: image.ImagePacker = image.createImagePacker();
  const packOpts: image.PackingOption = {
    format: 'image/png',
    quality: 100
  };

  const packedBuffer: ArrayBuffer = await new Promise<ArrayBuffer>((resolve, reject) => {
    packer.packing(pixelMap, packOpts, (err: BusinessError, data: ArrayBuffer) => {
      if (err) {
        reject(err);
      } else {
        resolve(data);
      }
    });
  });

  const cacheDir: string = '/data/storage/el2/base/cache';
  const outputPath: string = `${cacheDir}/${fileName}`;

  let file: fileIo.File | undefined = undefined;
  try {
    file = fileIo.openSync(
      outputPath,
      fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC
    );
    fileIo.writeSync(file.fd, packedBuffer);
    return outputPath;
  } finally {
    if (file) {
      try {
        fileIo.closeSync(file);
      } catch (error) {
      }
    }
  }
}