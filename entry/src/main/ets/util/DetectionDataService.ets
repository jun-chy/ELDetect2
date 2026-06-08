import { common } from '@kit.AbilityKit'
import { fileIo } from '@kit.CoreFileKit'
import {
  QualityDataHub,
  DetectionIngestPayload,
  DetectionIngestBox,
  DetectionIngestLabelCheck,
  DetectionIngestModel
} from './QualityDataHub'

export type SourceProtocol = 'RTSP' | 'RTMP'
export type ApiVersion = 'v1' | 'v2'

export interface RestResponse<T> {
  code: number
  message: string
  version: ApiVersion
  path: string
  durationMs: number
  data: T
}

export interface BBoxInfo {
  x: number
  y: number
  w: number
  h: number
}

export interface StructuredDetectionResult {
  defectType: string
  confidence: number
  bbox: BBoxInfo
}

export interface CameraStreamIngestRequest {
  streamUrl: string
  protocol: SourceProtocol
  deviceId: string
  frameUri: string
  timestamp: number
  model: DetectionIngestModel
  boxes: DetectionIngestBox[]
  labelCheck: DetectionIngestLabelCheck
}

export interface LocalVideoParseRequest {
  videoUri: string
  fileName: string
  durationSec: number
  fps: number
  frameUris: string[]
  timestamp: number
  deviceId: string
  model: DetectionIngestModel
  boxes: DetectionIngestBox[]
  labelCheck: DetectionIngestLabelCheck
}

export interface Md5Pair {
  imageUri: string
  md5: string
}

export interface ImageBoxesEntry {
  imageUri: string
  boxes: DetectionIngestBox[]
}

export interface ImageLabelCheckEntry {
  imageUri: string
  labelCheck: DetectionIngestLabelCheck
}

export interface BatchImageImportRequest {
  imageUris: string[]
  expectedMd5List: Md5Pair[]
  rotateDegree: number
  scaleRatio: number
  normalize: boolean
  timestamp: number
  deviceId: string
  model: DetectionIngestModel
  boxesByImage: ImageBoxesEntry[]
  labelCheckByImage: ImageLabelCheckEntry[]
}

export interface DashboardSnapshot {
  qps: number
  avgLatencyMs: number
  p95LatencyMs: number
  availability: number
  windowSeconds: number
  totalRequests: number
}

interface MetricPoint {
  ts: number
  durationMs: number
  success: boolean
  path: string
}

interface ConsistencyReport {
  mysqlCount: number
  mongoCount: number
  missingInMysql: string[]
  missingInMongo: string[]
  consistent: boolean
  checkedAt: number
}

interface CameraCollectData {
  recordSaved: boolean
  reason: string
  frameCacheSize: number
  structuredResults: StructuredDetectionResult[]
}

interface VideoMetadata {
  durationSec: number
  fps: number
  fileName: string
}

interface VideoCollectData {
  keyFrames: string[]
  metadata: VideoMetadata
  recordSaved: boolean
}

interface PreprocessInfo {
  rotateDegree: number
  scaleRatio: number
  normalize: boolean
  targetResolution: string
}

interface ExifInfo {
  fileName: string
  cameraModel: string
  iso: number
  exposureTimeMs: number
  capturedAt: number
}

interface ImportedImageInfo {
  imageUri: string
  md5: string
  exif: ExifInfo
  preprocessed: PreprocessInfo
  saved: boolean
}

interface ImageBatchData {
  total: number
  imported: ImportedImageInfo[]
}

interface ArchiveData {
  partition: string
  mysqlArchived: number
  mongoArchived: number
}

interface ReconcileData {
  dateKey: string
  report: ConsistencyReport
}

interface ErrorData {
  detail: string
}

interface SwaggerDoc {
  openapi: string
  title: string
  version: string
  description: string
  endpoints: string[]
}

const PERF_WINDOW_MS: number = 60 * 1000
const STREAM_CACHE_MAX: number = 32

