import { mindSporeLite } from '@kit.MindSporeLiteKit'
import { hilog } from '@kit.PerformanceAnalysisKit'
import { resourceManager } from '@kit.LocalizationKit'
import { fileIo } from '@kit.CoreFileKit'
import { common } from '@kit.AbilityKit'

import {
  DetectionModelId,
  YOLOV8N_CONFIG,
  YOLOV8N_FP16_CONFIG,
  YOLOV8N_INT8_CONFIG,
  getYolo26ModelConfig
} from '../util/DetectionTypes'

export enum RuntimeModelKey {
  YOLOV8 = 'yolov8',
  YOLOV8_FP16 = 'yolov8_fp16',
  YOLOV8_INT8 = 'yolov8_int8',

  YOLO26_NC1 = 'yolo26_nc1',
  YOLO26_NC1_FP16 = 'yolo26_nc1_fp16',
  YOLO26_NC1_INT8 = 'yolo26_nc1_int8',

  YOLO26_NC1C2 = 'yolo26_nc1c2',
  YOLO26_NC1C2_FP16 = 'yolo26_nc1c2_fp16',
  YOLO26_NC1C2_INT8 = 'yolo26_nc1c2_int8',

  YOLO26_SC1C2C3 = 'yolo26_sc1c2c3',
  YOLO26_SC1C2C3_FP16 = 'yolo26_sc1c2c3_fp16',
  YOLO26_SC1C2C3_INT8 = 'yolo26_sc1c2c3_int8',
}

const DOMAIN = 0xFF00
const TAG = 'ModelRuntimeCache'
const FALLBACK_MODEL_KEY: RuntimeModelKey = RuntimeModelKey.YOLO26_NC1C2

export interface RuntimeModelItem {
  key: RuntimeModelKey               // 请求的 key
  actualKey: RuntimeModelKey         // 实际加载成功的 key
  requestedModelName: string         // 请求的模型名
  modelName: string                  // 实际加载的模型名
  modelBuffer: ArrayBuffer
  context: mindSporeLite.Context
  model: mindSporeLite.Model
  ready: boolean
}


interface LoadedModelBufferResult {
  actualKey: RuntimeModelKey
  modelName: string
  modelBuffer: ArrayBuffer
}

let gModelCache: Map<RuntimeModelKey, RuntimeModelItem> = new Map()
let gWarmupPromise: Promise<void> | null = null

function createYoloContext(): mindSporeLite.Context {
  const context: mindSporeLite.Context = {}

  // 优先尝试 nnrt，失败再回退 cpu
  context.target = ['nnrt', 'cpu']
  context.nnrt = {}

  context.cpu = {}
  context.cpu.threadNum = 2
  context.cpu.threadAffinityMode = 1
  context.cpu.precisionMode = 'enforce_fp32'

  return context
}

function getModelNameByKey(key: RuntimeModelKey): string {
  switch (key) {
    case RuntimeModelKey.YOLOV8:
      return YOLOV8N_CONFIG.modelFileName
    case RuntimeModelKey.YOLOV8_FP16:
      return YOLOV8N_FP16_CONFIG.modelFileName
    case RuntimeModelKey.YOLOV8_INT8:
      return YOLOV8N_INT8_CONFIG.modelFileName

    case RuntimeModelKey.YOLO26_NC1:
      return getYolo26ModelConfig(DetectionModelId.YOLO26NC1).modelFileName
    case RuntimeModelKey.YOLO26_NC1_FP16:
      return getYolo26ModelConfig(DetectionModelId.YOLO26NC1_FP16).modelFileName
    case RuntimeModelKey.YOLO26_NC1_INT8:
      return getYolo26ModelConfig(DetectionModelId.YOLO26NC1_INT8).modelFileName

    case RuntimeModelKey.YOLO26_NC1C2:
      return getYolo26ModelConfig(DetectionModelId.YOLO26NC1C2).modelFileName
    case RuntimeModelKey.YOLO26_NC1C2_FP16:
      return getYolo26ModelConfig(DetectionModelId.YOLO26NC1C2_FP16).modelFileName
    case RuntimeModelKey.YOLO26_NC1C2_INT8:
      return getYolo26ModelConfig(DetectionModelId.YOLO26NC1C2_INT8).modelFileName

    case RuntimeModelKey.YOLO26_SC1C2C3:
      return getYolo26ModelConfig(DetectionModelId.YOLO26SC1C2C3).modelFileName
    case RuntimeModelKey.YOLO26_SC1C2C3_FP16:
      return getYolo26ModelConfig(DetectionModelId.YOLO26SC1C2C3_FP16).modelFileName
    case RuntimeModelKey.YOLO26_SC1C2C3_INT8:
      return getYolo26ModelConfig(DetectionModelId.YOLO26SC1C2C3_INT8).modelFileName


    default:
      return YOLOV8N_CONFIG.modelFileName
  }
}


