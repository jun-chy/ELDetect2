export interface DetectionBox {
  classId: number
  label: string
  confidence: number
  x1: number
  y1: number
  x2: number
  y2: number
}

export enum DetectionModelId {
  YOLOV8N = 'yolov8nc1',
  YOLOV8N_FP16 = 'yolov8nc1fp16',
  YOLOV8N_INT8 = 'yolov8nc1int8',

  YOLO26NC1 = 'yolo26nc1',
  YOLO26NC1_FP16 = 'yolo26nc1fp16',
  YOLO26NC1_INT8 = 'yolo26nc1int8',

  YOLO26NC1C2 = 'yolo26nc1c2',
  YOLO26NC1C2_FP16 = 'yolo26nc1c2fp16',
  YOLO26NC1C2_INT8 = 'yolo26nc1c2int8',

  YOLO26SC1C2C3 = 'yolo26sc1c2c3',
  YOLO26SC1C2C3_FP16 = 'yolo26sc1c2c3fp16',
  YOLO26SC1C2C3_INT8 = 'yolo26sc1c2c3int8'
}

export enum DetectionOutputFormat {
  LEGACY_8400_XYWH = 'legacy_8400_xywh',
  END2END_300_XYXY = 'end2end_300_xyxy',
  AUTO = 'auto'
}

export interface DetectionModelConfig {
  id: DetectionModelId
  displayName: string
  modelFileName: string
  inputWidth: number
  inputHeight: number
  classNames: string[]
  outputFormat: DetectionOutputFormat
  confThreshold: number
  nmsThreshold: number
  maxResults: number
  legacyNumBoxes: number
  end2endDetCount: number
}

export const DEFAULT_CLASS_NAMES: string[] = [
  '家电外包装纸盒',
  '能效标签完整外框',
  '标签破损缺陷',
  '标签污渍缺陷',
  '标签褶皱缺陷',
  '能效等级核心区域'
]

export const YOLOV8N_CONFIG: DetectionModelConfig = {
  id: DetectionModelId.YOLOV8N,
  displayName: 'YOLOv8 NC1',
  modelFileName: 'yolov8nc1.ms',
  inputWidth: 640,
  inputHeight: 640,
  classNames: DEFAULT_CLASS_NAMES,
  outputFormat: DetectionOutputFormat.LEGACY_8400_XYWH,
  confThreshold: 0.5,
  nmsThreshold: 0.45,
  maxResults: 20,
  legacyNumBoxes: 8400,
  end2endDetCount: 300
}

export const YOLOV8N_FP16_CONFIG: DetectionModelConfig = {
  id: DetectionModelId.YOLOV8N_FP16,
  displayName: 'YOLOv8 NC1 FP16',
  modelFileName: 'yolov8nc1fp16.ms',
  inputWidth: 640,
  inputHeight: 640,
  classNames: DEFAULT_CLASS_NAMES,
  outputFormat: DetectionOutputFormat.LEGACY_8400_XYWH,
  confThreshold: 0.5,
  nmsThreshold: 0.45,
  maxResults: 20,
  legacyNumBoxes: 8400,
  end2endDetCount: 300
}

export const YOLOV8N_INT8_CONFIG: DetectionModelConfig = {
  id: DetectionModelId.YOLOV8N_INT8,
  displayName: 'YOLOv8 NC1 INT8',
  modelFileName: 'yolov8nc1int8.ms',
  inputWidth: 640,
  inputHeight: 640,
  classNames: DEFAULT_CLASS_NAMES,
  outputFormat: DetectionOutputFormat.LEGACY_8400_XYWH,
  confThreshold: 0.5,
  nmsThreshold: 0.45,
  maxResults: 20,
  legacyNumBoxes: 8400,
  end2endDetCount: 300
}

export const YOLO26NC1_CONFIG: DetectionModelConfig = {
  id: DetectionModelId.YOLO26NC1,
  displayName: 'YOLO26 NC1',
  modelFileName: 'yolo26nc1.ms',
  inputWidth: 640,
  inputHeight: 640,
  classNames: DEFAULT_CLASS_NAMES,
  outputFormat: DetectionOutputFormat.AUTO,
  confThreshold: 0.5,
  nmsThreshold: 0.45,
  maxResults: 300,
  legacyNumBoxes: 8400,
  end2endDetCount: 300
}

