import { DetectionRecord } from '../util/DetectionRecord';
import DetectionRecordStorage from '../util/DetectionRecordStorage';
import LazyDataSource from '../util/LazyDataSource';

export enum RecordStatus {
  NORMAL = 0,
  ABNORMAL = 1,
  REVIEWED = 2,
  RESOLVED = 3
}

export enum FilterType {
  ALL = 0,
  TODAY = 1,
  WEEK = 2,
  MONTH = 3,
  CUSTOM = 4
}

export class DataTraceabilityModel {
  private static instance: DataTraceabilityModel;
  allRecords: DetectionRecord[] = [];
  filteredRecords: DetectionRecord[] = [];
  searchKeyword: string = '';
  currentFilterType: FilterType = FilterType.ALL;
  customStartTime: number = 0;
  customEndTime: number = 0;
  selectedStatus: RecordStatus[] = [];
  selectedDefectTypes: number[] = [];

  private constructor() {
  }

  public static getInstance(): DataTraceabilityModel {
    if (!DataTraceabilityModel.instance) {
      DataTraceabilityModel.instance = new DataTraceabilityModel();
    }
    return DataTraceabilityModel.instance;
  }

  async loadAllRecords(): Promise<void> {
    this.allRecords = await DetectionRecordStorage.loadAllRecords();
    this.applyFilters();
  }

  setSearchKeyword(keyword: string): void {
    this.searchKeyword = keyword;
    this.applyFilters();
  }

  setFilterType(filterType: FilterType): void {
    this.currentFilterType = filterType;
    this.applyFilters();
  }

  setCustomTimeRange(start: number, end: number): void {
    this.customStartTime = start;
    this.customEndTime = end;
    this.currentFilterType = FilterType.CUSTOM;
    this.applyFilters();
  }

  toggleStatusFilter(status: RecordStatus): void {
    const index: number = this.selectedStatus.indexOf(status);
    if (index > -1) {
      this.selectedStatus.splice(index, 1);
    } else {
      this.selectedStatus.push(status);
    }
    this.applyFilters();
  }

  toggleDefectTypeFilter(defectType: number): void {
    const index: number = this.selectedDefectTypes.indexOf(defectType);
    if (index > -1) {
      this.selectedDefectTypes.splice(index, 1);
    } else {
      this.selectedDefectTypes.push(defectType);
    }
    this.applyFilters();
  }

  resetFilters(): void {
    this.searchKeyword = '';
    this.currentFilterType = FilterType.ALL;
    this.selectedStatus = [];
    this.selectedDefectTypes = [];
    this.applyFilters();
  }

  private getTimeRangeForFilter(): [number, number] {
    const now: number = Date.now();
    const todayStart: number = this.getTodayStart();
    const weekStart: number = this.getWeekStart();
    const monthStart: number = this.getMonthStart();

    switch (this.currentFilterType) {
      case FilterType.TODAY:
        return [todayStart, now];
      case FilterType.WEEK:
        return [weekStart, now];
      case FilterType.MONTH:
        return [monthStart, now];
      case FilterType.CUSTOM:
        return [this.customStartTime, this.customEndTime];
      default:
        return [0, now];
    }
  }

  private getTodayStart(): number {
    const date: Date = new Date();
    date.setHours(0, 0, 0, 0);
    return date.getTime();
  }

  private getWeekStart(): number {
    const date: Date = new Date();
    const day: number = date.getDay();
    const diff: number = date.getDate() - day + (day === 0 ? -6 : 1);
    date.setDate(diff);
    date.setHours(0, 0, 0, 0);
    return date.getTime();
  }

  private getMonthStart(): number {
    const date: Date = new Date();
    date.setDate(1);
    date.setHours(0, 0, 0, 0);
    return date.getTime();
  }

  private getRecordStatus(record: DetectionRecord): RecordStatus {
    if (record.hasDefects) {
      const hasHighConfidence: boolean = record.detectionResults.some(r => r.conf > 0.8);
      return hasHighConfidence ? RecordStatus.ABNORMAL : RecordStatus.REVIEWED;
    }
    return RecordStatus.NORMAL;
  }

