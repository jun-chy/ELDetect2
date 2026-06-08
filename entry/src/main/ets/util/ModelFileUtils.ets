import { common } from '@kit.AbilityKit'
import { fileIo, picker } from '@kit.CoreFileKit'
import { hilog } from '@kit.PerformanceAnalysisKit'

const TAG: string = 'ModelFileUtils'

function exists(path: string): boolean {
  try {
    fileIo.statSync(path)
    return true
  } catch (error) {
    return false
  }
}

function readFileToBuffer(path: string): ArrayBuffer {
  const file = fileIo.openSync(path, fileIo.OpenMode.READ_ONLY)
  try {
    const stat = fileIo.statSync(file.fd)
    const size = Number(stat.size)
    const buffer = new ArrayBuffer(size)
    fileIo.readSync(file.fd, buffer, { offset: 0, length: size })
    return buffer
  } finally {
    fileIo.closeSync(file)
  }
}

function copyFdToFd(srcFd: number, dstFd: number): void {
  const chunkSize: number = 512 * 1024
  const buffer = new ArrayBuffer(chunkSize)

  while (true) {
    const readLen = fileIo.readSync(srcFd, buffer, {
      offset: 0,
      length: chunkSize
    })

    if (readLen <= 0) {
      break
    }

    fileIo.writeSync(dstFd, buffer, {
      offset: 0,
      length: readLen
    })
  }
}

/**
 * 从 Documents 中选一个模型文件，并复制到应用沙箱 filesDir 下。
 * 返回复制后的沙箱路径；取消选择则返回 null。
 */
export async function importModelFromDocumentsToSandbox(
  context: common.UIAbilityContext,
  modelName: string
): Promise<string | null> {
  const documentPicker = new picker.DocumentViewPicker(context)
  const uris = await documentPicker.select()

  if (!uris || uris.length === 0) {
    return null
  }

  const srcUri: string = uris[0]
  const dstPath: string = `${context.filesDir}/${modelName}`

  const srcFile = fileIo.openSync(srcUri, fileIo.OpenMode.READ_ONLY)
  const dstFile = fileIo.openSync(
    dstPath,
    fileIo.OpenMode.CREATE | fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.TRUNC
  )

  try {
    copyFdToFd(srcFile.fd, dstFile.fd)
    hilog.info(0x0000, TAG, `model imported to sandbox: ${dstPath}`)
    return dstPath
  } finally {
    fileIo.closeSync(srcFile)
    fileIo.closeSync(dstFile)
  }
}

/**
 * 先走你原来的 rawfile 读取逻辑；
 * rawfile 不存在时，再去应用沙箱 filesDir 里找同名模型。
 */
export async function loadModelBufferWithFallback(
  context: common.UIAbilityContext,
  modelName: string,
  loadRawfileFn: (modelName: string) => Promise<ArrayBuffer>
): Promise<ArrayBuffer> {
  try {
    return await loadRawfileFn(modelName)
  } catch (rawErr) {
    hilog.warn(0x0000, TAG,
      `load model from rawfile failed, fallback to sandbox: ${modelName}, error=${JSON.stringify(rawErr)}`)
  }

  const sandboxPath: string = `${context.filesDir}/${modelName}`
  if (exists(sandboxPath)) {
    return readFileToBuffer(sandboxPath)
  }

  throw new Error(`model not found in rawfile or sandbox: ${modelName}`)
}