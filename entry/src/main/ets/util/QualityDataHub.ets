import { common } from '@kit.AbilityKit'
import { fileIo } from '@kit.CoreFileKit'
import { DetectionRecord, DetectionParam, SimpleDetectionResult } from './DetectionRecord'
import { DetectionRecordStorage } from './DetectionRecordStorage'

export interface DetectionIngestBox {
  x: number
  y: number
  w: number
  h: number
  class: number
  conf: number
}

export interface DetectionIngestModel {
  modelName: string
  modelInputHeight: number
  modelInputWidth: number
  confThreshold: number
  maxResults: number
  nmsThreshold: number
}

export interface DetectionIngestLabelCheck {
  message: string
  ok: boolean | null
  xOffsetRatio: number | null
  yOffsetRatio: number | null
}

export interface DetectionIngestPayload {
  sourceType: 'CAMERA' | 'VIDEO' | 'IMAGE'
  timestamp: number
  deviceId: string
  model: DetectionIngestModel
  imageUri: string
  renderedUri: string
  boxes: DetectionIngestBox[]
  labelCheck: DetectionIngestLabelCheck
}

export interface HomeSnapshot {
  todayDetectCount: number
  passRate: number
  passRateText: string
  abnormalCount: number
  taskStatus: string
  lastBatchText: string
  updatedAt: number
}

export interface DefectRingBreakdown {
  qualifiedCount: number
  unqualifiedCount: number
  qualifiedPercentText: string
  unqualifiedPercentText: string
}

export interface DefectTrendSeriesItem {
  time: string
  value: number
  important: boolean
}

export interface DefectTypeDistributionItem {
  label: string
  percentText: string
  color: string
  count: number
}

export interface DefectProcessProgress {
  pendingPercent: number
  processingPercent: number
  completedPercent: number
  barPercent: number
}

export interface DefectTableRow {
  id: string
  model: string
  defectType: string
  locationDesc: string
  status: string
  detectTime: string
  defectLevel: string
  deviceName: string
  operatorName: string
  batchNo: string
  remark: string
}

export interface DefectRecordsSnapshot {
  range: 'today' | 'week' | 'month' | 'all'
  passRate: number
  passRateText: string
  ringBreakdown: DefectRingBreakdown
  trendSeries: DefectTrendSeriesItem[]
  defectTypeDistribution: DefectTypeDistributionItem[]
  processProgress: DefectProcessProgress
  tableRows: DefectTableRow[]
  totalCount: number
  updatedAt: number
}

export interface ReportCurrentBatch {
  title: string
  batchNo: string
  statusText: string
  formatText: string
  lastUpdatedText: string
}

export interface ReportSectionItem {
  title: string
  desc: string
  status: string
}

export interface ReportHistoryItem {
  name: string
  time: string
  tag: string
}

export interface ReportStatItem {
  title: string
  value: string
}

export interface ReportTrendItem {
  time: string
  rateText: string
  levelWidth: string
}

export interface ReportCategoryItem {
  name: string
  percentText: string
  color: string
  widthText: string
}

export interface ReportAnalysisStatItem {
  title: string
  value: string
  desc: string
  icon: string
}

export interface ReportFocusIssueItem {
  title: string
  desc: string
  tag: string
}

export interface ReportSnapshot {
  currentBatch: ReportCurrentBatch
  batchTitle: string
  batchNo: string
  statusText: string
  formatText: string
  lastUpdatedText: string
  sectionList: ReportSectionItem[]
  historyReports: ReportHistoryItem[]
  moduleStats: ReportStatItem[]
  statList: ReportStatItem[]
  defectTrend: ReportTrendItem[]
  defectCategory: ReportCategoryItem[]
  analysisStats: ReportAnalysisStatItem[]
  focusIssues: ReportFocusIssueItem[]
  updatedAt: number
}

interface IngestResult {
  saved: boolean
  reason: string
  recordId: string
}

interface DedupIndexData {
  updatedAt: number
  entries: Record<string, number>
}

const THROTTLE_MS: number = 3000
const RETENTION_MS: number = 30 * 24 * 60 * 60 * 1000
const HOME_FILE: string = 'home_snapshot.json'
const DEFECT_FILE: string = 'defect_records_snapshot.json'
const REPORT_FILE: string = 'report_snapshot.json'
const DEDUP_FILE: string = 'ingest_dedup_index.json'
const QUALITY_REFRESH_KEY: string = 'qualityDataRefresh'
const LEGACY_REFRESH_KEY: string = 'detectionRecordsRefresh'

const DEFECT_LABELS: Record<number, string> = {
  2: '标签破损缺陷',
  3: '标签污渍缺陷',
  4: '标签褶皱缺陷'
}
const DEFECT_COLORS: string[] = ['#117D56', '#2E986F', '#88D4AE', '#B8E6C9']