function tryLoadModelFromRawfile(
  targetModelName: string,
  resMgr: resourceManager.ResourceManager
): ArrayBuffer | null {
  try {
    const rawFileContent = resMgr.getRawFileContentSync(targetModelName)
    if (rawFileContent && rawFileContent.byteLength > 0) {
      hilog.info(
        DOMAIN,
        TAG,
        '%{public}s',
        `load model from rawfile success: ${targetModelName}`
      )

      return rawFileContent.buffer.slice(
        rawFileContent.byteOffset,
        rawFileContent.byteOffset + rawFileContent.byteLength
      ) as ArrayBuffer
    }
  } catch (error) {
    hilog.warn(
      DOMAIN,
      TAG,
      '%{public}s',
      `load model from rawfile failed: ${targetModelName}, error=${JSON.stringify(error)}`
    )
  }

  return null
}

function loadModelBufferByKey(
  key: RuntimeModelKey,
  context: common.UIAbilityContext
): LoadedModelBufferResult {
  const resMgr: resourceManager.ResourceManager = context.resourceManager

  const requestedModelName: string = getModelNameByKey(key)
  const requestedBuffer: ArrayBuffer | null = tryLoadModelFromRawfile(requestedModelName, resMgr)
  if (requestedBuffer !== null) {
    return {
      actualKey: key,
      modelName: requestedModelName,
      modelBuffer: requestedBuffer
    }
  }

  const fallbackModelName: string = getModelNameByKey(FALLBACK_MODEL_KEY)
  const fallbackBuffer: ArrayBuffer | null = tryLoadModelFromRawfile(fallbackModelName, resMgr)
  if (fallbackBuffer !== null) {
    hilog.warn(
      DOMAIN,
      TAG,
      '%{public}s',
      `model ${requestedModelName} not found, fallback to ${fallbackModelName}`
    )

    return {
      actualKey: FALLBACK_MODEL_KEY,
      modelName: fallbackModelName,
      modelBuffer: fallbackBuffer
    }
  }

  throw new Error(
    `模型文件加载失败: requested=${requestedModelName}, fallback=${fallbackModelName}`
  )
}

function loadModelBufferFromFile(filePath: string): ArrayBuffer {
  let file: fileIo.File | undefined = undefined

  try {
    file = fileIo.openSync(filePath, fileIo.OpenMode.READ_ONLY)

    const stat = fileIo.statSync(filePath)
    const fileSize: number = Number(stat.size)

    if (!fileSize || fileSize <= 0) {
      throw new Error(`sandbox model file is empty: ${filePath}`)
    }

    const buffer = new ArrayBuffer(fileSize)
    fileIo.readSync(file.fd, buffer)
    return buffer
  } finally {
    if (file) {
      try {
        fileIo.closeSync(file)
      } catch (_) {
      }
    }
  }
}



