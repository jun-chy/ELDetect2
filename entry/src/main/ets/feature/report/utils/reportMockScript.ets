import { DetectionRecord, DetectionParam, SimpleDetectionResult } from '../../../util/DetectionRecord'

export function buildMockRecords(count: number = 72): DetectionRecord[] {
  const list: DetectionRecord[] = []
  const base = Date.now() - 3 * 24 * 60 * 60 * 1000
  for (let i = 0; i < count; i++) {
    const ts = base + i * 60 * 60 * 1000
    const params = new DetectionParam('el_mock_model', 640, 640, 0.5, 20, 0.45)
    const cls = i % 5 === 0 ? 4 : i % 3 === 0 ? 3 : i % 2 === 0 ? 2 : 1
    const conf = i % 4 === 0 ? 0.9 : i % 4 === 1 ? 0.78 : 0.62
    const results: SimpleDetectionResult[] = cls >= 2
      ? [new SimpleDetectionResult(100 + (i % 50), 80 + (i % 40), 120, 140, cls, conf)]
      : []
    list.push(
      new DetectionRecord(
        `mock_${ts}_${i}`,
        ts,
        `device_${(i % 4) + 1}`,
        `/mock/input_${i}.png`,
        `/mock/render_${i}.png`,
        params,
        results,
        results.length > 0 ? '位置偏差' : '位置合规',
        results.length === 0,
        results.length > 0 ? 2.3 : 0,
        results.length > 0 ? 1.2 : 0,
        i % 2 === 0 ? 'IMAGE' : 'CAMERA'
      )
    )
  }
  return list.sort((a, b) => b.timestamp - a.timestamp)
}