export class QualityDataHub {
  private static instance: QualityDataHub
  private context: common.UIAbilityContext | null = null
  private baseDir: string = '/data/storage/el2/base/haps/entry/cache/quality_data'
  private dedup: Record<string, number> = {}
  private dedupLoaded: boolean = false

  public static getInstance(): QualityDataHub {
    if (!QualityDataHub.instance) {
      QualityDataHub.instance = new QualityDataHub()
    }
    return QualityDataHub.instance
  }

  public setContext(ctx: common.UIAbilityContext): void {
    this.context = ctx
    if (ctx && ctx.cacheDir) {
      this.baseDir = `${ctx.cacheDir}/quality_data`
    }
  }

  public async ingestDetectionResult(payload: DetectionIngestPayload, force: boolean = false): Promise<IngestResult> {
    await this.ensureBaseDir()
    await this.loadDedupIfNeeded()

    const normalized: DetectionIngestPayload = this.normalizePayload(payload)
    const dedupKey: string = this.buildDedupKey(normalized)
    const lastTs: number = this.dedup[dedupKey] || 0
    if (!force && normalized.timestamp - lastTs < THROTTLE_MS) {
      const throttled: IngestResult = { saved: false, reason: 'throttled', recordId: '' }
      return throttled
    }

    const record: DetectionRecord = this.toRecord(normalized)
    const storage: DetectionRecordStorage = DetectionRecordStorage.getInstance()
    if (this.context) {
      storage.setContext(this.context)
    }
    await storage.saveRecord(record)

    this.dedup[dedupKey] = normalized.timestamp
    this.pruneDedupByRetention()
    try {
      const dedupData: DedupIndexData = { updatedAt: Date.now(), entries: this.dedup }
      await this.writeJson(this.pathOf(DEDUP_FILE), dedupData)
      await storage.cleanupRecordsOlderThan(RETENTION_MS)
      await this.rebuildSnapshots()
      this.bumpRefresh()
    } catch (error) {
      console.error('Post-ingest snapshot update failed, schedule retry:', error)
      this.scheduleSnapshotRetry()
    }

    const result: IngestResult = { saved: true, reason: force ? 'forced' : 'saved', recordId: record.id }
    return result
  }

  public async refreshFromStoredRecords(): Promise<void> {
    await this.ensureBaseDir()
    await this.rebuildSnapshots()
    this.bumpRefresh()
  }

  public async getHomeSnapshot(): Promise<HomeSnapshot> {
    await this.ensureBaseDir()
    const records: DetectionRecord[] = await this.loadRetentionRecords()
    const snapshot: HomeSnapshot = this.buildHomeSnapshot(records)
    try {
      await this.writeJson(this.pathOf(HOME_FILE), snapshot)
    } catch (_) {
    }
    return snapshot
  }

  public async getDefectRecordsSnapshot(range: 'today' | 'week' | 'month' | 'all' = 'all'): Promise<DefectRecordsSnapshot> {
    await this.ensureBaseDir()
    const records: DetectionRecord[] = await this.loadRetentionRecords()
    const snapshot: DefectRecordsSnapshot = this.buildDefectSnapshot(records, range)
    if (range === 'all') {
      try {
        await this.writeJson(this.pathOf(DEFECT_FILE), snapshot)
      } catch (_) {
      }
    }
    return snapshot
  }

  public async getReportSnapshot(range: 'today' | 'week' | 'month' | 'all' = 'all'): Promise<ReportSnapshot> {
    await this.ensureBaseDir()
    const records: DetectionRecord[] = await this.loadRetentionRecords()
    const scoped: DetectionRecord[] = this.filterByRange(records, range)
    const snapshot: ReportSnapshot = this.buildReportSnapshot(scoped)
    if (range === 'all') {
      try {
        await this.writeJson(this.pathOf(REPORT_FILE), snapshot)
      } catch (_) {
      }
    }
    return snapshot
  }

  private normalizePayload(payload: DetectionIngestPayload): DetectionIngestPayload {
    return {
      sourceType: payload.sourceType || 'IMAGE',
      timestamp: payload.timestamp > 0 ? payload.timestamp : Date.now(),
      deviceId: payload.deviceId || 'device_001',
      model: payload.model,
      imageUri: payload.imageUri || '',
      renderedUri: payload.renderedUri || payload.imageUri || '',
      boxes: payload.boxes ? payload.boxes.slice() : [],
      labelCheck: payload.labelCheck || this.emptyLabelCheck()
    }
  }