async function createRuntimeModel(
  key: RuntimeModelKey,
  context: common.UIAbilityContext
): Promise<RuntimeModelItem> {
  const requestedModelName: string = getModelNameByKey(key)
  const loadedResult: LoadedModelBufferResult = loadModelBufferByKey(key, context)

  const msContext: mindSporeLite.Context = createYoloContext()
  const model: mindSporeLite.Model = await mindSporeLite.loadModelFromBuffer(
    loadedResult.modelBuffer,
    msContext
  )

  const item: RuntimeModelItem = {
    key: key,
    actualKey: loadedResult.actualKey,
    requestedModelName: requestedModelName,
    modelName: loadedResult.modelName,
    modelBuffer: loadedResult.modelBuffer,
    context: msContext,
    model: model,
    ready: true
  }

  if (item.key === item.actualKey) {
    hilog.info(
      DOMAIN,
      TAG,
      '%{public}s',
      `model ready: key=${item.key}, model=${item.modelName}`
    )
  } else {
    hilog.warn(
      DOMAIN,
      TAG,
      '%{public}s',
      `model ready with fallback: requestedKey=${item.key}, actualKey=${item.actualKey}, requested=${item.requestedModelName}, actual=${item.modelName}`
    )
  }

  return item
}

export async function ensureRuntimeModel(
  key: RuntimeModelKey,
  context: common.UIAbilityContext
): Promise<RuntimeModelItem> {
  const cached = gModelCache.get(key)
  if (cached && cached.ready) {
    return cached
  }

  const item = await createRuntimeModel(key, context)
  gModelCache.set(key, item)
  return item
}

export async function warmUpAllRuntimeModels(context: common.UIAbilityContext): Promise<void> {
  if (gWarmupPromise) {
    return gWarmupPromise
  }

  gWarmupPromise = (async () => {
    await ensureRuntimeModel(RuntimeModelKey.YOLOV8, context)
    await ensureRuntimeModel(RuntimeModelKey.YOLOV8_FP16, context)
    await ensureRuntimeModel(RuntimeModelKey.YOLOV8_INT8, context)

    await ensureRuntimeModel(RuntimeModelKey.YOLO26_NC1, context)
    await ensureRuntimeModel(RuntimeModelKey.YOLO26_NC1_FP16, context)
    await ensureRuntimeModel(RuntimeModelKey.YOLO26_NC1_INT8, context)

    await ensureRuntimeModel(RuntimeModelKey.YOLO26_NC1C2, context)
    await ensureRuntimeModel(RuntimeModelKey.YOLO26_NC1C2_FP16, context)
    await ensureRuntimeModel(RuntimeModelKey.YOLO26_NC1C2_INT8, context)

    await ensureRuntimeModel(RuntimeModelKey.YOLO26_SC1C2C3, context)
    await ensureRuntimeModel(RuntimeModelKey.YOLO26_SC1C2C3_FP16, context)
    await ensureRuntimeModel(RuntimeModelKey.YOLO26_SC1C2C3_INT8, context)

    hilog.info(DOMAIN, TAG, '%{public}s', 'all runtime models warmed up')
  })()

  try {
    await gWarmupPromise
  } finally {
    gWarmupPromise = null
  }
}

export function getRuntimeModelItem(key: RuntimeModelKey): RuntimeModelItem {
  const item = gModelCache.get(key)
  if (!item || !item.ready) {
    throw new Error(`runtime model not ready: ${key}`)
  }
  return item
}

export function isRuntimeModelReady(key: RuntimeModelKey): boolean {
  const item = gModelCache.get(key)
  return !!item && item.ready
}

export async function releaseAllRuntimeModels(): Promise<void> {
  const entries = Array.from(gModelCache.values())
  for (let i = 0; i < entries.length; i++) {
    const item = entries[i]
    try {
      const modelObj = item.model as Object as Record<string, Object>
      const releaseFunc = modelObj['release']
      if (typeof releaseFunc === 'function') {
        await (releaseFunc as () => Promise<void>)()
      }
    } catch (_) {
    }
  }

  gModelCache.clear()
  hilog.info(DOMAIN, TAG, '%{public}s', 'all runtime models released')
}