export const YOLO26NC1_FP16_CONFIG: DetectionModelConfig = {
  id: DetectionModelId.YOLO26NC1_FP16,
  displayName: 'YOLO26 NC1 FP16',
  modelFileName: 'yolo26nc1fp16.ms',
  inputWidth: 640,
  inputHeight: 640,
  classNames: DEFAULT_CLASS_NAMES,
  outputFormat: DetectionOutputFormat.AUTO,
  confThreshold: 0.5,
  nmsThreshold: 0.45,
  maxResults: 300,
  legacyNumBoxes: 8400,
  end2endDetCount: 300
}

export const YOLO26NC1_INT8_CONFIG: DetectionModelConfig = {
  id: DetectionModelId.YOLO26NC1_INT8,
  displayName: 'YOLO26 NC1 INT8',
  modelFileName: 'yolo26nc1int8.ms',
  inputWidth: 640,
  inputHeight: 640,
  classNames: DEFAULT_CLASS_NAMES,
  outputFormat: DetectionOutputFormat.AUTO,
  confThreshold: 0.5,
  nmsThreshold: 0.45,
  maxResults: 300,
  legacyNumBoxes: 8400,
  end2endDetCount: 300
}

export const YOLO26NC1C2_CONFIG: DetectionModelConfig = {
  id: DetectionModelId.YOLO26NC1C2,
  displayName: 'YOLO26 NC1C2',
  modelFileName: 'yolo26nc1c2.ms',
  inputWidth: 640,
  inputHeight: 640,
  classNames: DEFAULT_CLASS_NAMES,
  outputFormat: DetectionOutputFormat.AUTO,
  confThreshold: 0.5,
  nmsThreshold: 0.45,
  maxResults: 300,
  legacyNumBoxes: 8400,
  end2endDetCount: 300
}

export const YOLO26NC1C2_FP16_CONFIG: DetectionModelConfig = {
  id: DetectionModelId.YOLO26NC1C2_FP16,
  displayName: 'YOLO26 NC1C2 FP16',
  modelFileName: 'yolo26nc1c2fp16.ms',
  inputWidth: 640,
  inputHeight: 640,
  classNames: DEFAULT_CLASS_NAMES,
  outputFormat: DetectionOutputFormat.AUTO,
  confThreshold: 0.5,
  nmsThreshold: 0.45,
  maxResults: 300,
  legacyNumBoxes: 8400,
  end2endDetCount: 300
}

export const YOLO26NC1C2_INT8_CONFIG: DetectionModelConfig = {
  id: DetectionModelId.YOLO26NC1C2_INT8,
  displayName: 'YOLO26 NC1C2 INT8',
  modelFileName: 'yolo26nc1c2int8.ms',
  inputWidth: 640,
  inputHeight: 640,
  classNames: DEFAULT_CLASS_NAMES,
  outputFormat: DetectionOutputFormat.AUTO,
  confThreshold: 0.5,
  nmsThreshold: 0.45,
  maxResults: 300,
  legacyNumBoxes: 8400,
  end2endDetCount: 300
}


export const YOLO26SC1C2C3_CONFIG: DetectionModelConfig = {
  id: DetectionModelId.YOLO26NC1C2,
  displayName: 'YOLO26 SC1C2C3',
  modelFileName: 'yolo26sc1c2c3.ms',
  inputWidth: 640,
  inputHeight: 640,
  classNames: DEFAULT_CLASS_NAMES,
  outputFormat: DetectionOutputFormat.AUTO,
  confThreshold: 0.5,
  nmsThreshold: 0.45,
  maxResults: 300,
  legacyNumBoxes: 8400,
  end2endDetCount: 300
}

export const YOLO26SC1C2C3_FP16_CONFIG: DetectionModelConfig = {
  id: DetectionModelId.YOLO26NC1C2_FP16,
  displayName: 'YOLO26 SC1C2C3 FP16',
  modelFileName: 'yolo26sc1c2c3fp16.ms',
  inputWidth: 640,
  inputHeight: 640,
  classNames: DEFAULT_CLASS_NAMES,
  outputFormat: DetectionOutputFormat.AUTO,
  confThreshold: 0.5,
  nmsThreshold: 0.45,
  maxResults: 300,
  legacyNumBoxes: 8400,
  end2endDetCount: 300
}