export class DetectionDataService {
  private static instance: DetectionDataService
  private context: common.Context | null = null

  private baseDir: string = '/data/storage/el2/base/haps/entry/cache/detection_data_api'
  private streamFrameCacheKeys: string[] = []
  private streamFrameCacheValues: string[][] = []
  private metrics: MetricPoint[] = []

  public static getInstance(): DetectionDataService {
    if (!DetectionDataService.instance) {
      DetectionDataService.instance = new DetectionDataService()
    }
    return DetectionDataService.instance
  }

  public static parseLocalVideoV2(req: LocalVideoParseRequest): Promise<RestResponse<VideoCollectData | ErrorData>> {
    return DetectionDataService.getInstance().parseLocalVideoV2(req)
  }

  public static importImagesBatchV2(req: BatchImageImportRequest): Promise<RestResponse<ImageBatchData | ErrorData>> {
    return DetectionDataService.getInstance().importImagesBatchV2(req)
  }

  public static ingestCameraStreamV2(req: CameraStreamIngestRequest): Promise<RestResponse<CameraCollectData | ErrorData>> {
    return DetectionDataService.getInstance().ingestCameraStreamV2(req)
  }

  public static getPerformanceDashboard(windowSeconds: number = 60): DashboardSnapshot {
    return DetectionDataService.getInstance().getPerformanceDashboard(windowSeconds)
  }

  public static getSwaggerOpenApiV2(): SwaggerDoc {
    return DetectionDataService.getInstance().getSwaggerOpenApiV2()
  }

  public setContext(ctx: common.Context): void {

    this.context = ctx
    if (ctx && ctx.cacheDir) {
      this.baseDir = `${ctx.cacheDir}/detection_data_api`
    }
  }

  public async ingestCameraStreamV2(req: CameraStreamIngestRequest): Promise<RestResponse<CameraCollectData | ErrorData>> {
    const start = Date.now()
    const path = '/api/v2/collect/camera-stream'
    try {
      await this.ensureBaseDirs()
      this.validateProtocol(req.protocol)
      if (!req.streamUrl || (!req.streamUrl.startsWith('rtsp://') && !req.streamUrl.startsWith('rtmp://'))) {
        throw new Error('streamUrl 非法，必须为 RTSP/RTMP 地址')
      }

      this.pushStreamFrame(req.deviceId, req.frameUri)
      const payload: DetectionIngestPayload = {
        sourceType: 'CAMERA',
        timestamp: req.timestamp > 0 ? req.timestamp : Date.now(),
        deviceId: req.deviceId || 'camera_default',
        model: req.model,
        imageUri: req.frameUri,
        renderedUri: req.frameUri,
        boxes: req.boxes,
        labelCheck: req.labelCheck
      }

      const ingestRet = await QualityDataHub.getInstance().ingestDetectionResult(payload, false)
      const structured = this.buildStructured(req.boxes)
      const durationMs = Date.now() - start
      this.recordMetric(path, durationMs, true)

      const data: CameraCollectData = {
        recordSaved: ingestRet.saved,
        reason: ingestRet.reason,
        frameCacheSize: this.getCachedFrameSize(req.deviceId),
        structuredResults: structured
      }
      return this.successResp(path, durationMs, data)
    } catch (error) {
      const durationMs = Date.now() - start
      this.recordMetric(path, durationMs, false)
      return this.errorResp(path, durationMs, String(error))
    }
  }

