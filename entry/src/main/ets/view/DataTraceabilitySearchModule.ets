import { BreakpointConstants } from '../common/BreakpointConstants';
import { FilterType, RecordStatus } from '../viewmodel/DataTraceabilityModuleData';
import DataTraceabilityModel from '../viewmodel/DataTraceabilityModuleData';
import { MorandiGreenTheme } from '../common/MorandiGreenTheme';

@Component
export struct DataTraceabilitySearchModule {
  @StorageLink('currentWidthBreakpoint') currentWidthBreakpoint: string = BreakpointConstants.BREAKPOINT_LG;
  @State searchText: string = '';
  @State showAdvancedFilter: boolean = false;
  @State selectedFilterType: FilterType = FilterType.ALL;
  @State selectedStatusFilters: RecordStatus[] = [];
  @State selectedDefectTypes: number[] = [];

  onFilterChanged?: () => void;

  private filterTypeLabels: string[] = ['全部', '今日', '本周', '本月', '自定义'];
  private statusLabels: string[] = ['正常', '异常', '待审核', '已解决'];
  private statusColors: string[] = ['#2F7A63', '#AA5F68', '#A5744F', '#2E6E8E'];

  aboutToAppear() {
    this.selectedFilterType = DataTraceabilityModel.currentFilterType;
    this.selectedStatusFilters = [...DataTraceabilityModel.selectedStatus];
    this.selectedDefectTypes = [...DataTraceabilityModel.selectedDefectTypes];
  }

  private emitChange(): void {
    if (this.onFilterChanged) {
      this.onFilterChanged();
    }
  }

  private onSearchChanged(text: string): void {
    this.searchText = text;
    DataTraceabilityModel.setSearchKeyword(text);
    this.emitChange();
  }

  private onFilterTypeChanged(type: FilterType): void {
    this.selectedFilterType = type;
    DataTraceabilityModel.setFilterType(type);
    this.emitChange();
  }

  private onStatusToggle(status: RecordStatus): void {
    const index: number = this.selectedStatusFilters.indexOf(status);
    if (index > -1) {
      this.selectedStatusFilters.splice(index, 1);
    } else {
      this.selectedStatusFilters.push(status);
    }
    DataTraceabilityModel.toggleStatusFilter(status);
    this.emitChange();
  }

  private onDefectTypeToggle(type: number): void {
    const index: number = this.selectedDefectTypes.indexOf(type);
    if (index > -1) {
      this.selectedDefectTypes.splice(index, 1);
    } else {
      this.selectedDefectTypes.push(type);
    }
    DataTraceabilityModel.toggleDefectTypeFilter(type);
    this.emitChange();
  }

  private resetFilters(): void {
    this.searchText = '';
    this.selectedFilterType = FilterType.ALL;
    this.selectedStatusFilters = [];
    this.selectedDefectTypes = [];
    DataTraceabilityModel.resetFilters();
    this.emitChange();
  }

