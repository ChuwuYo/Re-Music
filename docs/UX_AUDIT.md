# BragiMint 全量使用体验审计与待修复清单

> 审计视角：以桌面端真实用户操作路径为主（UI 视觉、焦点/交互反馈、跨页一致性、文案准确度与重大功能/数据预期缺陷），不深挖无关紧要的底层代码风格。  
> 审计基线：分支 `feat/lyrics`（`5c53d8a`）  
> **当前状态（`v0.2.7`）**：高优先级（一）、中优先级（二）及架构演进 Phase A / Phase B 已全部修复并合入 `feat/lyrics`；仅剩按需保留的 Phase C（轻量单源可配置项）。

---

## 一、高优先级（明显影响使用预期 / 丢失修改 / 功能陷阱）

### 1. 通用弹窗与反馈

- [x] **弹窗内 Toast（SnackBar）被弹窗遮罩压在底层**
  - **位置**：`lib/widgets/common/bragimint_snack_bar.dart:18-35`；调用点见 `lyrics_editor_dialog.dart`、`lyrics_search_dialog.dart`、`metadata_edit_dialog.dart`
  - **现象**：在弹窗未关闭时触发提示（如「下载文件」成功、时间偏移非法/已应用、保存失败报错、元数据保存失败），Toast 会绘制在 `Dialog` 暗色遮罩层下面，变暗/被遮挡且无法点击关闭按钮。
  - **方向**：将 `BragiMintSnackBar.showFloating` 改为通过 `Overlay.of(context, rootOverlay: true)` 管理浮层，确保弹窗打开期间提示始终在最上层且可交互。

### 2. 歌词编辑与搜索

- [x] **时间偏移输入框聚焦后出现两个 `ms`（`时间偏移 (ms)ms`）**
  - **位置**：`lib/widgets/lyrics/lyrics_editor_dialog.dart:577-580`、`lib/l10n/app_zh.arb:394`、`lib/l10n/app_en.arb:394`
  - **现象**：`hintText` 已包含 `(ms)`，同时设置了 `suffixText: 'ms'`，点击聚焦且为空时拼成 `时间偏移 (ms)ms` / `Offset (ms)ms`。
  - **方向**：移除 `lyricsEditorOffsetLabel` 中的 `(ms)`，只保留 `suffixText: 'ms'`。

- [x] **本地歌词编辑器：切换「外挂文件」编辑保存时仍按全局保存目标写入，且导出格式可能错位**
  - **位置**：`lib/widgets/lyrics/lyrics_editor_dialog.dart:383-386, 520-543`、`lib/providers/lyrics_provider.dart:792-811`
  - **现象**：
    1. 全局默认保存方式为「内嵌标签」时，用户在编辑器里切到「外挂文件」修改并点保存，实际会覆盖内嵌标签而外挂文件不变。
    2. 编辑器顶部的导出格式选择器未传入 `saveRawLyricsToItem`，保存时的扩展名/格式推导可能与当前选择不一致。
  - **方向**：明确并统一保存策略（按当前编辑来源回写，或保持跟随全局目标但在保存按钮旁清楚显示目标去向），同时把编辑器当前格式显式透传给保存逻辑。

- [x] **歌词编辑器 / 手动搜词关闭时丢弃未保存修改且无提示**
  - **位置**：`lib/widgets/lyrics/lyrics_editor_dialog.dart:475-480, 681-685`、`lib/widgets/lyrics/lyrics_search_dialog.dart:300-305, 458-462`
  - **现象**：编辑歌词、导入文件、调完时间轴后，误点遮罩空白处、按 `Esc` 或点击 `×` 会直接关闭并丢失全部未保存修改。
  - **方向**：记录脏状态（相对初始加载文本/关键词），存在未保存修改时统一拦截关闭并弹出「放弃修改 / 继续编辑」确认框。

- [x] **歌词自定义外挂路径：切换后不重扫列表，且保存方式选「内嵌」时隐藏但暗中生效**
  - **位置**：`lib/providers/lyrics_provider.dart:158-164`、`lib/widgets/settings/lyrics_settings.dart:35-41`、`lib/widgets/lyrics/lyrics_control_panel.dart:256-305`
  - **现象**：
    1. 更改或重置外挂目录后，当前列表已加载曲目的「外挂 / 无歌词」状态不会自动刷新，与提示文案「保存与扫描目录」不符。
    2. 保存方式设为「内嵌」时设置页与控制面板隐藏了该目录，但本地扫描、外挂转内嵌、本地编辑器仍会继续读取此前设过的自定义目录，用户无从查看或清除。
  - **方向**：变更 `sidecarDirectory` 后自动刷新已加载列表的本地状态；设置页常驻显示外挂目录设置，控制面板在「非内嵌」或「已设置自定义目录」时显示路径条。

