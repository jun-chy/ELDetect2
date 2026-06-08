class OperationMetricItem {
  title: string
  value: string
  desc: string
  icon: string

  constructor(title: string, value: string, desc: string, icon: string) {
    this.title = title
    this.value = value
    this.desc = desc
    this.icon = icon
  }
}

class DeviceStatusItem {
  name: string
  value: string
  status: string
  color: string

  constructor(name: string, value: string, status: string, color: string) {
    this.name = name
    this.value = value
    this.status = status
    this.color = color
  }
}

class AlertRecordItem {
  title: string
  time: string
  level: string
  color: string

  constructor(title: string, time: string, level: string, color: string) {
    this.title = title
    this.time = time
    this.level = level
    this.color = color
  }
}

class TaskRecordItem {
  title: string
  owner: string
  time: string
  status: string

  constructor(title: string, owner: string, time: string, status: string) {
    this.title = title
    this.owner = owner
    this.time = time
    this.status = status
  }
}

@Component
export struct DeviceOperationModule {
  private metricList: OperationMetricItem[] = [
    new OperationMetricItem('在线设备', '12 / 12', '采集、推理、贴标链路全部在线', '🖥️'),
    new OperationMetricItem('平均帧率', '30 fps', '主检测链路运行稳定', '🎞️'),
    new OperationMetricItem('今日告警', '03', '2 条已恢复，1 条待复核', '🚨')
  ]

  private deviceStatusList: DeviceStatusItem[] = [
    new DeviceStatusItem('工业相机', '在线 · 30fps', '运行正常', '#1C9767'),
    new DeviceStatusItem('补光系统', '425 Lux', '亮度稳定', '#40BE7A'),
    new DeviceStatusItem('模型推理服务', '22 ms/张', '推理正常', '#1C9767'),
    new DeviceStatusItem('CPU / GPU', '43% / 57%', '负载适中', '#F0A24B'),
    new DeviceStatusItem('网络延迟', '16 ms', '连接良好', '#40BE7A'),
    new DeviceStatusItem('标签版本', 'v2.3.1', '当前生产版', '#7ED4A6')
  ]

  private alertList: AlertRecordItem[] = [
    new AlertRecordItem('光源波动告警', '08:12', '已恢复', '#40BE7A'),
    new AlertRecordItem('贴标偏移预警', '07:46', '待复核', '#F0A24B'),
    new AlertRecordItem('缓存占用偏高', '06:35', '已处理', '#1C9767')
  ]

  private taskList: TaskRecordItem[] = [
    new TaskRecordItem('工业相机巡检', '设备管理员', '今日 09:00', '已完成'),
    new TaskRecordItem('推理服务热更新', '算法工程师', '今日 07:30', '已完成'),
    new TaskRecordItem('夜间链路自检', '系统任务', '昨日 23:40', '已归档')
  ]

  @Builder
  private buildTopMetricCard(item: OperationMetricItem): void {
    Column({ space: 8 }) {
      Row({ space: 8 }) {
        Text(item.icon)
          .fontSize(18)

        Text(item.title)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor('#125543')
      }

      Text(item.value)
        .fontSize(28)
        .fontWeight(FontWeight.Bold)
        .fontColor('#1C9767')

      Text(item.desc)
        .fontSize(12)
        .lineHeight(18)
        .fontColor('#7A9185')
        .maxLines(2)
        .textOverflow({ overflow: TextOverflow.Ellipsis })
    }
    .layoutWeight(1)
    .height(128)
    .padding({ left: 18, right: 18, top: 16, bottom: 16 })
    .backgroundColor('#FFFFFF')
    .borderRadius(22)
    .shadow({
      radius: 12,
      color: '#10000000',
      offsetX: 0,
      offsetY: 6
    })
    .alignItems(HorizontalAlign.Start)
    .justifyContent(FlexAlign.Center)
  }

  @Builder
  private buildMetricSection(): void {
    Row({ space: 14 }) {
      ForEach(
        this.metricList,
        (item: OperationMetricItem) => {
          this.buildTopMetricCard(item)
        },
        (item: OperationMetricItem) => item.title
      )
    }
    .width('100%')
  }

