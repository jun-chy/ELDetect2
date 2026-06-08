export interface OverviewMetricCard {
  title: string
  value: string
  yoyText: string
  momText: string
  trendPoints: number[]
  accentColor: string
  backgroundColor: string
}

export interface DefectBreakdownItem {
  label: string
  count: number
  percentText: string
  color: string
  dimension: 'severity' | 'status' | 'owner'
}

export interface DefectTableItem {
  id: string
  defectType: string
  defectLevel: string
  status: string
  owner: string
  detectTime: string
}

export interface ReportOverviewViewModel {
  cards: OverviewMetricCard[]
  empty: boolean
  emptyTip: string
}

export interface DefectAnalysisViewModel {
  severity: DefectBreakdownItem[]
  status: DefectBreakdownItem[]
  owner: DefectBreakdownItem[]
  rows: DefectTableItem[]
  totalDefects: number
  empty: boolean
  emptyTip: string
}

export interface ReportDashboardViewModel {
  overview: ReportOverviewViewModel
  defect: DefectAnalysisViewModel
  updatedAtText: string
}

export interface ServiceOptions {
  allowMock: boolean
}

export interface ServiceResult<T> {
  success: boolean
  code: number
  message: string
  data: T
}