### 3. 元数据编辑

- [x] **「注释 / Comment」字段不落盘，重启应用后丢失**
  - **位置**：`lib/widgets/metadata/metadata_edit_dialog.dart:108-122`、`lib/providers/audio_provider.dart:288-291, 322-340, 371`
  - **现象**：界面将「注释」作为普通可编辑标签展示，保存成功也无任何提示，但实际仅保存在内存中未写入音频标签，重启后还原。
  - **方向**：在底层支持物理写入前，明确标识其限制或暂不以普通持久化字段呈现，避免误导用户以为已写入文件。

- [x] **元数据输入框输入到第 26 个字符时突然失焦**
  - **位置**：`lib/widgets/metadata/overflow_text_field.dart:90-94, 145-153`
  - **现象**：输入较长歌名、歌手、专辑或注释时，字数从 25 变为 26 的瞬间键盘焦点丢失、光标消失。
  - **方向**：保持组件树结构稳定（始终保留外层 `Tooltip`，仅动态切换 `message: currentText.length > 25 ? currentText : ''`），避免 `TextFormField` 卸载重建。

- [x] **元数据弹窗「应用」无成功反馈，且保存期间仍可强关弹窗**
  - **位置**：`lib/widgets/metadata/metadata_edit_dialog.dart:126-138, 190-194, 249-268`
  - **现象**：点击「应用」后按钮短暂置灰再恢复，没有任何成功提示；保存进行中右上角 `×` 未禁用、缺少 `PopScope` 拦截 `Esc`，表单也未锁定。
  - **方向**：保存成功时给出轻量提示；提交期间禁用关闭按钮与输入并加 `PopScope(canPop: !_isSubmitting)`。

### 4. 首页（重命名）