  @Builder
  private buildDeviceStatusRow(item: DeviceStatusItem): void {
    Row() {
      Row({ space: 10 }) {
        Row()
          .width(10)
          .height(10)
          .backgroundColor(item.color)
          .borderRadius(5)

        Text(item.name)
          .fontSize(15)
          .fontColor('#355B4A')
      }

      Blank()

      Column({ space: 4 }) {
        Text(item.value)
          .fontSize(16)
          .fontWeight(FontWeight.Medium)
          .fontColor('#125543')

        Text(item.status)
          .fontSize(12)
          .fontColor('#7A9185')
      }
      .alignItems(HorizontalAlign.End)
    }
    .width('100%')
    .padding({ top: 10, bottom: 10 })
  }

  @Builder
  private buildDevicePanel(): void {
    Column({ space: 16 }) {
      Row() {
        Text('⚙️ 设备运行状态')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor('#125543')

        Blank()

        Text('实时监控')
          .fontSize(12)
          .fontColor('#1C9767')
          .padding({ left: 12, right: 12, top: 6, bottom: 6 })
          .backgroundColor('#ECF8F3')
          .borderRadius(12)
      }
      .width('100%')

      Column() {
        ForEach(
          this.deviceStatusList,
          (item: DeviceStatusItem, index: number) => {
            Column() {
              this.buildDeviceStatusRow(item)

              if (index < this.deviceStatusList.length - 1) {
                Row()
                  .width('100%')
                  .height(1)
                  .backgroundColor('#EEF3F0')
              }
            }
            .width('100%')
          },
          (item: DeviceStatusItem) => item.name
        )
      }
      .width('100%')
      .padding({ left: 14, right: 14, top: 6, bottom: 6 })
      .backgroundColor('#F8FBF9')
      .borderRadius(18)
    }
    .width('58%')
    .padding(20)
    .backgroundColor('#FFFFFF')
    .borderRadius(24)
    .shadow({
      radius: 12,
      color: '#10000000',
      offsetX: 0,
      offsetY: 6
    })
  }

  @Builder
  private buildAlertCard(item: AlertRecordItem): void {
    Column({ space: 8 }) {
      Row() {
        Text(item.title)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor('#244B3D')

        Blank()

        Text(item.time)
          .fontSize(12)
          .fontColor('#8AA194')
      }
      .width('100%')

      Row() {
        Row()
          .width(8)
          .height(8)
          .backgroundColor(item.color)
          .borderRadius(4)

        Text(item.level)
          .margin({ left: 8 })
          .fontSize(12)
          .fontColor('#6D8A7B')
      }
      .width('100%')
    }
    .width('100%')
    .padding(14)
    .backgroundColor('#F8FBF9')
    .borderRadius(16)
  }

  @Builder
  private buildAlertPanel(): void {
    Column({ space: 14 }) {
      Row() {
        Text('🚨 告警与恢复记录')
          .fontSize(20)
          .fontWeight(FontWeight.Bold)
          .fontColor('#125543')

        Blank()

        Text('近 24h')
          .fontSize(12)
          .fontColor('#8AA194')
      }
      .width('100%')

      Column({ space: 10 }) {
        ForEach(
          this.alertList,
          (item: AlertRecordItem) => {
            this.buildAlertCard(item)
          },
          (item: AlertRecordItem) => item.title
        )
      }
      .width('100%')
    }
    .width('42%')
    .padding(20)
    .backgroundColor('#FFFFFF')
    .borderRadius(24)
    .shadow({
      radius: 12,
      color: '#10000000',
      offsetX: 0,
      offsetY: 6
    })
  }

  @Builder
  private buildTaskRow(item: TaskRecordItem): void {
    Row() {
      Column({ space: 4 }) {
        Text(item.title)
          .fontSize(15)
          .fontWeight(FontWeight.Medium)
          .fontColor('#244B3D')

        Text(`${item.owner} · ${item.time}`)
          .fontSize(12)
          .fontColor('#8AA194')
      }
      .layoutWeight(1)
      .alignItems(HorizontalAlign.Start)

      Text(item.status)
        .fontSize(12)
        .fontColor('#1C9767')
        .padding({ left: 10, right: 10, top: 6, bottom: 6 })
        .backgroundColor('#ECF8F3')
        .borderRadius(12)
    }
    .width('100%')
    .padding({ left: 14, right: 14, top: 14, bottom: 14 })
    .backgroundColor('#F8FBF9')
    .borderRadius(16)
  }

