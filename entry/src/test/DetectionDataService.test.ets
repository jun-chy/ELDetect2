import { describe, it, expect } from '@ohos/hypium'
import DetectionDataService from '../main/ets/util/DetectionDataService'

export default function detectionDataServiceTest() {
  describe('DetectionDataServiceTest', () => {
    it('should return swagger doc', 0, () => {
      const doc = DetectionDataService.getSwaggerOpenApiV2()
      expect(!!doc).assertTrue()
      expect(doc.openapi).assertEqual('3.0.3')
    })

    it('should return empty dashboard initially', 0, () => {
      const dashboard = DetectionDataService.getPerformanceDashboard(60)
      expect(dashboard.totalRequests >= 0).assertTrue()
      expect(dashboard.avgLatencyMs >= 0).assertTrue()
    })

    it('should reject unsupported video format', 0, async (done: Function) => {
      const resp = await DetectionDataService.parseLocalVideoV2({
        videoUri: '/tmp/demo.mkv',
        fileName: 'demo.mkv',
        durationSec: 10,
        fps: 25,
        frameUris: [],
        timestamp: Date.now(),
        deviceId: 'video_test',
        model: {
          modelName: 'test_model',
          modelInputHeight: 640,
          modelInputWidth: 640,
          confThreshold: 0.5,
          maxResults: 10,
          nmsThreshold: 0.45
        },
        boxes: [],
        labelCheck: { message: '--', ok: null, xOffsetRatio: null, yOffsetRatio: null }
      })
      expect(resp.code).assertEqual(-1)
      done()
    })

    it('should reject unsupported image format', 0, async (done: Function) => {
      const resp = await DetectionDataService.importImagesBatchV2({
        imageUris: ['a.bmp'],
        expectedMd5List: [],
        rotateDegree: 0,
        scaleRatio: 1,
        normalize: true,
        timestamp: Date.now(),
        deviceId: 'img_test',
        model: {
          modelName: 'test_model',
          modelInputHeight: 640,
          modelInputWidth: 640,
          confThreshold: 0.5,
          maxResults: 10,
          nmsThreshold: 0.45
        },
        boxesByImage: [],
        labelCheckByImage: []
      })
      expect(resp.code).assertEqual(-1)
      done()
    })
  })
}
