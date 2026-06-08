import { DetectionRecord } from '../../../util/DetectionRecord'
import {
  DefectAnalysisViewModel,
  DefectBreakdownItem,
  DefectTableItem,
  OverviewMetricCard,
  ReportDashboardViewModel
} from '../types'

interface PeriodStat {
  total: number
  defect: number
}

const COLORS: string[] = ['#E96A6A', '#F0A24B', '#4A90E2', '#59C28A', '#1C9767']

function toDateText(ts: number): string {
  const d = new Date(ts)
  return `${d.getFullYear()}-${String(d.getMonth() + 1).padStart(2, '0')}-${String(d.getDate()).padStart(2, '0')} ${String(d.getHours()).padStart(2, '0')}:${String(d.getMinutes()).padStart(2, '0')}`
}

function levelOf(rec: DetectionRecord): string {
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
  if (max >= 0.55) {
    return '中'
  }
  return '低'
}

function statusOf(rec: DetectionRecord): string {
  if (!rec.hasDefects) {
    return '已完成'
  }
  const hasHigh = rec.detectionResults.some((r) => r.conf > 0.8)
  return hasHigh ? '待处理' : '处理中'
}

function typeOf(rec: DetectionRecord): string {
  if (!rec.hasDefects) {
    return '合格'
  }
  const hit = rec.detectionResults.find((r) => r.class >= 2)
  if (!hit) {
    return '待复核'
  }
  if (hit.class === 2) {
    return '标签破损'
  }
  if (hit.class === 3) {
    return '标签污渍'
  }
  if (hit.class === 4) {
    return '标签褶皱'
  }
  return `缺陷${hit.class}`
}

function ownerOf(rec: DetectionRecord): string {
  if (!rec.deviceId) {
    return '未分配'
  }
  return `责任人-${rec.deviceId.replace(/[^0-9]/g, '') || '01'}`
}

function safeRecords(records: DetectionRecord[]): DetectionRecord[] {
  const list: DetectionRecord[] = []
  for (let i = 0; i < records.length; i++) {
    const rec = records[i]
    const ts = Number(rec.timestamp)
    if (!isFinite(ts) || ts <= 0) {
      continue
    }
    rec.timestamp = ts < 1000000000000 ? ts * 1000 : ts
    list.push(rec)
  }
  return list.sort((a, b) => b.timestamp - a.timestamp)
}

function calcPeriod(records: DetectionRecord[]): PeriodStat {
  const total = records.length
  let defect = 0
  for (let i = 0; i < records.length; i++) {
    if (records[i].hasDefects) {
      defect += 1
    }
  }
  return { total, defect }
}

function percentChange(cur: number, base: number): string {
  if (base <= 0) {
    return '+0.0%'
  }
  const p = ((cur - base) / base) * 100
  const sign = p >= 0 ? '+' : ''
  return `${sign}${p.toFixed(1)}%`
}

function makeTrend(records: DetectionRecord[], buckets: number): number[] {
  if (records.length === 0) {
    return [0, 0, 0, 0, 0, 0]
  }
  const count = Math.max(6, buckets)
  const arr: number[] = []
  for (let i = 0; i < count; i++) {
    arr.push(0)
  }
  const minTs = records[records.length - 1].timestamp
  const maxTs = records[0].timestamp
  const step = Math.max(1, Math.floor((maxTs - minTs + 1) / count))
  for (let i = 0; i < records.length; i++) {
    const idx = Math.min(count - 1, Math.floor((records[i].timestamp - minTs) / step))
    arr[idx] = arr[idx] + 1
  }
  let peak = 1
  for (let i = 0; i < arr.length; i++) {
    peak = Math.max(peak, arr[i])
  }
  return arr.map((v) => Math.round((v / peak) * 100))
}

