export class DefectDetailData {
  id: string = ''
  model: string = ''
  defectType: string = ''
  locationDesc: string = ''
  status: string = ''
  detectTime: string = ''
  defectLevel: string = ''
  deviceName: string = ''
  operatorName: string = ''
  batchNo: string = ''
  remark: string = ''

  constructor(
    id: string,
    model: string,
    defectType: string,
    locationDesc: string,
    status: string,
    detectTime: string,
    defectLevel: string,
    deviceName: string,
    operatorName: string,
    batchNo: string,
    remark: string
  ) {
    this.id = id
    this.model = model
    this.defectType = defectType
    this.locationDesc = locationDesc
    this.status = status
    this.detectTime = detectTime
    this.defectLevel = defectLevel
    this.deviceName = deviceName
    this.operatorName = operatorName
    this.batchNo = batchNo
    this.remark = remark
  }
}

@Component
export struct DefectDetailPage {
  @Prop detail: DefectDetailData = new DefectDetailData(
    '',
    '',
    '',
    '',
    '',
    '',
    '',
    '',
    '',
    '',
    ''
  )

  onBack: () => void = () => {}

  private getStatusTextColor(status: string): string {
    if (status.indexOf('待处理') >= 0) {
      return '#A66B00'
    }
    if (status.indexOf('处理中') >= 0) {
      return '#117D56'
    }
    return '#0B7A4E'
  }

  private getStatusBgColor(status: string): string {
    if (status.indexOf('待处理') >= 0) {
      return '#FFF5DD'
    }
    if (status.indexOf('处理中') >= 0) {
      return '#E8F8F1'
    }
    return '#EAF7F0'
  }

  private back(): void {
    this.onBack()
  }

  @Builder
  private buildInfoRow(label: string, value: string): void {
    Row() {
      Text(label)
        .fontSize(15)
        .fontWeight(FontWeight.Medium)
        .fontColor('#6B7D76')
        .width(130)

      Text(value)
        .fontSize(16)
        .fontColor('#22322C')
        .layoutWeight(1)
        .maxLines(3)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .width('100%')
    .padding({ top: 14, bottom: 14 })
    .border({
      width: { bottom: 1 },
      color: '#EDF3EF'
    })
  }

  build() {
    Column({ space: 18 }) {
      Row() {
        Row({ space: 8 }) {
          Text('←')
            .fontSize(20)
            .fontColor('#117D56')

          Text('返回')
            .fontSize(16)
            .fontWeight(FontWeight.Medium)
            .fontColor('#117D56')
        }
        .onClick(() => {
          this.back()
        })

        Text('缺陷详情')
          .fontSize(24)
          .fontWeight(FontWeight.Bold)
          .fontColor('#17362B')
      }
      .width('100%')
      .justifyContent(FlexAlign.SpaceBetween)

      Column({ space: 14 }) {
        Row() {
          Column({ space: 8 }) {
            Text(this.detail.id)
              .fontSize(26)
              .fontWeight(FontWeight.Bold)
              .fontColor('#17362B')

            Text(this.detail.model)
              .fontSize(16)
              .fontColor('#6D7B74')
          }
          .alignItems(HorizontalAlign.Start)

          Row() {
            Text(this.detail.status)
              .fontSize(13)
              .fontColor(this.getStatusTextColor(this.detail.status))
              .padding({ left: 12, right: 12, top: 6, bottom: 6 })
              .backgroundColor(this.getStatusBgColor(this.detail.status))
              .borderRadius(999)
          }
        }
        .width('100%')
        .justifyContent(FlexAlign.SpaceBetween)

        Column() {
          this.buildInfoRow('产品型号', this.detail.model)
          this.buildInfoRow('缺陷类型', this.detail.defectType)
          this.buildInfoRow('位置描述', this.detail.locationDesc)
          this.buildInfoRow('检测时间', this.detail.detectTime)
          this.buildInfoRow('缺陷等级', this.detail.defectLevel)
          this.buildInfoRow('检测设备', this.detail.deviceName)
          this.buildInfoRow('操作人员', this.detail.operatorName)
          this.buildInfoRow('批次编号', this.detail.batchNo)
          this.buildInfoRow('备注说明', this.detail.remark)
        }
        .width('100%')
      }
      .width('100%')
      .padding(22)
      .backgroundColor('#FFFFFF')
      .borderRadius(24)
    }
    .width('100%')
    .height('100%')
    .padding(20)
    .backgroundColor('#F3FBF6')
  }
}