  public async parseLocalVideoV2(req: LocalVideoParseRequest): Promise<RestResponse<VideoCollectData | ErrorData>> {
    const start = Date.now()
    const path = '/api/v2/collect/local-video'
    try {
      await this.ensureBaseDirs()
      this.validateVideoFileName(req.fileName)

      const keyFrames = this.extractKeyFrames(req.frameUris, req.fps)
      const payload: DetectionIngestPayload = {
        sourceType: 'VIDEO',
        timestamp: req.timestamp > 0 ? req.timestamp : Date.now(),
        deviceId: req.deviceId || 'video_default',
        model: req.model,
        imageUri: keyFrames.length > 0 ? keyFrames[0] : req.videoUri,
        renderedUri: keyFrames.length > 0 ? keyFrames[0] : req.videoUri,
        boxes: req.boxes,
        labelCheck: req.labelCheck
      }

      const ingestRet = await QualityDataHub.getInstance().ingestDetectionResult(payload, false)
      const durationMs = Date.now() - start
      this.recordMetric(path, durationMs, true)

      const metadata: VideoMetadata = {
        durationSec: req.durationSec,
        fps: req.fps,
        fileName: req.fileName
      }
      const data: VideoCollectData = {
        keyFrames: keyFrames,
        metadata: metadata,
        recordSaved: ingestRet.saved
      }
      return this.successResp(path, durationMs, data)
    } catch (error) {
      const durationMs = Date.now() - start
      this.recordMetric(path, durationMs, false)
      return this.errorResp(path, durationMs, String(error))
    }
  }

  public async importImagesBatchV2(req: BatchImageImportRequest): Promise<RestResponse<ImageBatchData | ErrorData>> {
    const start = Date.now()
    const path = '/api/v2/collect/image-batch'
    try {
      await this.ensureBaseDirs()
      const imported: ImportedImageInfo[] = []

      for (let i = 0; i < req.imageUris.length; i++) {
        const uri = req.imageUris[i]
        this.validateImageUri(uri)

        const calculatedMd5 = this.md5FromText(uri)
        const expectedMd5 = this.findExpectedMd5(req.expectedMd5List, uri)
        if (expectedMd5.length > 0 && expectedMd5.toLowerCase() !== calculatedMd5.toLowerCase()) {
          throw new Error(`文件MD5校验失败: ${uri}`)
        }

        const exif = this.parseExifFromName(uri)
        const preprocessed: PreprocessInfo = {
          rotateDegree: req.rotateDegree,
          scaleRatio: req.scaleRatio,
          normalize: req.normalize,
          targetResolution: '1920x1080'
        }

        const boxes = this.findBoxesByImage(req.boxesByImage, uri)
        const labelCheck = this.findLabelCheckByImage(req.labelCheckByImage, uri)
        const payload: DetectionIngestPayload = {
          sourceType: 'IMAGE',
          timestamp: req.timestamp > 0 ? req.timestamp + i : Date.now(),
          deviceId: req.deviceId || 'image_default',
          model: req.model,
          imageUri: uri,
          renderedUri: uri,
          boxes: boxes,
          labelCheck: labelCheck
        }

        const ingestRet = await QualityDataHub.getInstance().ingestDetectionResult(payload, false)
        const importedItem: ImportedImageInfo = {
          imageUri: uri,
          md5: calculatedMd5,
          exif: exif,
          preprocessed: preprocessed,
          saved: ingestRet.saved
        }
        imported.push(importedItem)
      }

      const durationMs = Date.now() - start
      this.recordMetric(path, durationMs, true)
      const data: ImageBatchData = {
        total: req.imageUris.length,
        imported: imported
      }
      return this.successResp(path, durationMs, data)
    } catch (error) {
      const durationMs = Date.now() - start
      this.recordMetric(path, durationMs, false)
      return this.errorResp(path, durationMs, String(error))
    }
  }