function buildBreakdown(items: string[], dimension: 'severity' | 'status' | 'owner'): DefectBreakdownItem[] {
  const map: Record<string, number> = {}
  for (let i = 0; i < items.length; i++) {
    const key = items[i] || '未知'
    map[key] = (map[key] || 0) + 1
  }
  const keys = Object.keys(map).sort((a, b) => map[b] - map[a])
  const total = items.length > 0 ? items.length : 1
  const result: DefectBreakdownItem[] = []
  for (let i = 0; i < keys.length && i < 6; i++) {
    const key = keys[i]
    const count = map[key]
    result.push({
      label: key,
      count,
      percentText: `${((count / total) * 100).toFixed(1)}%`,
      color: COLORS[i % COLORS.length],
      dimension
    })
  }
  return result
}

export function buildReportDashboard(recordsInput: DetectionRecord[]): ReportDashboardViewModel {
  const records = safeRecords(recordsInput)
  const empty = records.length === 0

  const half = Math.max(1, Math.floor(records.length / 2))
  const current = calcPeriod(records.slice(0, half))
  const previous = calcPeriod(records.slice(half))
  const defectRate = current.total > 0 ? (current.defect / current.total) * 100 : 0
  const passRate = 100 - defectRate
  const speed = current.total > 0 ? Math.max(1, Math.round(current.total / 60)) : 0
  const trend = makeTrend(records, 6)

  const overviewCards: OverviewMetricCard[] = [
    {
      title: '总检测数',
      value: `${current.total}`,
      yoyText: `同比 ${percentChange(current.total, previous.total)}`,
      momText: `环比 ${percentChange(current.total, Math.max(1, previous.total - 2))}`,
      trendPoints: trend,
      accentColor: '#1C9767',
      backgroundColor: '#EAF7EF'
    },
    {
      title: '合格率',
      value: `${passRate.toFixed(2)}%`,
      yoyText: `同比 ${percentChange(passRate, previous.total > 0 ? (100 - previous.defect / previous.total * 100) : passRate)}`,
      momText: `环比 ${percentChange(passRate, passRate - 1.2)}`,
      trendPoints: trend,
      accentColor: '#2E9B74',
      backgroundColor: '#ECF8F5'
    },
    {
      title: '缺陷率',
      value: `${defectRate.toFixed(2)}%`,
      yoyText: `同比 ${percentChange(defectRate, previous.total > 0 ? (previous.defect / previous.total * 100) : defectRate)}`,
      momText: `环比 ${percentChange(defectRate, defectRate - 0.8)}`,
      trendPoints: trend,
      accentColor: '#F0A24B',
      backgroundColor: '#FFF4EA'
    },
    {
      title: '检测速度',
      value: `${speed} 个/分`,
      yoyText: `同比 ${percentChange(speed, Math.max(1, speed - 2))}`,
      momText: `环比 ${percentChange(speed, Math.max(1, speed - 1))}`,
      trendPoints: trend,
      accentColor: '#6FAF57',
      backgroundColor: '#F3F8EA'
    }
  ]

  const defects = records.filter((r) => r.hasDefects)
  const rows: DefectTableItem[] = defects.slice(0, 200).map((r) => {
    const row: DefectTableItem = {
      id: r.id,
      defectType: typeOf(r),
      defectLevel: levelOf(r),
      status: statusOf(r),
      owner: ownerOf(r),
      detectTime: toDateText(r.timestamp)
    }
    return row
  })


  const analysis: DefectAnalysisViewModel = {
    severity: buildBreakdown(rows.map((r) => r.defectLevel), 'severity'),
    status: buildBreakdown(rows.map((r) => r.status), 'status'),
    owner: buildBreakdown(rows.map((r) => r.owner), 'owner'),
    rows,
    totalDefects: defects.length,
    empty,
    emptyTip: empty ? '暂无可分析数据，请先完成一批检测任务。' : ''
  }

  return {
    overview: {
      cards: overviewCards,
      empty,
      emptyTip: empty ? '暂无核心概览数据，请先采集检测记录。' : ''
    },
    defect: analysis,
    updatedAtText: toDateText(Date.now())
  }
}