  private toRecord(payload: DetectionIngestPayload): DetectionRecord {
    const model = payload.model
    const params: DetectionParam = new DetectionParam(
      model.modelName,
      model.modelInputHeight,
      model.modelInputWidth,
      model.confThreshold,
      model.maxResults,
      model.nmsThreshold
    )
    const results: SimpleDetectionResult[] = []
    for (let i = 0; i < payload.boxes.length; i++) {
      const b = payload.boxes[i]
      results.push(new SimpleDetectionResult(b.x, b.y, b.w, b.h, b.class, b.conf))
    }
    return new DetectionRecord(
      `record_${payload.timestamp}_${Math.random().toString(36).substring(2, 10)}`,
      payload.timestamp,
      payload.deviceId,
      payload.imageUri,
      payload.renderedUri,
      params,
      results,
      payload.labelCheck.message,
      payload.labelCheck.ok,
      payload.labelCheck.xOffsetRatio,
      payload.labelCheck.yOffsetRatio,
      payload.sourceType
    )
  }

  private buildDedupKey(payload: DetectionIngestPayload): string {
    const sorted = payload.boxes.slice().sort((a: DetectionIngestBox, b: DetectionIngestBox) => {
      if (a.class !== b.class) {
        return a.class - b.class
      }
      if (a.x !== b.x) {
        return a.x - b.x
      }
      if (a.y !== b.y) {
        return a.y - b.y
      }
      if (a.w !== b.w) {
        return a.w - b.w
      }
      return a.h - b.h
    })

    const parts: string[] = []
    for (let i = 0; i < sorted.length; i++) {
      const b = sorted[i]
      parts.push(`${b.class}:${b.x.toFixed(2)}:${b.y.toFixed(2)}:${b.w.toFixed(2)}:${b.h.toFixed(2)}:${b.conf.toFixed(4)}`)
    }
    const raw = [
      payload.sourceType,
      payload.deviceId,
      payload.model.modelName,
      payload.labelCheck.ok === null ? 'null' : payload.labelCheck.ok ? '1' : '0',
      parts.join('|')
    ].join('#')
    return this.hash(raw)
  }

  private hash(value: string): string {
    let hash = 2166136261
    for (let i = 0; i < value.length; i++) {
      hash ^= value.charCodeAt(i)
      hash += (hash << 1) + (hash << 4) + (hash << 7) + (hash << 8) + (hash << 24)
    }
    return (hash >>> 0).toString(16)
  }

  private async rebuildSnapshots(): Promise<void> {
    const records: DetectionRecord[] = await this.loadRetentionRecords()
    await this.writeJson(this.pathOf(HOME_FILE), this.buildHomeSnapshot(records))
    await this.writeJson(this.pathOf(DEFECT_FILE), this.buildDefectSnapshot(records, 'all'))
    await this.writeJson(this.pathOf(REPORT_FILE), this.buildReportSnapshot(records))
  }

  private async loadRetentionRecords(): Promise<DetectionRecord[]> {
    const storage: DetectionRecordStorage = DetectionRecordStorage.getInstance()
    if (this.context) {
      storage.setContext(this.context)
    }
    const allRecords: DetectionRecord[] = await storage.loadAllRecords()
    return this.filterByRetention(allRecords)
  }

  private buildHomeSnapshot(records: DetectionRecord[]): HomeSnapshot {
    let today: DetectionRecord[] = this.filterByRange(records, 'today')
    if (today.length === 0 && records.length > 0) {
      const todayKey: string = this.date(Date.now())
      const fallbackToday: DetectionRecord[] = this.filterByDateKey(records, todayKey)
      if (fallbackToday.length > 0) {
        today = fallbackToday
      }
    }
    const total = today.length
    const normal = today.filter((r: DetectionRecord) => r.defectCount === 0).length
    const abnormal = today.filter((r: DetectionRecord) => this.statusOf(r) === 'ABNORMAL').length
    const passRate = total > 0 ? (normal / total) * 100 : 0
    const latest = records.length > 0 ? records[0] : null
    return {
      todayDetectCount: total,
      passRate: passRate,
      passRateText: `${passRate.toFixed(1)}%`,
      abnormalCount: abnormal,
      taskStatus: total > 0 ? '运行中' : '待机',
      lastBatchText: latest ? `最近批次：A${this.dateNumber(latest.timestamp)}` : '最近批次：--',
      updatedAt: Date.now()
    }
  }

