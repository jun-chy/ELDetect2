import { mapReportError } from './errorMap'

export interface RequestResult<T> {
  success: boolean
  code: number
  message: string
  durationMs: number
  data: T
}

export async function request<T>(executor: () => Promise<T>, fallbackData: T): Promise<RequestResult<T>> {
  const start = Date.now()
  try {
    const data = await executor()
    return {
      success: true,
      code: 0,
      message: 'ok',
      durationMs: Date.now() - start,
      data
    }
  } catch (error) {
    const message = String(error)
    return {
      success: false,
      code: 500,
      message: mapReportError(500, message),
      durationMs: Date.now() - start,
      data: fallbackData
    }
  }
}