  build() {
    Column({ space: 10 }) {
      Row({ space: 10 }) {
        Search({ value: this.searchText, placeholder: '搜索记录ID / 模型名称' })
          .searchButton('搜索')
          .height(44)
          .layoutWeight(1)
          .onChange((value: string) => {
            this.onSearchChanged(value);
          })
          .onSubmit((value: string) => {
            this.onSearchChanged(value);
          });

        Button(this.showAdvancedFilter ? '收起筛选' : '高级筛选')
          .height(44)
          .fontSize($r('app.integer.body_text_S'))
          .fontWeight(FontWeight.Medium)
          .backgroundColor(this.showAdvancedFilter ? MorandiGreenTheme.brandPrimary : MorandiGreenTheme.surfaceCard)
          .fontColor(this.showAdvancedFilter ? '#FFFFFF' : MorandiGreenTheme.textSecondary)
          .borderRadius(12)
          .onClick(() => {
            this.showAdvancedFilter = !this.showAdvancedFilter;
          });
      }
      .width('100%');

      Scroll() {
        Row({ space: 8 }) {
          ForEach(this.filterTypeLabels, (label: string, index: number) => {
            FilterChip({
              label: label,
              isSelected: this.selectedFilterType === index,
              onChipClick: () => {
                this.onFilterTypeChanged(index);
              }
            });
          }, (label: string, index: number) => index.toString());
        }
        .padding({ left: 2, right: 2, top: 2, bottom: 2 });
      }
      .width('100%')
      .scrollable(ScrollDirection.Horizontal)
      .scrollBar(BarState.Off);

      if (this.showAdvancedFilter) {
        Column({ space: 10 }) {
          Row() {
            Text('状态筛选')
              .fontSize($r('app.integer.subtitle_text_S'))
              .fontWeight(FontWeight.Medium)
              .fontColor(MorandiGreenTheme.textPrimary);

            Blank();

            Text('重置')
              .fontSize($r('app.integer.body_text_S'))
              .fontColor(MorandiGreenTheme.brandPrimaryDeep)
              .onClick(() => {
                this.resetFilters();
              });
          }
          .width('100%');

          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach(this.statusLabels, (label: string, index: number) => {
              StatusFilterChip({
                label: label,
                color: this.statusColors[index],
                isSelected: this.selectedStatusFilters.includes(index),
                onChipClick: () => {
                  this.onStatusToggle(index);
                }
              });
            }, (label: string, index: number) => index.toString());
          }
          .width('100%');

          Text('缺陷类型')
            .fontSize($r('app.integer.subtitle_text_S'))
            .fontWeight(FontWeight.Medium)
            .fontColor(MorandiGreenTheme.textPrimary)
            .width('100%');

          Flex({ wrap: FlexWrap.Wrap }) {
            ForEach([0, 1, 2, 3, 4, 5], (type: number) => {
              FilterChip({
                label: `类型${type}`,
                isSelected: this.selectedDefectTypes.includes(type),
                onChipClick: () => {
                  this.onDefectTypeToggle(type);
                }
              });
            }, (type: number) => type.toString());
          }
          .width('100%');
        }
        .width('100%')
        .padding(12)
        .backgroundColor(MorandiGreenTheme.surfaceCard)
        .borderRadius(14)
        .border({ width: 1, color: MorandiGreenTheme.surfaceCardBorder });
      }
    }
    .width('100%')
    .padding(14)
    .backgroundColor(MorandiGreenTheme.softGlow)
    .borderRadius(18)
    .border({ width: 1, color: MorandiGreenTheme.surfaceCardBorder });
  }
}

@Component
struct FilterChip {
  @Prop label: string = '';
  @Prop isSelected: boolean = false;
  onChipClick?: () => void;

  build() {
    Text(this.label)
      .fontSize($r('app.integer.body_text_S'))
      .fontWeight(this.isSelected ? FontWeight.Medium : FontWeight.Regular)
      .padding({ left: 14, right: 14, top: 8, bottom: 8 })
      .borderRadius(12)
      .backgroundColor(this.isSelected ? MorandiGreenTheme.brandPrimary : MorandiGreenTheme.surfaceCard)
      .fontColor(this.isSelected ? '#FFFFFF' : MorandiGreenTheme.textSecondary)
      .onClick(() => {
        if (this.onChipClick) {
          this.onChipClick();
        }
      });
  }
}

@Component
struct StatusFilterChip {
  @Prop label: string = '';
  @Prop color: string = '';
  @Prop isSelected: boolean = false;
  onChipClick?: () => void;

  build() {
    Row({ space: 6 }) {
      Circle({ width: 8, height: 8 })
        .fill(this.color);

      Text(this.label)
        .fontSize($r('app.integer.body_text_S'))
        .fontWeight(this.isSelected ? FontWeight.Medium : FontWeight.Regular)
        .fontColor(MorandiGreenTheme.textPrimary);
    }
    .padding({ left: 12, right: 12, top: 8, bottom: 8 })
    .borderRadius(12)
    .border({ width: this.isSelected ? 2 : 1, color: this.isSelected ? this.color : MorandiGreenTheme.surfaceCardBorder })
    .backgroundColor(this.isSelected ? `${this.color}1A` : '#FFFFFF')
    .margin({ right: 8, bottom: 8 })
    .onClick(() => {
      if (this.onChipClick) {
        this.onChipClick();
      }
    });
  }
}