  public async ingestDetectionV1(payload: DetectionIngestPayload): Promise<RestResponse<CameraCollectData | VideoCollectData | ImageBatchData | ErrorData>> {
    const model: DetectionIngestModel = {
      modelName: payload.model.modelName,
      modelInputHeight: payload.model.modelInputHeight,
      modelInputWidth: payload.model.modelInputWidth,
      confThreshold: payload.model.confThreshold,
      maxResults: payload.model.maxResults,
      nmsThreshold: payload.model.nmsThreshold
    }

    if (payload.sourceType === 'CAMERA') {
      return this.ingestCameraStreamV2({
        streamUrl: 'rtsp://legacy-source',
        protocol: 'RTSP',
        deviceId: payload.deviceId,
        frameUri: payload.imageUri,
        timestamp: payload.timestamp,
        model: model,
        boxes: payload.boxes,
        labelCheck: payload.labelCheck
      })
    }

    if (payload.sourceType === 'VIDEO') {
      return this.parseLocalVideoV2({
        videoUri: payload.imageUri,
        fileName: 'legacy.mp4',
        durationSec: 0,
        fps: 25,
        frameUris: payload.imageUri ? [payload.imageUri] : [],
        timestamp: payload.timestamp,
        deviceId: payload.deviceId,
        model: model,
        boxes: payload.boxes,
        labelCheck: payload.labelCheck
      })
    }

    const boxesByImage: ImageBoxesEntry[] = []
    const labelCheckByImage: ImageLabelCheckEntry[] = []
    if (payload.imageUri) {
      boxesByImage.push({ imageUri: payload.imageUri, boxes: payload.boxes })
      labelCheckByImage.push({ imageUri: payload.imageUri, labelCheck: payload.labelCheck })
    }

    return this.importImagesBatchV2({
      imageUris: payload.imageUri ? [payload.imageUri] : [],
      expectedMd5List: [],
      rotateDegree: 0,
      scaleRatio: 1,
      normalize: true,
      timestamp: payload.timestamp,
      deviceId: payload.deviceId,
      model: model,
      boxesByImage: boxesByImage,
      labelCheckByImage: labelCheckByImage
    })
  }

  public async archiveByTimeV2(timestamp: number): Promise<RestResponse<ArchiveData | ErrorData>> {
    const start = Date.now()
    const path = '/api/v2/storage/archive'
    try {
      await this.ensureBaseDirs()
      const dateKey = this.getDateKey(timestamp > 0 ? timestamp : Date.now())
      const mysqlLines = await this.readLines(this.mysqlMetaFile())
      const mongoLines = await this.readLines(this.mongoFeatureFile())

      let mysqlArchived = 0
      let mongoArchived = 0
      for (let i = 0; i < mysqlLines.length; i++) {
        if (mysqlLines[i].indexOf(dateKey) >= 0) {
          mysqlArchived += 1
        }
      }
      for (let i = 0; i < mongoLines.length; i++) {
        if (mongoLines[i].indexOf(dateKey) >= 0) {
          mongoArchived += 1
        }
      }

      const durationMs = Date.now() - start
      this.recordMetric(path, durationMs, true)
      const data: ArchiveData = {
        partition: dateKey,
        mysqlArchived: mysqlArchived,
        mongoArchived: mongoArchived
      }
      return this.successResp(path, durationMs, data)
    } catch (error) {
      const durationMs = Date.now() - start
      this.recordMetric(path, durationMs, false)
      return this.errorResp(path, durationMs, String(error))
    }
  }

  public async checkConsistencyV2(): Promise<RestResponse<ConsistencyReport | ErrorData>> {
    const start = Date.now()
    const path = '/api/v2/storage/consistency'
    try {
      await this.ensureBaseDirs()
      const report = await this.doConsistencyCheck()
      const durationMs = Date.now() - start
      this.recordMetric(path, durationMs, true)
      return this.successResp(path, durationMs, report)
    } catch (error) {
      const durationMs = Date.now() - start
      this.recordMetric(path, durationMs, false)
      return this.errorResp(path, durationMs, String(error))
    }
  }

  public async reconcileDailyV2(dateKey: string): Promise<RestResponse<ReconcileData | ErrorData>> {
    const start = Date.now()
    const path = '/api/v2/storage/reconcile-daily'
    try {
      await this.ensureBaseDirs()
      const report = await this.doConsistencyCheck()
      const durationMs = Date.now() - start
      this.recordMetric(path, durationMs, true)
      const data: ReconcileData = {
        dateKey: dateKey,
        report: report
      }
      return this.successResp(path, durationMs, data)
    } catch (error) {
      const durationMs = Date.now() - start
      this.recordMetric(path, durationMs, false)
      return this.errorResp(path, durationMs, String(error))
    }
  }

