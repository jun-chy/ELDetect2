export interface AuthResult {
  ok: boolean
  code: number
  message: string
}

export function ensureReportAccess(): AuthResult {
  const role = (AppStorage.get('userRole') as string) || 'admin'
  if (role === 'guest') {
    return { ok: false, code: 401, message: '无权访问报告模块' }
  }
  return { ok: true, code: 0, message: 'ok' }
}
