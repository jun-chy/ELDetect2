import localUnitTest from './LocalUnit.test'
import detectionDataServiceTest from './DetectionDataService.test'
import reportDataUtilsTest from './ReportDataUtils.test'

export default function testsuite() {
  localUnitTest()
  detectionDataServiceTest()
  reportDataUtilsTest()
}