  private matchSearchKeyword(record: DetectionRecord): boolean {
    if (!this.searchKeyword) {
      return true;
    }
    const keyword: string = this.searchKeyword.toLowerCase();
    const idMatch: boolean = record.id.toLowerCase().includes(keyword);
    const modelMatch: boolean = record.detectionParams.modelName.toLowerCase().includes(keyword);
    return idMatch || modelMatch;
  }

  private matchStatus(record: DetectionRecord): boolean {
    if (this.selectedStatus.length === 0) {
      return true;
    }
    const status: RecordStatus = this.getRecordStatus(record);
    return this.selectedStatus.includes(status);
  }

  private matchDefectType(record: DetectionRecord): boolean {
    if (this.selectedDefectTypes.length === 0) {
      return true;
    }
    return record.detectionResults.some(r => this.selectedDefectTypes.includes(r.class));
  }
  private matchTimeRange(record: DetectionRecord): boolean {
    const timeRange: number[] = this.getTimeRangeForFilter();
    const start: number = timeRange[0];
    const end: number = timeRange[1];
    return record.timestamp >= start && record.timestamp <= end;
  }

  private applyFilters(): void {
    this.filteredRecords = [];
    for (let i = 0; i < this.allRecords.length; i++) {
      const record: DetectionRecord = this.allRecords[i];
      if (this.matchTimeRange(record) &&
          this.matchSearchKeyword(record) &&
          this.matchStatus(record) &&
          this.matchDefectType(record)) {
        this.filteredRecords.push(record);
      }
    }
  }

  getStatistics(): TraceabilityStatistics {
    const stats: TraceabilityStatistics = new TraceabilityStatistics();
    stats.totalRecords = this.allRecords.length;
    stats.filteredRecords = this.filteredRecords.length;
    stats.normalCount = 0;
    stats.abnormalCount = 0;
    stats.reviewedCount = 0;
    stats.resolvedCount = 0;

    for (let i = 0; i < this.filteredRecords.length; i++) {
      const record: DetectionRecord = this.filteredRecords[i];
      const status: RecordStatus = this.getRecordStatus(record);
      switch (status) {
        case RecordStatus.NORMAL:
          stats.normalCount++;
          break;
        case RecordStatus.ABNORMAL:
          stats.abnormalCount++;
          break;
        case RecordStatus.REVIEWED:
          stats.reviewedCount++;
          break;
        case RecordStatus.RESOLVED:
          stats.resolvedCount++;
          break;
      }
      stats.totalDefects += record.defectCount;
    }

    return stats;
  }
}

export class TraceabilityStatistics {
  totalRecords: number = 0;
  filteredRecords: number = 0;
  normalCount: number = 0;
  abnormalCount: number = 0;
  reviewedCount: number = 0;
  resolvedCount: number = 0;
  totalDefects: number = 0;

  constructor() {
  }
}

export class TraceabilityListItem {
  record: DetectionRecord;
  status: RecordStatus;
  displayTime: string;

  constructor(record: DetectionRecord, status: RecordStatus, displayTime: string) {
    this.record = record;
    this.status = status;
    this.displayTime = displayTime;
  }

  getStatusText(): string {
    switch (this.status) {
      case RecordStatus.NORMAL:
        return '正常';
      case RecordStatus.ABNORMAL:
        return '异常';
      case RecordStatus.REVIEWED:
        return '待审核';
      case RecordStatus.RESOLVED:
        return '已解决';
      default:
        return '未知';
    }
  }

  getStatusColor(): ResourceColor {
    switch (this.status) {
      case RecordStatus.NORMAL:
        return '#00C853';
      case RecordStatus.ABNORMAL:
        return '#FF1744';
      case RecordStatus.REVIEWED:
        return '#FF9800';
      case RecordStatus.RESOLVED:
        return '#2196F3';
      default:
        return '#757575';
    }
  }
}

export default DataTraceabilityModel.getInstance();
