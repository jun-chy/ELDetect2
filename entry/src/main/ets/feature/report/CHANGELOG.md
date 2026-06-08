# Report 模块重构更新日志

## 2026-04-18
- 新增 `feature/report` 模块化目录（`pages/components/services/types/utils`）
- 重写数据拉取链路：统一通过 `ReportDataService` + `request/authGuard/errorMap`
- 新增数据清洗与聚合：核心概览统计、缺陷严重度/状态/责任人下钻
- 新增空数据与异常容错提示，修复无数据时页面空白问题
- 新增导出能力：PDF/Excel（带时间戳命名）
- 新增 mock 脚本：支持开发环境与 CI 无外部依赖运行
- 新增 API 文档与测试支撑文件