  private buildDefectSnapshot(records: DetectionRecord[], range: 'today' | 'week' | 'month' | 'all'): DefectRecordsSnapshot {
    const scoped = this.filterByRange(records, range)
    const total = scoped.length
    const qualified = scoped.filter((r: DetectionRecord) => r.defectCount === 0).length
    const unqualified = Math.max(0, total - qualified)
    const passRate = total > 0 ? (qualified / total) * 100 : 0

    const trendMap: Record<string, number> = {}
    const trendOrderMap: Record<string, number> = {}
    const typeMap: Record<string, number> = {}
    let defectTotal = 0
    let pending = 0
    let processing = 0
    let completed = 0

    for (let i = 0; i < scoped.length; i++) {
      const rec = scoped[i]
      const trendKey: string = this.trendKeyByRange(rec.timestamp, range)
      trendMap[trendKey] = (trendMap[trendKey] || 0) + 1
      trendOrderMap[trendKey] = this.trendOrderByRange(rec.timestamp, range)

      const st = this.statusOf(rec)
      if (st === 'ABNORMAL') {
        pending += 1
      } else if (st === 'REVIEWED') {
        processing += 1
      } else {
        completed += 1
      }

      for (let j = 0; j < rec.detectionResults.length; j++) {
        const cls = rec.detectionResults[j].class
        if (cls >= 2 && cls <= 4) {
          const label = DEFECT_LABELS[cls] || `缺陷${cls}`
          typeMap[label] = (typeMap[label] || 0) + 1
          defectTotal += 1
        }
      }
    }

    const seedKeys = this.seedTrendKeys(range)
    for (let i = 0; i < seedKeys.length; i++) {
      const key = seedKeys[i]
      if (trendMap[key] === undefined) {
        trendMap[key] = 0
      }
      if (trendOrderMap[key] === undefined) {
        trendOrderMap[key] = this.trendOrderByLabel(key, range)
      }
    }

    const trendKeys = Object.keys(trendMap).sort((a: string, b: string) => trendOrderMap[a] - trendOrderMap[b])
    let maxTrend = 1
    for (let i = 0; i < trendKeys.length; i++) {
      if (trendMap[trendKeys[i]] > maxTrend) {
        maxTrend = trendMap[trendKeys[i]]
      }
    }
    const trendSeries: DefectTrendSeriesItem[] = []
    if (trendKeys.length === 0) {
      trendSeries.push({ time: '00:00', value: 0, important: false })
    } else {
      for (let i = 0; i < trendKeys.length; i++) {
        const key = trendKeys[i]
        const count = trendMap[key]
        trendSeries.push({
          time: key,
          value: Math.round((count / maxTrend) * 70),
          important: count >= maxTrend * 0.7
        })
      }
    }

    const typeKeys = Object.keys(typeMap).sort((a: string, b: string) => typeMap[b] - typeMap[a])
    const defectTypeDistribution: DefectTypeDistributionItem[] = []
    if (typeKeys.length === 0) {
      defectTypeDistribution.push({ label: '无缺陷', percentText: '100.0%', color: DEFECT_COLORS[0], count: total })
    } else {
      for (let i = 0; i < typeKeys.length; i++) {
        const label = typeKeys[i]
        const count = typeMap[label]
        const ratio = defectTotal > 0 ? (count / defectTotal) * 100 : 0
        defectTypeDistribution.push({
          label: label,
          percentText: `${ratio.toFixed(1)}%`,
          color: DEFECT_COLORS[i % DEFECT_COLORS.length],
          count: count
        })
      }
    }

    const tableRows = this.buildTableRows(scoped)
    const den = total > 0 ? total : 1
    const pendingPercent = Math.round((pending / den) * 100)
    const processingPercent = Math.round((processing / den) * 100)
    const completedPercent = Math.round((completed / den) * 100)

    return {
      range: range,
      passRate: passRate,
      passRateText: `${passRate.toFixed(2)}%`,
      ringBreakdown: {
        qualifiedCount: qualified,
        unqualifiedCount: unqualified,
        qualifiedPercentText: `合格 ${passRate.toFixed(2)}%`,
        unqualifiedPercentText: `不合格 ${(100 - passRate).toFixed(2)}%`
      },
      trendSeries: trendSeries,
      defectTypeDistribution: defectTypeDistribution,
      processProgress: {
        pendingPercent: pendingPercent,
        processingPercent: processingPercent,
        completedPercent: completedPercent,
        barPercent: Math.max(0, Math.min(100, processingPercent + completedPercent))
      },
      tableRows: tableRows,
      totalCount: total,
      updatedAt: Date.now()
    }
  }

  private trendKeyByRange(ts: number, range: 'today' | 'week' | 'month' | 'all'): string {
    const d = new Date(this.normalizeTimestamp(ts))
    if (range === 'today') {
      return `${String(d.getHours()).padStart(2, '0')}:00`
    }
    if (range === 'week') {
      return this.weekLabelByDay(d.getDay())
    }
    const month = String(d.getMonth() + 1).padStart(2, '0')
    const day = String(d.getDate()).padStart(2, '0')
    return `${month}-${day}`
  }

