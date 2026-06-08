import { fileIo } from '@kit.CoreFileKit'
import { ReportDashboardViewModel } from '../types'

const EXPORT_DIR = '/data/storage/el2/base/haps/entry/cache/report_exports'

function pad(n: number): string {
  return String(n).padStart(2, '0')
}

function timestampTag(ts: number): string {
  const d = new Date(ts)
  return `${d.getFullYear()}${pad(d.getMonth() + 1)}${pad(d.getDate())}_${pad(d.getHours())}${pad(d.getMinutes())}${pad(d.getSeconds())}`
}

async function ensureDir(path: string): Promise<void> {
  let exists = false
  try {
    exists = await fileIo.access(path)
  } catch (_) {
    exists = false
  }
  if (!exists) {
    await fileIo.mkdir(path)
  }
}

function writeFile(path: string, content: string): string {
  const file = fileIo.openSync(path, fileIo.OpenMode.READ_WRITE | fileIo.OpenMode.CREATE | fileIo.OpenMode.TRUNC)
  fileIo.writeSync(file.fd, content)
  fileIo.closeSync(file)
  return path
}

export async function exportDashboardExcel(vm: ReportDashboardViewModel): Promise<string> {
  await ensureDir(EXPORT_DIR)
  const ts = timestampTag(Date.now())
  const filePath = `${EXPORT_DIR}/report_${ts}.xlsx`
  const lines: string[] = []
  lines.push('类型,名称,数值,备注')
  for (let i = 0; i < vm.overview.cards.length; i++) {
    const c = vm.overview.cards[i]
    lines.push(`核心概览,${c.title},${c.value},${c.yoyText} ${c.momText}`)
  }
  for (let i = 0; i < vm.defect.rows.length && i < 500; i++) {
    const r = vm.defect.rows[i]
    lines.push(`缺陷明细,${r.id},${r.defectType},${r.defectLevel}/${r.status}/${r.owner}`)
  }
  return writeFile(filePath, lines.join('\n'))
}

export async function exportDashboardPdf(vm: ReportDashboardViewModel): Promise<string> {
  await ensureDir(EXPORT_DIR)
  const ts = timestampTag(Date.now())
  const filePath = `${EXPORT_DIR}/report_${ts}.pdf`
  const blocks: string[] = []
  blocks.push('ELDetect 报告导出（PDF）')
  blocks.push(`更新时间：${vm.updatedAtText}`)
  blocks.push('--- 核心概览 ---')
  for (let i = 0; i < vm.overview.cards.length; i++) {
    const c = vm.overview.cards[i]
    blocks.push(`${c.title}: ${c.value} (${c.yoyText}, ${c.momText})`)
  }
  blocks.push('--- 缺陷分析 ---')
  blocks.push(`缺陷总量: ${vm.defect.totalDefects}`)
  blocks.push(`严重程度维度: ${vm.defect.severity.map((it) => `${it.label}(${it.percentText})`).join(' / ')}`)
  blocks.push(`状态维度: ${vm.defect.status.map((it) => `${it.label}(${it.percentText})`).join(' / ')}`)
  blocks.push(`责任人维度: ${vm.defect.owner.map((it) => `${it.label}(${it.percentText})`).join(' / ')}`)
  return writeFile(filePath, blocks.join('\n'))
}