- [x] **自定义命名模板允许 Windows 非法字符与 `/`、`\`，预览与重命名结果不一致**
  - **位置**：`lib/services/metadata_service.dart:538-575`、`lib/providers/audio_provider.dart:509`、`lib/widgets/home/rename_control_panel.dart:42-47`
  - **现象**：输入 `{artist}/{title}` 预览正常，点开始后 `/` 前部分被 `p.basename` 静默截断；输入 `{track}: {title}` 预览正常，点开始全部报错失败。
  - **方向**：在 `formatNewFileName` 中对替换完成后的最终文件名统一执行 `AppConstants.invalidFilenameChars` 清洗（或给出非法字符校验提示），保证预览与实际磁盘文件名严格一致。

- [x] **重命名/扫描期间未锁定操作控件，且 `AudioProvider` 缺少 `try/finally` 状态兜底**
  - **位置**：`lib/widgets/home/rename_control_panel.dart:83-144`、`lib/widgets/home/file_list_item.dart:44-57`、`lib/providers/audio_provider.dart:406-436, 481-547`
  - **现象**：扫描或批量重命名期间仍可添加文件、修改命名模板、打开元数据弹窗；若中途出现未捕获 I/O 异常，底部进度面板会永久卡死在 `正在处理... X%`。
  - **方向**：为 `addFiles` / `renameAll` 补齐重入保护与 `try/finally { _isProcessing = false; }`；处理中禁用导入按钮、模板选择器、编辑标签与清空列表。

- [x] **侧边栏「清空列表」在设置页会误清首页列表，且不拦进行中的首页/转码任务**
  - **位置**：`lib/widgets/common/left_sidebar.dart:216-243`、`lib/providers/audio_provider.dart:476-479`
  - **现象**：在设置页点击「清空列表」会静默清空首页列表；首页处理中点击会清空正在遍历的 `_files`；转码进行中按钮仍呈可点击态。
  - **方向**：`AppPage.settings` 下禁用清空列表；`canClear` 增加 `!audioProvider.isProcessing` 与 `!transcodeProvider.isBusy`，并在 `AudioProvider.clearFiles()` 内加保护。

- [x] **首页空状态文案承诺“拖入文件”，但实际未实现拖放**
  - **位置**：`lib/widgets/home/list_states.dart:16`、`lib/l10n/app_zh.arb:33`、`lib/l10n/app_en.arb:33`
  - **现象**：空页面写着「拖入文件或点击添加」，实际从资源管理器拖入文件显示禁止光标。
  - **方向**：二选一——修改文案与转码/歌词页对齐，或接入桌面端拖放能力。

- [x] **首页导入不去重、失败项在筛选下消失且被锁死「编辑标签」**
  - **位置**：`lib/providers/audio_provider.dart:24-43, 397-403, 411-428`、`lib/widgets/home/file_list_item.dart:44-57, 76-81`
  - **现象**：
    1. 追加模式下重复添加相同文件会产生重复行，批量重命名后第二行报假错误。
    2. 开启「仅显示需要重命名」时，重命名失败的项会立刻从列表中消失。
    3. 重命名或标签写入失败后卡片的「编辑标签」按钮变灰，无法修正后重试，且标签写入失败误显示为「读取失败」。
  - **方向**：导入时按路径去重（Windows 不区分大小写）；失败项在「需重命名」筛选下保留可见；只要元数据已读取且未在处理中即允许继续编辑标签；区分读取失败与写入失败文案。

### 5. 音频转码

- [x] **`NumberSettingField` 不按回车静默丢改动，且 MP3 码率应改为下拉选择**
  - **位置**：`lib/widgets/common/number_setting_field.dart:33-53, 77`、`lib/widgets/transcode/transcode_control_panel.dart:317-329, 358-370`、`lib/providers/transcode_provider.dart:166-174`
  - **现象**：
    1. 修改并发数或 MP3 码率后若未按回车直接点「开始转码」，框内显示新数字但实际仍按旧值执行。
    2. MP3 码率实际仅接受 `[128, 192, 256, 320]`，但界面做成自由输入框，输入 `160` 等常见值只提示模糊的“请输入有效数值”。
  - **方向**：将 MP3 码率改为 `AppDropdownMenu<int>`；为 `NumberSettingField` 增加 `FocusNode` 失焦自动提交/校验与 `didUpdateWidget` 值同步。

- [x] **转码批量完成不报告失败数、失败项无法重试、长时间任务无法取消**
  - **位置**：`lib/widgets/transcode/transcode_bottom_panel.dart:13-56`、`lib/providers/transcode_provider.dart:283-322`、`lib/models/transcode_item.dart:34-35`、`lib/services/transcode_task_queue.dart:58-97`
  - **现象**：任务失败时完成提示仅显示成功数（如“已处理 0 个文件”）；失败卡片不能直接再次点击开始重试；批量转码耗时长却缺少取消按钮。
  - **方向**：返回成功/失败汇总并在 Toast 展示；允许 `error` 项在可转码时重试；为任务队列增加取消信号与 FFmpeg 子进程终止清理，接入 `FloatingProgressPanel(onCancel: ...)`。

---

## 二、中优先级（交互顺手度、视觉细节与跨页一致性）

### 1. 通用组件与布局细节

- [x] **`AppDropdownMenu` 与 `NumberSettingField` 水平 `contentPadding` 为 0**
  - **位置**：`lib/widgets/common/app_dropdown_menu.dart:36, 46-49`、`lib/widgets/common/number_setting_field.dart:72-78`
  - **现象**：无前导图标的下拉框及数字输入框文字与 `kbps` 紧贴左右边缘；`AppDropdownMenu` 每次切换用 `ValueKey(initialSelection)` 重建会打断键盘焦点，且转发外部 `key` 存在冲突风险。
  - **方向**：补回水平内边距（如 `horizontal: 12.0`），优化重建 key 策略。

- [x] **`FloatingProgressPanel` 取消按钮未右对齐**
  - **位置**：`lib/widgets/common/floating_progress_panel.dart:29-65`
  - **现象**：顶部 `Row` 为 `MainAxisSize.min`，取消 `×` 按钮悬在进度条中间而非右上角。
  - **方向**：头部改为 `MainAxisSize.max` + `Expanded` 文本，并给面板合理最小宽度。

- [x] **侧边栏收起态缺 Tooltip、展开动画闪烁溢出、窄窗强制收起时误改用户偏好**
  - **位置**：`lib/widgets/common/left_sidebar.dart:39-95, 296-333, 374-410`
  - **现象**：收起时所有导航与底部图标无悬停提示；展开首帧偶发水平 RenderFlex 溢出；窗口宽度 `< 1000px` 强制收起时点击顶部按钮展不开，却会持久化写入 `sidebarExpanded = false`。
  - **方向**：为所有收起态 `IconButton` 补充 `tooltip: label`；优化展开宽度过渡裁剪；`forcedCollapsed` 时禁用点击切换避免覆盖偏好。

- [x] **标题栏窗口按钮缺少悬停 Tooltip（及关闭按钮标准红色悬停态）**
  - **位置**：`lib/widgets/common/title_bar.dart:129-153`

- [x] **窄窗下 `BragiMintSnackBar` 与右下角悬浮按钮重叠，且居中未扣除侧边栏宽度**
  - **位置**：`lib/widgets/common/bragimint_snack_bar.dart:16, 56, 87`、`lib/widgets/common/list_state.dart:138-142`

- [x] **`SmartMenuAnchor` 宽度估算偏小且忽略系统字体缩放**
  - **位置**：`lib/widgets/common/smart_menu_anchor.dart:76-83, 150-177`、`lib/constants.dart:480`
  - **现象**：长菜单项或系统缩放 >100% 时菜单文字容易折行。
  - **方向**：传入 `MediaQuery.textScalerOf(context)` 并适当放宽 `menuPaddingAndIconSpace` / `maximumSize`。

- [x] **空状态在最小窗口高度（760px）下禁止滚动导致裁切/重叠**
  - **位置**：`lib/widgets/common/list_state.dart:123-143`
  - **方向**：移除空状态下的 `NeverScrollableScrollPhysics()`，并为空状态底部留出悬浮面板安全间距。

### 2. 跨页操作一致性与异常体验

- [x] **单曲移除操作三页不统一**
  - **位置**：`lib/widgets/home/file_list_item.dart`、`lib/widgets/transcode/transcode_item_card.dart`
  - **现象**：仅歌词页支持每张卡片右上角/尾部移除单曲，首页重命名和转码页误导入文件后只能清空全列表重选。

- [x] **「添加方式（追加 / 替换）」设置作用域混乱**
  - **位置**：`lib/widgets/settings/rename_settings.dart:21, 35-91`、`lib/widgets/lyrics/lyrics_control_panel.dart:32, 45`、`lib/widgets/transcode/transcode_control_panel.dart:31, 42`
  - **现象**：该选项位于「重命名设置」下，但实际同时影响歌词页，转码页又完全忽略它。
  - **方向**：统一三页行为并将其归类到通用/导入区域，或明确仅作用于重命名页。

- [x] **底层英文异常与完整命令行直接暴露到 UI，扫描受限目录崩溃无反馈**
  - **位置**：`lib/services/file_service.dart:72-84`、`lib/providers/transcode_provider.dart:331`、`lib/services/transcode_task_queue.dart:109-373`、`lib/providers/lyrics_provider.dart:333, 555, 1045`、`lib/providers/audio_provider.dart:400, 462`
  - **现象**：
    1. 权限不足、断网、解析失败时，中文界面直接弹出 `PathAccessException`、`SocketException` 甚至完整 `ffprobe.exe`/`ffmpeg.exe` 参数串。
    2. 扫描包含无权限子目录（如 `System Volume Information`）会抛异常中断；扫描空目录无任何反馈，且首页替换模式下会静默清空现有列表。
  - **方向**：目录遍历跳过无权限子项；空扫描给出提示且不误清列表；增加统一的本地化错误映射函数（详细堆栈保留在日志中）。

- [x] **歌词批量匹配与手动搜索边界体验**
  - **位置**：`lib/widgets/lyrics/lyrics_bottom_panel.dart:67-73`、`lib/providers/lyrics_provider.dart:395, 579-591`、`lib/widgets/lyrics/lyrics_search_dialog.dart:121-129`
  - **现象**：
    1. 开启筛选后点击「开始匹配」仍会处理被筛选隐藏的全部曲目，界面无说明。
    2. 手动搜词清空关键词后点击搜索，会静默回退按原曲标签搜索，显得与输入不符。

- [x] **转码卡片与首页卡片路径/文件名展示细节**
  - **位置**：`lib/widgets/transcode/transcode_item_card.dart:47-94`、`lib/widgets/transcode/transcode_control_panel.dart:269-281`、`lib/widgets/home/file_list_item.dart:28-32, 150-166`
  - **现象**：
    1. 转码页已跳过任务仍显示误导性的输出目录；文件名列与状态胶囊间距为 0；长路径无截断与悬浮 Tooltip；已删除的输出目录未前置校验。
    2. 首页长文件名/预览名截断后无悬浮 Tooltip，且 `RichText` 未跟随系统字体缩放（应改为 `Text.rich`）。
    3. 转码完成后切换目标格式不会重新评估已完成项（需清空重导）；`probing` 状态缺加载动画。

- [x] **首页模板预设切换短暂闪应用本地化文案 & 编辑元数据后未重新排序**
  - **位置**：`lib/widgets/home/rename_control_panel.dart:32-47, 138-143`、`lib/providers/audio_provider.dart:395-396, 538-542`

### 3. 设置页体验与文案一致性

- [x] **设置页导航与控件顺手度**
  - **位置**：`lib/screens/settings_page.dart:70-87, 138-145, 276`、`lib/widgets/settings/theme_color_selector.dart:60-61, 256-270`、`lib/widgets/settings/lyrics_settings.dart:333-352, 424-512`
  - **现象**：
    1. 顶部 `CategoryTabBar` 会随内容滚走，滚动歌词设置后切换分类要滚回顶部。
    2. 外观设置里找不到语言切换（仅存在于侧边栏左下角）。
    3. 色相数字输入框聚焦时拖动彩虹滑块，输入框数字停在旧值直到松手。
    4. 歌词轨道「原文」锁定项看着可点、且视觉强调反而高于已选中的译文/罗马音；在线源关闭后瞬间跳到底部且缺少优先级序号提示。
    5. 主题模式与文件添加方式的 `SelectableCard` 选中态未传 `isActive: isSelected`，视觉权重弱于其他设置卡片。

- [x] **文案过期与术语统一**
  - **位置**：`lib/l10n/app_zh.arb`、`lib/l10n/app_en.arb`、`lib/widgets/settings/rename_settings.dart:415`
  - **现象**：
    1. `lyricsSaveTargetHelp` 与 `lyricsEmptySubtitle` 仍写“同目录”，未体现新增的自定义外挂目录。
    2. `rename_settings.dart` 的最大艺术家预览硬编码英文 `Artist A / Artist B / Artist C`，在中文界面拼出中英混杂预览。
    3. 艺术家分隔符多选/晋升规则说明不够直白；部分界面混用「目录 / 文件夹」「艺术家 / 歌手」「歌名 / 标题」。

---

## 三、歌词源可维护性架构评估与演进规划

### 1. 现状评估

- **已有优势**：
  - **单源高度隔离**：所有在线源仅实现极简抽象接口 `LyricsSource`（`id`、`search`、`fetchLyrics`、`close`，见 `lib/services/lyrics/lyrics_source.dart`），每个源独立一个 170–390 行文件，修复单个源的 API 字段、请求头或解密逻辑不会影响其他源。
  - **聚合与容错解耦**：并发拉取、单源异常隔离、评分排序、逐字优先与模糊回退统一收口在 `LyricsRepository` 与 `LyricsMatcher`，各源不重复实现调度逻辑，且均支持注入 `http.Client` 做单测。

- **长期维护的 3 个痛点（基线状态与当前进展）**：
  1. **源失效完全静默**（*已通过 Phase B 解决*）：基线版 `LyricsRepository.searchAll` 将单源网络/接口异常直接吞成空列表 `[]`，现已保留单源最近诊断状态并在设置页提供「检测可用性」。
  2. **增删新源需改动多处分散 `switch`**（*已通过 Phase A 解决*）：基线版在 7–8 处手写映射，现已收口到 `LyricSourceRegistry`（并以此模式落地了酷我歌词源及 `MetadataSourceRegistry`）。
  3. **接口配置全硬编码**（*保留于 Phase C 按需演进*）：第三方非官方 API 域名、UA、镜像地址写死在客户端中，后续仅在高频变动时按需开放轻量配置。

### 2. 务实演进计划（避免过度设计）

- [x] **Phase A：收口源注册表（降低增删源维护成本）**
  - 引入统一的 `LyricSourceDescriptor` / `LyricSourceRegistry`，集中声明源 ID、默认优先级、能力标记、构造工厂与显示名映射，减少跨文件零散 `switch`。
  - 同时作为首个通过新注册表统一接入的新增数据源，一并落地 **酷我音乐源（Kuwo，免登录检索 + `LRCX` 逐字/行级歌词解密）**。

- [x] **Phase B：增加单源诊断与健康检测（解决“挂了不知道”）**
  - 在 `LyricsRepository` 中保留各源最近一次请求的状态摘要（成功 / HTTP 状态码 / 超时 / 解析失败与耗时）。
  - 在设置页「在线歌词源」提供轻量 **「检测可用性」** 按钮或状态指示，源失效时可一键定位具体源与原因。

- [ ] **Phase C（按需，暂不提前引入）：轻量可配置项**
  - 仅在某源高频变更（如 AMLL 镜像站地址、特定源自定义 Header/Cookie）时，为该源开放有限的可配置字段，不盲目引入沉重的外部脚本插件系统。