  private trendOrderByRange(ts: number, range: 'today' | 'week' | 'month' | 'all'): number {
    const d = new Date(this.normalizeTimestamp(ts))
    if (range === 'today') {
      return d.getHours()
    }
    if (range === 'week') {
      const day = d.getDay()
      return day === 0 ? 7 : day
    }
    return new Date(d.getFullYear(), d.getMonth(), d.getDate()).getTime()
  }

  private trendOrderByLabel(label: string, range: 'today' | 'week' | 'month' | 'all'): number {
    if (range === 'today') {
      return Number(label.split(':')[0]) || 0
    }
    if (range === 'week') {
      const order: Record<string, number> = {
        '周一': 1,
        '周二': 2,
        '周三': 3,
        '周四': 4,
        '周五': 5,
        '周六': 6,
        '周日': 7
      }
      return order[label] || 99
    }
    const parts = label.split('-')
    const month = parts.length > 0 ? Number(parts[0]) : 0
    const day = parts.length > 1 ? Number(parts[1]) : 0
    return month * 100 + day
  }

  private seedTrendKeys(range: 'today' | 'week' | 'month' | 'all'): string[] {
    if (range === 'today') {
      return ['00:00', '04:00', '08:00', '12:00', '16:00', '20:00']
    }
    if (range === 'week') {
      return ['周一', '周二', '周三', '周四', '周五', '周六', '周日']
    }
    if (range === 'month') {
      const now = new Date()
      const year = now.getFullYear()
      const month = now.getMonth()
      const days = new Date(year, month + 1, 0).getDate()
      const monthText = String(month + 1).padStart(2, '0')
      const labels: string[] = []
      for (let day = 1; day <= days; day++) {
        labels.push(`${monthText}-${String(day).padStart(2, '0')}`)
      }
      return labels
    }
    return []
  }

  private weekLabelByDay(day: number): string {
    if (day === 1) {
      return '周一'
    }
    if (day === 2) {
      return '周二'
    }
    if (day === 3) {
      return '周三'
    }
    if (day === 4) {
      return '周四'
    }
    if (day === 5) {
      return '周五'
    }
    if (day === 6) {
      return '周六'
    }
    return '周日'
  }

  private buildReportSnapshot(records: DetectionRecord[]): ReportSnapshot {
    const monthRecords = this.filterByRange(records, 'month')
    const latest = records.length > 0 ? records[0] : null
    const batchNo = latest ? `#${this.dateNumber(latest.timestamp)}` : '#--'
    const batchTitle = latest ? `检测批次报告 ${this.dateNumber(latest.timestamp)}` : '检测批次报告 --'

    const sectionList: ReportSectionItem[] = [
      { title: '能效标签校验明细', desc: '一级 / 二级 / 三级', status: '已纳入' },
      { title: '缺陷图片及分类', desc: '破损 / 污渍 / 褶皱 / 偏移', status: '已纳入' },
      { title: '比对结果与建议', desc: '自动汇总生成检测结论', status: '已纳入' },
      { title: '异常批次追踪信息', desc: '支持定位问题批次与时间段', status: '已纳入' }
    ]

    const statList: ReportStatItem[] = [
      { title: '待生成', value: monthRecords.length.toString() },
      { title: '已归档', value: records.length.toString() },
      { title: '本月导出', value: monthRecords.length.toString() }
    ]

    const defectTrend = this.buildReportTrend(monthRecords)
    const defectCategory = this.buildReportCategory(monthRecords)
    const analysisStats = this.buildAnalysisStats(monthRecords, defectTrend)
    const focusIssues = this.buildFocusIssues(defectCategory)

    return {
      currentBatch: {
        title: batchTitle,
        batchNo: batchNo,
        statusText: monthRecords.length > 0 ? '待生成' : '待数据',
        formatText: 'PDF / Excel',
        lastUpdatedText: latest ? this.dateText(latest.timestamp) : '暂无'
      },
      batchTitle: batchTitle,
      batchNo: batchNo,
      statusText: monthRecords.length > 0 ? '待生成' : '待数据',
      formatText: 'PDF / Excel',
      lastUpdatedText: latest ? this.dateText(latest.timestamp) : '暂无',
      sectionList: sectionList,
      historyReports: this.buildHistoryReports(records),
      moduleStats: statList,
      statList: statList,
      defectTrend: defectTrend,
      defectCategory: defectCategory,
      analysisStats: analysisStats,
      focusIssues: focusIssues,
      updatedAt: Date.now()
    }
  }