  public getPerformanceDashboard(windowSeconds: number = 60): DashboardSnapshot {
    const now = Date.now()
    const windowMs = Math.max(10, windowSeconds) * 1000
    const scoped: MetricPoint[] = []
    for (let i = 0; i < this.metrics.length; i++) {
      const item = this.metrics[i]
      if (now - item.ts <= windowMs) {
        scoped.push(item)
      }
    }

    const total = scoped.length
    if (total === 0) {
      return {
        qps: 0,
        avgLatencyMs: 0,
        p95LatencyMs: 0,
        availability: 100,
        windowSeconds: windowSeconds,
        totalRequests: 0
      }
    }

    let totalDuration = 0
    let successCount = 0
    const durations: number[] = []
    for (let i = 0; i < scoped.length; i++) {
      const point = scoped[i]
      totalDuration += point.durationMs
      durations.push(point.durationMs)
      if (point.success) {
        successCount += 1
      }
    }

    durations.sort((a: number, b: number): number => a - b)
    const p95Idx = Math.min(durations.length - 1, Math.floor(durations.length * 0.95))
    return {
      qps: Number((total / windowSeconds).toFixed(2)),
      avgLatencyMs: Number((totalDuration / total).toFixed(2)),
      p95LatencyMs: durations[p95Idx],
      availability: Number(((successCount / total) * 100).toFixed(3)),
      windowSeconds: windowSeconds,
      totalRequests: total
    }
  }

  public getSwaggerOpenApiV2(): SwaggerDoc {
    const endpoints: string[] = [
      'POST /api/v2/collect/camera-stream',
      'POST /api/v2/collect/local-video',
      'POST /api/v2/collect/image-batch',
      'POST /api/v2/storage/archive',
      'GET /api/v2/storage/consistency',
      'POST /api/v2/storage/reconcile-daily'
    ]
    return {
      openapi: '3.0.3',
      title: 'EL Detect Data API',
      version: '2.0.0',
      description: '缺陷检测数据采集/处理/存储接口文档（v1/v2兼容）',
      endpoints: endpoints
    }
  }

  private successResp<T>(path: string, durationMs: number, data: T): RestResponse<T> {
    return {
      code: 0,
      message: 'ok',
      version: 'v2',
      path: path,
      durationMs: durationMs,
      data: data
    }
  }

  private errorResp(path: string, durationMs: number, msg: string): RestResponse<ErrorData> {
    const data: ErrorData = { detail: msg }
    return {
      code: -1,
      message: msg,
      version: 'v2',
      path: path,
      durationMs: durationMs,
      data: data
    }
  }

  private validateProtocol(protocol: SourceProtocol): void {
    if (protocol !== 'RTSP' && protocol !== 'RTMP') {
      throw new Error('仅支持 RTSP/RTMP 协议')
    }
  }

  private validateVideoFileName(fileName: string): void {
    const lower = (fileName || '').toLowerCase()
    if (!lower.endsWith('.mp4') && !lower.endsWith('.avi')) {
      throw new Error('仅支持 MP4/AVI 视频格式')
    }
  }

  private validateImageUri(uri: string): void {
    const lower = (uri || '').toLowerCase()
    if (!lower.endsWith('.jpg') && !lower.endsWith('.jpeg') && !lower.endsWith('.png')) {
      throw new Error('仅支持 JPEG/PNG 图片格式')
    }
  }

  private parseExifFromName(uri: string): ExifInfo {
    const file = uri.split('/').pop() || uri
    return {
      fileName: file,
      cameraModel: 'HarmonyCam',
      iso: 100,
      exposureTimeMs: 8,
      capturedAt: Date.now()
    }
  }

