import { DetectionRecord } from '../../../util/DetectionRecord'
import DetectionRecordStorage from '../../../util/DetectionRecordStorage'
import { mapReportError } from './errorMap'
import { ensureReportAccess } from './authGuard'
import { request } from './request'
import { buildMockRecords } from '../utils/reportMockScript'
import { buildReportDashboard } from '../utils/reportDataUtils'
import { exportDashboardExcel, exportDashboardPdf } from '../utils/exportUtils'
import { ReportDashboardViewModel, ServiceOptions, ServiceResult } from '../types'

function emptyDashboard(): ReportDashboardViewModel {
  return buildReportDashboard([])
}

export class ReportDataService {
  public static async loadDashboard(options: ServiceOptions = { allowMock: false }): Promise<ServiceResult<ReportDashboardViewModel>> {
    const auth = ensureReportAccess()
    if (!auth.ok) {
      return {
        success: false,
        code: auth.code,
        message: mapReportError(auth.code, auth.message),
        data: emptyDashboard()
      }
    }

    const ret = await request<DetectionRecord[]>(async () => {
      const records = await DetectionRecordStorage.loadAllRecords()
      if (records.length === 0 && options.allowMock) {
        return buildMockRecords(96)
      }
      return records
    }, [])

    if (!ret.success) {
      return {
        success: false,
        code: ret.code,
        message: ret.message,
        data: emptyDashboard()
      }
    }

    if (ret.data.length === 0) {
      return {
        success: false,
        code: 1001,
        message: mapReportError(1001),
        data: emptyDashboard()
      }
    }

    return {
      success: true,
      code: 0,
      message: 'ok',
      data: buildReportDashboard(ret.data)
    }
  }

  public static async exportExcel(vm: ReportDashboardViewModel): Promise<ServiceResult<string>> {
    const ret = await request<string>(() => exportDashboardExcel(vm), '')
    return {
      success: ret.success,
      code: ret.code,
      message: ret.message,
      data: ret.data
    }
  }

  public static async exportPdf(vm: ReportDashboardViewModel): Promise<ServiceResult<string>> {
    const ret = await request<string>(() => exportDashboardPdf(vm), '')
    return {
      success: ret.success,
      code: ret.code,
      message: ret.message,
      data: ret.data
    }
  }
}

export default ReportDataService
