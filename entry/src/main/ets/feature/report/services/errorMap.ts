export const ReportErrorMap: Record<number, string> = {
  0: 'ok',
  401: '当前账号无数据报告访问权限',
  500: '报告数据加载失败，请稍后重试',
  1001: '数据为空，请先完成检测后再查看报告'
}

export function mapReportError(code: number, fallback: string = '未知错误'): string {
  return ReportErrorMap[code] || fallback
}