  private buildTableRows(records: DetectionRecord[]): DefectTableRow[] {
    const rows: DefectTableRow[] = []
    for (let i = 0; i < records.length; i++) {
      const rec = records[i]
      rows.push({
        id: rec.id,
        model: this.extractModel(rec),
        defectType: this.defectType(rec),
        locationDesc: this.location(rec),
        status: this.statusText(rec),
        detectTime: this.dateTime(rec.timestamp),
        defectLevel: this.level(rec),
        deviceName: rec.deviceId || 'unknown_device',
        operatorName: '系统自动检测',
        batchNo: `B${this.dateNumber(rec.timestamp)}`,
        remark: this.remark(rec)
      })
    }
    return rows
  }

  private buildHistoryReports(records: DetectionRecord[]): ReportHistoryItem[] {
    const sorted = records.slice().sort((a: DetectionRecord, b: DetectionRecord) => b.timestamp - a.timestamp)
    const used: Record<string, boolean> = {}
    const list: ReportHistoryItem[] = []
    for (let i = 0; i < sorted.length; i++) {
      const rec = sorted[i]
      const day = this.date(rec.timestamp)
      if (used[day]) {
        continue
      }
      used[day] = true
      const tag = list.length % 2 === 0 ? 'PDF' : 'Excel'
      list.push({
        name: `${day} 检测批次报告.${tag.toLowerCase()}`,
        time: this.relativeTime(rec.timestamp),
        tag: tag
      })
      if (list.length >= 3) {
        break
      }
    }
    if (list.length === 0) {
      list.push({ name: '暂无历史报告', time: '等待数据', tag: '--' })
    }
    return list
  }

  private buildReportTrend(records: DetectionRecord[]): ReportTrendItem[] {
    const slots = [0, 4, 8, 12, 16, 20]
    const counts = [0, 0, 0, 0, 0, 0]
    for (let i = 0; i < records.length; i++) {
      const hour = new Date(records[i].timestamp).getHours()
      const idx = Math.min(5, Math.floor(hour / 4))
      counts[idx] += 1
    }
    const total = records.length > 0 ? records.length : 1
    const result: ReportTrendItem[] = []
    for (let i = 0; i < slots.length; i++) {
      const rate = (counts[i] / total) * 100
      result.push({
        time: String(slots[i]).padStart(2, '0'),
        rateText: `${rate.toFixed(2)}%`,
        levelWidth: `${Math.max(8, Math.min(100, Math.round(rate * 4)))}%`
      })
    }
    return result
  }

  private buildReportCategory(records: DetectionRecord[]): ReportCategoryItem[] {
    const dist = this.buildDefectSnapshot(records, 'all').defectTypeDistribution
    const result: ReportCategoryItem[] = []
    for (let i = 0; i < dist.length; i++) {
      const it = dist[i]
      const pct = Number(it.percentText.replace('%', ''))
      result.push({
        name: it.label,
        percentText: it.percentText,
        color: it.color,
        widthText: `${Math.max(12, Math.min(100, Math.round(pct)))}%`
      })
    }
    return result
  }

  private buildAnalysisStats(
    records: DetectionRecord[],
    trend: ReportTrendItem[]
  ): ReportAnalysisStatItem[] {
    const total = records.length
    const defectRows = records.filter((r: DetectionRecord) => r.defectCount > 0).length
    const defectRate = total > 0 ? (defectRows / total) * 100 : 0
    let peak = '--'
    let peakValue = -1
    for (let i = 0; i < trend.length; i++) {
      const v = Number(trend[i].rateText.replace('%', ''))
      if (v > peakValue) {
        peakValue = v
        peak = `${trend[i].time}:00`
      }
    }
    return [
      { title: '当前缺陷率', value: `${defectRate.toFixed(2)}%`, desc: '较昨日对比', icon: '📊' },
      { title: '峰值时段', value: peak, desc: '重点关注', icon: '⚠️' },
      { title: '平均缺陷率', value: `${defectRate.toFixed(2)}%`, desc: '整体可控', icon: '📱' }
    ]
  }

  private buildFocusIssues(category: ReportCategoryItem[]): ReportFocusIssueItem[] {
    const list: ReportFocusIssueItem[] = []
    for (let i = 0; i < category.length && i < 3; i++) {
      const it = category[i]
      list.push({
        title: `${it.name}占比较高`,
        desc: `当前占比 ${it.percentText}，建议优先复核对应工位与来料环节。`,
        tag: i === 0 ? '优先排查' : i === 1 ? '建议复核' : '持续关注'
      })
    }
    if (list.length === 0) {
      list.push({ title: '暂无重点缺陷', desc: '当前检测记录中未发现需要重点关注的问题。', tag: '持续监控' })
    }
    return list
  }

