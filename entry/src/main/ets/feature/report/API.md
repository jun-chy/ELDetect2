# Report 模块 API 文档

## 1. 服务入口
- `ReportDataService.loadDashboard(options)`
  - **说明**：加载核心概览与缺陷分析统一视图数据。
  - **参数**：`options.allowMock`（布尔值，允许无数据时启用 mock）
  - **返回**：`ServiceResult<ReportDashboardViewModel>`

- `ReportDataService.exportPdf(vm)`
  - **说明**：导出 PDF 报告文件。
  - **返回**：`ServiceResult<string>`（文件路径）

- `ReportDataService.exportExcel(vm)`
  - **说明**：导出 Excel 报告文件。
  - **返回**：`ServiceResult<string>`（文件路径）

## 2. 权限与错误处理
- 权限守卫：`services/authGuard.ts`
- 请求封装：`services/request.ts`
- 错误码映射：`services/errorMap.ts`

## 3. 核心数据结构
- `ReportDashboardViewModel`
  - `overview.cards`：核心概览卡片列表
  - `defect.severity/status/owner`：缺陷分析下钻维度
  - `defect.rows`：缺陷明细表格

## 4. 容错策略
- 检测记录为空时返回错误码 `1001` 与友好提示
- 服务异常时返回错误码 `500` 与兜底空视图数据
- 当 `allowMock=true` 且无生产数据时自动使用 mock 脚本数据