export const YOLO26SC1C2C3_INT8_CONFIG: DetectionModelConfig = {
  id: DetectionModelId.YOLO26NC1C2_INT8,
  displayName: 'YOLO26 SC1C2C3 INT8',
  modelFileName: 'yolo26sc1c2c3int8.ms',
  inputWidth: 640,
  inputHeight: 640,
  classNames: DEFAULT_CLASS_NAMES,
  outputFormat: DetectionOutputFormat.AUTO,
  confThreshold: 0.5,
  nmsThreshold: 0.45,
  maxResults: 300,
  legacyNumBoxes: 8400,
  end2endDetCount: 300
}


export const DEFAULT_YOLO26_MODEL_ID: DetectionModelId = DetectionModelId.YOLO26NC1

export const YOLO26_MODEL_OPTIONS: DetectionModelConfig[] = [
  YOLO26NC1_CONFIG,
  YOLO26NC1_FP16_CONFIG,
  YOLO26NC1_INT8_CONFIG,
  YOLO26NC1C2_CONFIG,
  YOLO26NC1C2_FP16_CONFIG,
  YOLO26NC1C2_INT8_CONFIG
]

export function getDetectionModelConfig(modelId: DetectionModelId): DetectionModelConfig {
  switch (modelId) {
    case DetectionModelId.YOLOV8N:
      return YOLOV8N_CONFIG
    case DetectionModelId.YOLOV8N_FP16:
      return YOLOV8N_FP16_CONFIG
    case DetectionModelId.YOLOV8N_INT8:
      return YOLOV8N_INT8_CONFIG

    case DetectionModelId.YOLO26NC1:
      return YOLO26NC1_CONFIG
    case DetectionModelId.YOLO26NC1_FP16:
      return YOLO26NC1_FP16_CONFIG
    case DetectionModelId.YOLO26NC1_INT8:
      return YOLO26NC1_INT8_CONFIG

    case DetectionModelId.YOLO26NC1C2:
      return YOLO26NC1C2_CONFIG
    case DetectionModelId.YOLO26NC1C2_FP16:
      return YOLO26NC1C2_FP16_CONFIG
    case DetectionModelId.YOLO26NC1C2_INT8:
      return YOLO26NC1C2_INT8_CONFIG

    case DetectionModelId.YOLO26SC1C2C3:
      return YOLO26SC1C2C3_CONFIG
    case DetectionModelId.YOLO26SC1C2C3_FP16:
      return YOLO26SC1C2C3_FP16_CONFIG
    case DetectionModelId.YOLO26SC1C2C3_INT8:
      return YOLO26SC1C2C3_INT8_CONFIG

    default:
      return YOLOV8N_CONFIG
  }
}

export function getYolo26ModelConfig(modelId?: DetectionModelId): DetectionModelConfig {
  const finalId: DetectionModelId = modelId ?? DEFAULT_YOLO26_MODEL_ID

  switch (finalId) {
    case DetectionModelId.YOLO26NC1:
      return YOLO26NC1_CONFIG
    case DetectionModelId.YOLO26NC1_FP16:
      return YOLO26NC1_FP16_CONFIG
    case DetectionModelId.YOLO26NC1_INT8:
      return YOLO26NC1_INT8_CONFIG

    case DetectionModelId.YOLO26NC1C2:
      return YOLO26NC1C2_CONFIG
    case DetectionModelId.YOLO26NC1C2_FP16:
      return YOLO26NC1C2_FP16_CONFIG
    case DetectionModelId.YOLO26NC1C2_INT8:
      return YOLO26NC1C2_INT8_CONFIG

    case DetectionModelId.YOLO26SC1C2C3:
      return YOLO26SC1C2C3_CONFIG
    case DetectionModelId.YOLO26SC1C2C3_FP16:
      return YOLO26SC1C2C3_FP16_CONFIG
    case DetectionModelId.YOLO26SC1C2C3_INT8:
      return YOLO26SC1C2C3_INT8_CONFIG

    default:
      return YOLO26NC1_CONFIG
  }
}
