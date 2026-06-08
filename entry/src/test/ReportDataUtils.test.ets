import { describe, it, expect } from '@ohos/hypium'
import { buildMockRecords } from '../main/ets/feature/report/utils/reportMockScript'
import { buildReportDashboard } from '../main/ets/feature/report/utils/reportDataUtils'

export default function reportDataUtilsTest() {
  describe('ReportDataUtilsTest', () => {
    it('should build dashboard with mock records', 0, () => {
      const records = buildMockRecords(48)
      const vm = buildReportDashboard(records)
      expect(vm.overview.cards.length).assertEqual(4)
      expect(vm.defect.totalDefects >= 0).assertTrue()
      expect(vm.defect.rows.length > 0).assertTrue()
    })

    it('should return empty state for empty records', 0, () => {
      const vm = buildReportDashboard([])
      expect(vm.overview.empty).assertTrue()
      expect(vm.defect.empty).assertTrue()
      expect(vm.defect.rows.length).assertEqual(0)
    })

    it('should generate breakdown groups', 0, () => {
      const records = buildMockRecords(30)
      const vm = buildReportDashboard(records)
      expect(vm.defect.severity.length > 0).assertTrue()
      expect(vm.defect.status.length > 0).assertTrue()
      expect(vm.defect.owner.length > 0).assertTrue()
    })
  })
}