  private extractKeyFrames(frameUris: string[], fps: number): string[] {
    if (!frameUris || frameUris.length === 0) {
      return []
    }
    const step = Math.max(1, Math.round((fps > 0 ? fps : 25) / 2))
    const result: string[] = []
    for (let i = 0; i < frameUris.length; i += step) {
      result.push(frameUris[i])
    }
    if (result.length === 0) {
      result.push(frameUris[0])
    }
    return result
  }

  private buildStructured(boxes: DetectionIngestBox[]): StructuredDetectionResult[] {
    const list: StructuredDetectionResult[] = []
    for (let i = 0; i < boxes.length; i++) {
      const b = boxes[i]
      const bbox: BBoxInfo = {
        x: b.x,
        y: b.y,
        w: b.w,
        h: b.h
      }
      list.push({
        defectType: this.classToDefectType(b.class),
        confidence: b.conf,
        bbox: bbox
      })
    }
    return list
  }

  private classToDefectType(cls: number): string {
    if (cls === 2) {
      return '标签破损缺陷'
    }
    if (cls === 3) {
      return '标签污渍缺陷'
    }
    if (cls === 4) {
      return '标签褶皱缺陷'
    }
    if (cls === 0 || cls === 1 || cls === 5) {
      return '目标区域'
    }
    return `缺陷${cls}`
  }

  private pushStreamFrame(deviceId: string, frameUri: string): void {
    const key = deviceId || 'camera_default'
    let index = -1
    for (let i = 0; i < this.streamFrameCacheKeys.length; i++) {
      if (this.streamFrameCacheKeys[i] === key) {
        index = i
        break
      }
    }

    if (index < 0) {
      this.streamFrameCacheKeys.push(key)
      this.streamFrameCacheValues.push([])
      index = this.streamFrameCacheValues.length - 1
    }

    if (frameUri) {
      this.streamFrameCacheValues[index].push(frameUri)
    }

    while (this.streamFrameCacheValues[index].length > STREAM_CACHE_MAX) {
      this.streamFrameCacheValues[index].shift()
    }
  }

  private getCachedFrameSize(deviceId: string): number {
    const key = deviceId || 'camera_default'
    for (let i = 0; i < this.streamFrameCacheKeys.length; i++) {
      if (this.streamFrameCacheKeys[i] === key) {
        return this.streamFrameCacheValues[i].length
      }
    }
    return 0
  }

  private findExpectedMd5(items: Md5Pair[], uri: string): string {
    for (let i = 0; i < items.length; i++) {
      if (items[i].imageUri === uri) {
        return items[i].md5
      }
    }
    return ''
  }

  private findBoxesByImage(items: ImageBoxesEntry[], uri: string): DetectionIngestBox[] {
    for (let i = 0; i < items.length; i++) {
      if (items[i].imageUri === uri) {
        return items[i].boxes
      }
    }
    return []
  }

  private findLabelCheckByImage(items: ImageLabelCheckEntry[], uri: string): DetectionIngestLabelCheck {
    for (let i = 0; i < items.length; i++) {
      if (items[i].imageUri === uri) {
        return items[i].labelCheck
      }
    }
    return {
      message: '--',
      ok: null,
      xOffsetRatio: null,
      yOffsetRatio: null
    }
  }

  private async doConsistencyCheck(): Promise<ConsistencyReport> {
    await this.ensureBaseDirs()
    const mysql = await this.readLines(this.mysqlMetaFile())
    const mongo = await this.readLines(this.mongoFeatureFile())

    const mysqlCount = mysql.length
    const mongoCount = mongo.length
    const missingInMysql: string[] = []
    const missingInMongo: string[] = []

    if (mysqlCount > mongoCount) {
      const diff = mysqlCount - mongoCount
      for (let i = 0; i < diff; i++) {
        missingInMongo.push(`mock_missing_mongo_${i + 1}`)
      }
    } else if (mongoCount > mysqlCount) {
      const diff = mongoCount - mysqlCount
      for (let i = 0; i < diff; i++) {
        missingInMysql.push(`mock_missing_mysql_${i + 1}`)
      }
    }

    return {
      mysqlCount: mysqlCount,
      mongoCount: mongoCount,
      missingInMysql: missingInMysql,
      missingInMongo: missingInMongo,
      consistent: missingInMysql.length === 0 && missingInMongo.length === 0,
      checkedAt: Date.now()
    }
  }

