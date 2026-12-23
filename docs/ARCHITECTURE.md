# BragiMint 架构与演进说明

## 目录分层与新代码约束

- `lib/core/`：通用基础抽象（无业务依赖）
  - `result.dart`：`sealed class Result<T, E>`（`Ok` / `Err`）
  - `command.dart`：轻量化 `Command0<T, E>` / `Command1<T, E, A>` 异步命令状态机与防重入封装
- `lib/constants/`：按职责拆分（通过 `lib/constants.dart` 统一导出，保持向后兼容）
  - `app_enums.dart`：全部领域枚举
  - `app_error_code.dart`：强类型错误分类枚举 `AppErrorCode`
- `lib/models/configs/`：配置领域视图对象（`UiConfig`、`NamingConfig`、`MetadataConfig`、`TranscodeConfig`、`LyricsConfig`），由 `AppConfigs` 统一持有并附带 `schemaVersion` 与 `migrateJson` 迁移管线
- `lib/services/`：I/O、锁、跨工作台事件、解析与外部服务编排
  - `track_id.dart`：`extension type const TrackId(String value)` 与 `TrackIdRegistry`
  - `file_lock_manager.dart`：按规范化路径字典序加锁的无死锁并发锁管理器
  - `workspace_event.dart`：强类型 `sealed class WorkspaceEvent`
  - `shared_workspace_preferences.dart`：跨工作台共享偏好
  - `file_task_coordinator.dart`：组合上述模块并同时保留 `FileTaskListener` 回调与 `Stream<WorkspaceEvent>` 事件流
- `lib/providers/`：薄状态入口与命令转发；三个 Provider 均已保护异步释放后通知（`AudioProvider` / `LyricsProvider` 使用 `_safeNotifyListeners()`，`TranscodeProvider` 覆写 `notifyListeners()`），`_finishBusy()` 目前位于 `LyricsProvider`；后续拆分 Provider 时再逐步接入 `Command0` / `Command1` 与 `Result<T, E>`
- `lib/widgets/` / `lib/screens/`：纯 UI 层；**新代码约束**：新增弹窗/页面按区块拆分，单个 `State` 类超过约 400 行即评估拆分，新增业务编排优先落到 `services/`

## 现成包替换自研实现评估结论

> 准入条件：维护活跃、许可证兼容、行为与现有测试完全等价且不显著增加体积或平台限制。

| 领域 | 候选包 | 结论 | 依据 |
| --- | --- | --- | --- |
| 元数据物理读写 | `dart_taglib` | **暂缓替换** | 当前为 `0.1.x` 且要求 Dart `>=3.11`，项目约束为 `sdk: ^3.10.8`（见 `pubspec.yaml`）；待上游成熟并满足 SDK/Windows 体积约束后再复评 |
| 封面 JPEG 压缩 | `image` | **保留原生实现** | 纯 Dart 编解码与现有 Windows GDI+ / FFmpeg 回退路径在速度、质量参数和产物体积上存在差异，且增加包体积 |
| 重试策略 | `retry` | **保留自研** | 项目 `lib/services/retry_policy.dart` 需要配合 `SourceHttpException` 等领域异常分类与退避/超时语义，保留自研更轻且无额外依赖 |
| 歌词解析/解密/匹配/艺人拆分 | 无通用替代 | **保留自研** | 属项目核心领域格式与算法 |