  private emptyHome(): HomeSnapshot {
    return {
      todayDetectCount: 0,
      passRate: 0,
      passRateText: '0.0%',
      abnormalCount: 0,
      taskStatus: '待机',
      lastBatchText: '最近批次：--',
      updatedAt: Date.now()
    }
  }

  private filterByRetention(records: DetectionRecord[]): DetectionRecord[] {
    const cutoff = Date.now() - RETENTION_MS
    const retained: DetectionRecord[] = []
    for (let i = 0; i < records.length; i++) {
      const rec = records[i]
      const ts = this.normalizeTimestamp(rec.timestamp)
      if (ts >= cutoff) {
        rec.timestamp = ts
        retained.push(rec)
      }
    }
    return retained.sort((a: DetectionRecord, b: DetectionRecord) => b.timestamp - a.timestamp)
  }

  private filterByRange(records: DetectionRecord[], range: 'today' | 'week' | 'month' | 'all'): DetectionRecord[] {
    if (range === 'all') {
      const allRecords: DetectionRecord[] = []
      for (let i = 0; i < records.length; i++) {
        const rec = records[i]
        rec.timestamp = this.normalizeTimestamp(rec.timestamp)
        allRecords.push(rec)
      }
      return allRecords.sort((a: DetectionRecord, b: DetectionRecord) => b.timestamp - a.timestamp)
    }
    const now = new Date()
    let start = 0
    if (range === 'today') {
      start = new Date(now.getFullYear(), now.getMonth(), now.getDate()).getTime()
    } else if (range === 'week') {
      const d = new Date(now)
      const day = d.getDay()
      d.setDate(d.getDate() - day + (day === 0 ? -6 : 1))
      d.setHours(0, 0, 0, 0)
      start = d.getTime()
    } else {
      start = new Date(now.getFullYear(), now.getMonth(), 1).getTime()
    }
    const scoped: DetectionRecord[] = []
    for (let i = 0; i < records.length; i++) {
      const rec = records[i]
      const ts = this.normalizeTimestamp(rec.timestamp)
      rec.timestamp = ts
      if (ts >= start) {
        scoped.push(rec)
      }
    }
    return scoped.sort((a: DetectionRecord, b: DetectionRecord) => b.timestamp - a.timestamp)
  }

  private statusOf(rec: DetectionRecord): 'NORMAL' | 'ABNORMAL' | 'REVIEWED' {
    if (rec.defectCount <= 0) {
      return 'NORMAL'
    }
    return rec.detectionResults.some((r: SimpleDetectionResult) => r.conf > 0.8) ? 'ABNORMAL' : 'REVIEWED'
  }

  private defectType(rec: DetectionRecord): string {
    if (!rec.detectionResults || rec.detectionResults.length === 0) {
      return '合格'
    }
    for (let i = 0; i < rec.detectionResults.length; i++) {
      const cls = rec.detectionResults[i].class
      if (cls >= 2 && cls <= 4) {
        return DEFECT_LABELS[cls] || `缺陷${cls}`
      }
    }
    return '合格'
  }

  private location(rec: DetectionRecord): string {
    if (!rec.detectionResults || rec.detectionResults.length === 0) {
      return rec.labelPosition || '未定位'
    }
    const first = rec.detectionResults[0]
    return `标签区域 (x:${Math.round(first.x)}, y:${Math.round(first.y)})`
  }

  private statusText(rec: DetectionRecord): string {
    const st = this.statusOf(rec)
    if (st === 'NORMAL') {
      return '已完成'
    }
    if (st === 'ABNORMAL') {
      return '待处理'
    }
    return '处理中'
  }

  private level(rec: DetectionRecord): string {
    if (!rec.detectionResults || rec.detectionResults.length === 0) {
      return '低'
    }
    let max = 0
    for (let i = 0; i < rec.detectionResults.length; i++) {
      if (rec.detectionResults[i].conf > max) {
        max = rec.detectionResults[i].conf
      }
    }
    if (max > 0.8) {
      return '高'
    }
    if (max >= 0.5) {
      return '中'
    }
    return '低'
  }

  private remark(rec: DetectionRecord): string {
    if (rec.defectCount <= 0) {
      return `检测结果正常，来源：${rec.dataSource}`
    }
    return `检测到${rec.defectCount}处缺陷，来源：${rec.dataSource}`
  }

  private extractModel(rec: DetectionRecord): string {
    const uri = rec.originalImageUri || ''
    if (uri) {
      const parts = uri.split(/[/\\]/)
      const file = parts.length > 0 ? parts[parts.length - 1] : ''
      const pure = file.replace(/\.[^/.]+$/, '')
      if (pure) {
        return pure
      }
    }
    return rec.detectionParams.modelName || 'unknown_model'
  }