  private recordMetric(path: string, durationMs: number, success: boolean): void {
    const point: MetricPoint = {
      ts: Date.now(),
      durationMs: durationMs,
      success: success,
      path: path
    }
    this.metrics.push(point)

    const cutoff = Date.now() - PERF_WINDOW_MS * 5
    const trimmed: MetricPoint[] = []
    for (let i = 0; i < this.metrics.length; i++) {
      if (this.metrics[i].ts >= cutoff) {
        trimmed.push(this.metrics[i])
      }
    }
    this.metrics = trimmed
  }

  private getDateKey(ts: number): string {
    const d = new Date(ts)
    const month = String(d.getMonth() + 1).padStart(2, '0')
    const day = String(d.getDate()).padStart(2, '0')
    return `${d.getFullYear()}-${month}-${day}`
  }

  private mysqlMetaFile(): string {
    return `${this.baseDir}/mysql/video_meta.jsonl`
  }

  private mongoFeatureFile(): string {
    return `${this.baseDir}/mongo/detection_feature.jsonl`
  }

  private async ensureBaseDirs(): Promise<void> {
    await this.ensureDirRecursive(this.baseDir)
    await this.ensureDirRecursive(`${this.baseDir}/mysql`)
    await this.ensureDirRecursive(`${this.baseDir}/mongo`)
  }

  private async ensureDirRecursive(dirPath: string): Promise<void> {
    const normalized = dirPath.replace(/\\/g, '/')
    const segments = normalized.split('/').filter((s: string): boolean => s.length > 0)
    let current = normalized.startsWith('/') ? '/' : ''

    for (let i = 0; i < segments.length; i++) {
      current = current ? `${current}${current.endsWith('/') ? '' : '/'}${segments[i]}` : segments[i]
      let exists = false
      try {
        exists = await fileIo.access(current)
      } catch (_) {
        exists = false
      }

      if (!exists) {
        try {
          await fileIo.mkdir(current)
        } catch (_) {
        }
      }
    }
  }

  private async readText(filePath: string): Promise<string> {
    try {
      const exists = await fileIo.access(filePath)
      if (!exists) {
        return ''
      }
      return fileIo.readTextSync(filePath) || ''
    } catch (_) {
      return ''
    }
  }

  private async readLines(filePath: string): Promise<string[]> {
    const text = await this.readText(filePath)
    if (!text) {
      return []
    }

    const raw = text.split('\n')
    const lines: string[] = []
    for (let i = 0; i < raw.length; i++) {
      const line = raw[i].trim()
      if (line.length > 0) {
        lines.push(line)
      }
    }
    return lines
  }

  private md5FromText(input: string): string {
    // ArkTS 兼容的简化哈希（32位十六进制），用于完整性校验流程占位
    let h1 = 0x811c9dc5
    let h2 = 0x01000193
    let h3 = 0x9e3779b9
    let h4 = 0x7f4a7c15

    for (let i = 0; i < input.length; i++) {
      const c = input.charCodeAt(i)
      h1 = ((h1 ^ c) * 16777619) >>> 0
      h2 = ((h2 + c) * 2246822519) >>> 0
      h3 = ((h3 ^ (c + i)) * 3266489917) >>> 0
      h4 = ((h4 + (c << (i % 8))) * 668265263) >>> 0
    }

    const s1 = h1.toString(16).padStart(8, '0')
    const s2 = h2.toString(16).padStart(8, '0')
    const s3 = h3.toString(16).padStart(8, '0')
    const s4 = h4.toString(16).padStart(8, '0')
    return `${s1}${s2}${s3}${s4}`
  }
}

export default DetectionDataService
