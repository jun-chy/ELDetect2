import { DetectionRecord } from './DetectionRecord'
import { RecordStatus } from '../viewmodel/DataTraceabilityModuleData'

export interface DefectRecordItem {
  checked: boolean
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

const LABELS_NAME_MAP: Record<number, string> = {
  0: '家电外包装纸盒',
  1: '能效标签完整外框',
  2: '标签破损缺陷',
  3: '标签污渍缺陷',
  4: '标签褶皱缺陷',
  5: '能效等级核心区域'
}

export class DefectRecordsDataAdapter {

  static convertToDefectRecordItem(record: DetectionRecord): DefectRecordItem {
    return {
      checked: false,
      id: record.id,
      model: DefectRecordsDataAdapter.extractModelName(record),
      defectType: DefectRecordsDataAdapter.getDefectType(record),
      locationDesc: DefectRecordsDataAdapter.generateLocationDesc(record),
      status: DefectRecordsDataAdapter.getStatusText(record),
      detectTime: DefectRecordsDataAdapter.formatTimestamp(record.timestamp),
      defectLevel: DefectRecordsDataAdapter.getDefectLevel(record),
      deviceName: DefectRecordsDataAdapter.getDeviceName(record),
      operatorName: '系统自动检测',
      batchNo: DefectRecordsDataAdapter.generateBatchNo(record.timestamp),
      remark: DefectRecordsDataAdapter.generateRemark(record)
    }
  }

  static convertRecords(records: DetectionRecord[]): DefectRecordItem[] {
    const items: DefectRecordItem[] = []
    for (let i = 0; i < records.length; i++) {
      items.push(DefectRecordsDataAdapter.convertToDefectRecordItem(records[i]))
    }
    return items
  }

  private static extractModelName(record: DetectionRecord): string {
    if (record.originalImageUri) {
      const uriParts: string[] = record.originalImageUri.split(/[/\\]/)
      const fileName: string = uriParts[uriParts.length - 1]
      if (fileName) {
        const nameWithoutExt: string = fileName.replace(/\.[^/.]+$/, '')
        if (nameWithoutExt && nameWithoutExt.length > 0) {
          return nameWithoutExt
        }
      }
    }
    return record.detectionParams.modelName || '未知型号'
  }

  private static getDefectType(record: DetectionRecord): string {
    if (!record.hasDefects || !record.detectionResults || record.detectionResults.length === 0) {
      return '合格'
    }

    for (let i = 0; i < record.detectionResults.length; i++) {
      const result = record.detectionResults[i]
      if (result.class >= 2 && result.class <= 4) {
        return LABELS_NAME_MAP[result.class] || `未知类型(${result.class})`
      }
    }

    return '合格'
  }

  private static generateLocationDesc(record: DetectionRecord): string {
    if (record.detectionResults && record.detectionResults.length > 0) {
      const firstResult = record.detectionResults[0]
      const x: number = Math.round(firstResult.x)
      const y: number = Math.round(firstResult.y)
      return `标签区域 (x:${x}, y:${y})`
    }

    if (record.labelPosition && record.labelPosition !== '--') {
      return record.labelPosition
    }

    return '未定位'
  }

  private static getRecordStatus(record: DetectionRecord): RecordStatus {
    if (record.hasDefects) {
      const hasHighConfidence: boolean = record.detectionResults.some(r => r.conf > 0.8)
      return hasHighConfidence ? RecordStatus.ABNORMAL : RecordStatus.REVIEWED
    }
    return RecordStatus.NORMAL
  }

  private static getStatusText(record: DetectionRecord): string {
    const status: RecordStatus = DefectRecordsDataAdapter.getRecordStatus(record)
    switch (status) {
      case RecordStatus.NORMAL:
        return '✅已完成'
      case RecordStatus.ABNORMAL:
        return '⏳待处理'
      case RecordStatus.REVIEWED:
        return '🔄处理中'
      case RecordStatus.RESOLVED:
        return '✅已完成'
      default:
        return '未知状态'
    }
  }

  static formatTimestamp(timestamp: number): string {
    const date: Date = new Date(timestamp)
    const month: string = String(date.getMonth() + 1).padStart(2, '0')
    const day: string = String(date.getDate()).padStart(2, '0')
    const hours: string = String(date.getHours()).padStart(2, '0')
    const minutes: string = String(date.getMinutes()).padStart(2, '0')
    const seconds: string = String(date.getSeconds()).padStart(2, '0')
    return `${month}-${day} ${hours}:${minutes}:${seconds}`
  }

  static getDefectLevel(record: DetectionRecord): string {
    if (!record.hasDefects || !record.detectionResults || record.detectionResults.length === 0) {
      return '低'
    }

    let maxConfidence: number = 0
    for (let i = 0; i < record.detectionResults.length; i++) {
      const conf: number = record.detectionResults[i].conf
      if (conf > maxConfidence) {
        maxConfidence = conf
      }
    }

    if (maxConfidence > 0.8) {
      return '高'
    } else if (maxConfidence >= 0.5) {
      return '中'
    } else {
      return '低'
    }
  }

  private static getDeviceName(record: DetectionRecord): string {
    if (record.deviceId && record.deviceId !== '') {
      return record.deviceId
    }

    const dataSourceMap: Record<string, string> = {
      'CAMERA': '摄像头设备',
      'VIDEO': '视频源',
      'IMAGE': '图像导入'
    }

    return dataSourceMap[record.dataSource] || '未知设备'
  }

  private static generateBatchNo(timestamp: number): string {
    const date: Date = new Date(timestamp)
    const year: number = date.getFullYear()
    const month: string = String(date.getMonth() + 1).padStart(2, '0')
    const day: string = String(date.getDate()).padStart(2, '0')
    return `B${year}${month}${day}`
  }

  static generateRemark(record: DetectionRecord): string {
    const parts: string[] = []

    if (record.hasDefects && record.defectCount > 0) {
      parts.push(`检测到${record.defectCount}处缺陷`)

      const defectTypes: string[] = []
      for (let i = 0; i < record.detectionResults.length; i++) {
        const className: number = record.detectionResults[i].class
        if (className >= 2 && className <= 4) {
          defectTypes.push(LABELS_NAME_MAP[className])
        }
      }
      if (defectTypes.length > 0) {
        const uniqueTypes: string[] = Array.from(new Set(defectTypes))
        parts.push(`类型：${uniqueTypes.join('、')}`)
      }
    } else {
      parts.push('检测结果正常')
    }

    const dataSourceDesc: Record<string, string> = {
      'CAMERA': '实时拍摄',
      'VIDEO': '视频帧提取',
      'IMAGE': '图像导入'
    }

    parts.push(`数据来源：${dataSourceDesc[record.dataSource] || record.dataSource}`)

    return parts.join('；')
  }
}