  private dateTime(ts: number): string {
    const d = new Date(this.normalizeTimestamp(ts))
    return `${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')} ${String(d.getHours()).padStart(2, '0')}:${String(d.getMinutes()).padStart(2, '0')}:${String(d.getSeconds()).padStart(2, '0')}`
  }

  private date(ts: number): string {
    const d = new Date(this.normalizeTimestamp(ts))
    return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')}`
  }

  private dateText(ts: number): string {
    return this.date(ts)
  }

  private dateNumber(ts: number): string {
    const d = new Date(this.normalizeTimestamp(ts))
    return `${d.getFullYear()}${String(d.getMonth() + 1).padStart(2, '0')}${String(d.getDate()).padStart(2, '0')}`
  }

  private relativeTime(ts: number): string {
    const now = new Date()
    const cur = new Date(this.normalizeTimestamp(ts))
    if (this.date(now.getTime()) === this.date(cur.getTime())) {
      return '今日生成'
    }
    const diff = Math.floor((now.getTime() - cur.getTime()) / (24 * 60 * 60 * 1000))
    if (diff === 1) {
      return '昨日生成'
    }
    if (diff === 2) {
      return '两日前'
    }
    return `${diff}日前`
  }

  private normalizeTimestamp(rawTs: number): number {
    let ts: number = Number(rawTs)
    if (!isFinite(ts) || ts <= 0) {
      ts = Date.parse(String(rawTs))
    }
    if (!isFinite(ts) || ts <= 0) {
      return 0
    }
    if (ts < 1000000000000) {
      ts = ts * 1000
    } else if (ts > 1000000000000000) {
      ts = Math.floor(ts / 1000)
    }
    return ts
  }

  private filterByDateKey(records: DetectionRecord[], targetDateKey: string): DetectionRecord[] {
    const scoped: DetectionRecord[] = []
    for (let i = 0; i < records.length; i++) {
      const rec = records[i]
      const ts = this.normalizeTimestamp(rec.timestamp)
      if (ts <= 0) {
        continue
      }
      rec.timestamp = ts
      if (this.date(ts) === targetDateKey) {
        scoped.push(rec)
      }
    }
    return scoped.sort((a: DetectionRecord, b: DetectionRecord) => b.timestamp - a.timestamp)
  }

  private pathOf(fileName: string): string {
    return `${this.baseDir}/${fileName}`
  }

  private async ensureBaseDir(): Promise<void> {
    let exists = false
    try {
      exists = await fileIo.access(this.baseDir)
    } catch (_) {
      exists = false
    }
    if (!exists) {
      await fileIo.mkdir(this.baseDir)
    }
  }

  private async loadDedupIfNeeded(): Promise<void> {
    if (this.dedupLoaded) {
      return
    }
    const data = await this.readJson<DedupIndexData>(this.pathOf(DEDUP_FILE))
    this.dedup = data && data.entries ? data.entries : {}
    this.dedupLoaded = true
  }

  private async readJson<T>(filePath: string): Promise<T | null> {
    try {
      const exists = await fileIo.access(filePath)
      if (!exists) {
        return null
      }
      const text = fileIo.readTextSync(filePath)
      if (!text) {
        return null
      }
      return JSON.parse(text) as T
    } catch (_) {
      return null
    }
  }

  private async writeJson(filePath: string, data: Object): Promise<void> {
    const file = fileIo.openSync(filePath, fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC)
    fileIo.writeSync(file.fd, JSON.stringify(data, null, 2))
    fileIo.closeSync(file)
  }

  private bumpRefresh(): void {
    const q = (AppStorage.get(QUALITY_REFRESH_KEY) as number) || 0
    AppStorage.setOrCreate(QUALITY_REFRESH_KEY, q + 1)

    const l = (AppStorage.get(LEGACY_REFRESH_KEY) as number) || 0
    AppStorage.setOrCreate(LEGACY_REFRESH_KEY, l + 1)
  }

  private scheduleSnapshotRetry(): void {
    setTimeout(async () => {
      try {
        await this.refreshFromStoredRecords()
      } catch (_) {
      }
    }, 1000)
  }

  private pruneDedupByRetention(): void {
    const cutoff = Date.now() - RETENTION_MS
    const keys = Object.keys(this.dedup)
    const nextDedup: Record<string, number> = {}
    for (let i = 0; i < keys.length; i++) {
      const key = keys[i]
      const ts = this.dedup[key]
      if (ts && ts >= cutoff) {
        nextDedup[key] = ts
      }
    }
    this.dedup = nextDedup
  }

  private emptyLabelCheck(): DetectionIngestLabelCheck {
    return { message: '--', ok: null, xOffsetRatio: null, yOffsetRatio: null }
  }
}

export default QualityDataHub.getInstance()