  @Builder
  private buildTaskPanel(): void {
    Column({ space: 14 }) {
      Row() {
        Text('🧰 维护任务与巡检')
          .fontSize(19)
          .fontWeight(FontWeight.Bold)
          .fontColor('#125543')

        Blank()
      }
      .width('100%')

      Column({ space: 10 }) {
        ForEach(
          this.taskList,
          (item: TaskRecordItem) => {
            this.buildTaskRow(item)
          },
          (item: TaskRecordItem) => item.title
        )
      }
      .width('100%')
    }
    .width('58%')
    .height(228)
    .padding(20)
    .backgroundColor('#FFFFFF')
    .borderRadius(24)
    .shadow({
      radius: 12,
      color: '#10000000',
      offsetX: 0,
      offsetY: 6
    })
  }

  @Builder
  private buildHealthPanel(): void {
    Column({ space: 12 }) {
      Text('💚 系统健康摘要')
        .fontSize(19)
        .fontWeight(FontWeight.Bold)
        .fontColor('#125543')

      Text('当前设备链路运行总体稳定，工业相机、补光系统与推理服务均处于正常状态；今日告警共 3 条，其中 2 条已恢复，建议优先复核贴标偏移预警。')
        .fontSize(13)
        .lineHeight(23)
        .fontColor('#355B4A')

      Row({ space: 10 }) {
        this.buildHealthCard('在线率', '100%')
        this.buildHealthCard('恢复率', '66.7%')
      }
      .width('100%')
    }
    .width('42%')
    .height(228)
    .padding(20)
    .backgroundColor('#EAF7EF')
    .borderRadius(24)
    .justifyContent(FlexAlign.SpaceBetween)
  }

  @Builder
  private buildHealthCard(title: string, value: string): void {
    Column({ space: 6 }) {
      Text(title)
        .fontSize(12)
        .fontColor('#8AA194')

      Text(value)
        .fontSize(22)
        .fontWeight(FontWeight.Bold)
        .fontColor('#125543')
    }
    .layoutWeight(1)
    .padding(14)
    .backgroundColor('#F7FBF8')
    .borderRadius(16)
    .alignItems(HorizontalAlign.Start)
  }

  @Builder
  private buildActionSection(): void {
    Column({ space: 14 }) {
      Row() {
        Text('📄 操作区')
          .fontSize(18)
          .fontWeight(FontWeight.Bold)
          .fontColor('#125543')

        Blank()
      }
      .width('100%')

      Row({ space: 14 }) {
        Button('导出设备运行报表')
          .layoutWeight(1)
          .height(46)
          .backgroundColor('#1C9767')
          .fontColor('#FFFFFF')
          .fontSize(15)
          .borderRadius(16)

        Button('查看完整运维日志')
          .layoutWeight(1)
          .height(46)
          .backgroundColor('#ECF8F3')
          .fontColor('#1C9767')
          .fontSize(15)
          .borderRadius(16)
      }
      .width('100%')
    }
    .width('100%')
    .padding(20)
    .backgroundColor('#FFFFFF')
    .borderRadius(24)
    .shadow({
      radius: 12,
      color: '#10000000',
      offsetX: 0,
      offsetY: 6
    })
  }

  build(): void {
    Scroll() {
      Column({ space: 16 }) {
        // 第一层：三个核心指标卡
        this.buildMetricSection()

        // 第二层：设备运行状态 + 告警记录
        Row({ space: 16 }) {
          this.buildDevicePanel()
          this.buildAlertPanel()
        }
        .width('100%')
        .alignItems(VerticalAlign.Top)

        // 第三层：维护任务 + 系统健康摘要
        Row({ space: 16 }) {
          this.buildTaskPanel()
          this.buildHealthPanel()
        }
        .width('100%')
        .alignItems(VerticalAlign.Top)

        // 第四层：底部操作区
        this.buildActionSection()

        Blank()
          .height(92)
      }
      .width('100%')
      .padding({ left: 20, right: 20, top: 10, bottom: 0 })
    }
    .width('100%')
    .height('100%')
    .scrollBar(BarState.Off)
    .backgroundColor('#F3F8F5')
  }
}
