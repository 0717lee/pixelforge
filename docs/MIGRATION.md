# Migration notes

## 0.21.0 → 0.21.1

### 简体中文

`0.21.1` 只包含性能优化、测试和文档更新，公开 API 与输出字节不变，调用方无需修改。
点运算、邻域滤镜、Canny、普通/原地管线、翻转和相邻 `Invert -> Brightness` 融合均保持原有语义。
新增[水平翻转最优性证明](OPTIMALITY.md)：在独立、完整物化 RGBA 输出模型下，时间与空间复杂度均为 Θ(4WH)。

### English

`0.21.1` contains performance, test and documentation updates only. Public APIs
and output bytes are unchanged, so call sites need no modifications. Point and
neighborhood filters, Canny, ordinary/in-place pipelines, flips and adjacent
`Invert -> Brightness` fusion retain their existing semantics. The new
[horizontal-flip optimality proof](OPTIMALITY.md) establishes Θ(4WH) time and
space under the independent, fully materialized RGBA output model.

## 0.20.5 → 0.21.0

### 简体中文

普通 `Pipeline::apply` 仍返回新图像并保持源图不变，但现在只复制一次工作缓冲，
点运算和翻转原地执行，邻域滤镜直接 rebind 到新 `Image` 且不回拷；空管线、点运算、
邻域重负载和混合管线的输出与旧实现逐字节一致，调用方无需修改。

新增显式原地接口 `Pipeline::apply_in_place`、`Image::apply_filter_in_place` 和
`Image::apply_pipeline_in_place`。它们会修改 `Image::from_bytes` 所包装的调用方缓冲；
需要保留源数据时请先 `copy()`，或继续使用普通 `Pipeline::apply`。点运算和翻转直接
写回，邻域运算使用一次临时结果。

新增 MoonAV1 AVIF 动画接口 `avif_decode_animation`、`AvifAnimation` 的帧数、帧号/时间戳
选帧与总时长 API，以及单帧便捷入口 `avif_decode_animation_frame`。`avif_decode(bytes)`
继续返回主图 RGBA8；无效、不支持或超过资源限制的输入返回 `None`。时间戳选帧拒绝非正
帧时长、总时长溢出和帧终点溢出。Web `apply_pipeline` 导出普通管线路径供基准对照，
Playground 继续使用 `apply_pipeline_in_place`。

### English

Ordinary `Pipeline::apply` still returns a new image and leaves the source
unchanged, but now copies one working buffer, mutates point/flip buffers and
rebinds neighborhood results directly to a new `Image` without copying them
back. Empty, point-only, neighborhood-heavy and mixed pipelines remain
byte-identical to the old implementation; call sites do not need to change.

The new explicit in-place APIs `Pipeline::apply_in_place`,
`Image::apply_filter_in_place` and `Image::apply_pipeline_in_place` mutate the
caller-owned buffer wrapped by `Image::from_bytes`. Call `copy()` first or keep
using ordinary `Pipeline::apply` when the source must be preserved. Point
operations and flips write directly; neighborhood operations use one temporary
result.

MoonAV1 adds `avif_decode_animation`, `AvifAnimation` frame-count, frame/time
selection and duration APIs, plus the `avif_decode_animation_frame` convenience
entry point. `avif_decode(bytes)` still returns the primary image as RGBA8;
invalid, unsupported or resource-limited input returns `None`. Timestamp selection
rejects nonpositive frame durations, total-duration overflow and frame-end
overflow. The Web `apply_pipeline` export exposes the ordinary pipeline path for
benchmarks; the Playground continues to use `apply_pipeline_in_place`.

## 0.18.0 → 0.19.0

本文保留已发布的 0.19.0 迁移记录，供从旧版本升级时参考。This section preserves
the published 0.19.0 migration notes for older upgrades.

## 简体中文

使用 `moon add 0717lee/pixelforge@0.19.0` 显式升级依赖。`0.18.0` 保留原有包内容和历史文档；GitHub 的历史 `v1.0.0` 与本次版本号无关。

### 移除的接口

已发布 `0.18.0` 中的 `av1_decode`、`av1_frame_info`、`av1_msac_read_first`、`av1_sequence_info`、`avif_container_parse`，以及 `Av1FrameInfo`、`Av1SequenceInfo`、`AvifContainer` 不再导出。之后开发快照中增加的 AV1 状态、AVIF 像素/网格/动画接口也不保留。

| 原用途 | 0.19.0 接入方式 |
| --- | --- |
| 判断 AVIF 格式 | `detect_image_format(bytes)`，匹配 `Some(Avif)` |
| 读取支持的主图尺寸 | `image_metadata(bytes)`，显式处理 `None`；不读取完整容器或 AV1 状态 |
| 浏览器显示与编辑 AVIF | 由浏览器原生解码，再把 Canvas RGBA 缓冲交给 `Image::from_bytes`；浏览器不支持时报告失败 |
| native AVIF 像素转换 | 本库不再提供；由宿主选择并接入独立解码器，然后传入 RGBA8 |
| AVIF 编码 | 保留 `avif_encode` 的 JS 宿主适配；不透明图像及编码环境要求见 README 格式表 |

图像处理、PNG/GIF/QOI/BMP、JPEG 适配、WebP Lossless 与 TIFF 的公开签名保持不变。新版本修复最近邻缩放整数溢出；三种缩放对合法空图输出目标尺寸的透明像素。目标边长小于 1 时仍钳制为 1。BigTIFF 探测、metadata 和 native CLI 与已有解码子集贯通。

自定义 WASM 宿主应复用输入缓冲区；输入长度改变时更换实例以释放旧分配。仓库的 `web/wasm-pipeline.js` 同时供主线程和 Worker 使用。升级源码时一并重建 Web 产物。

## English

Upgrade explicitly with `moon add 0717lee/pixelforge@0.19.0`. The `0.18.0` package and its historical documentation remain available. The historical GitHub `v1.0.0` marker is unrelated to this version.

### Removed APIs

The published `0.18.0` APIs `av1_decode`, `av1_frame_info`, `av1_msac_read_first`, `av1_sequence_info`, `avif_container_parse`, and the types `Av1FrameInfo`, `Av1SequenceInfo`, `AvifContainer` are no longer exported. AV1 state and AVIF pixel/grid/animation APIs from later development snapshots are also removed.

| Previous use | Integration in 0.19.0 |
| --- | --- |
| Identify AVIF | Match `Some(Avif)` from `detect_image_format(bytes)` |
| Read supported primary-image dimensions | Call `image_metadata(bytes)` and handle `None`; this does not parse the full container or AV1 state |
| Display/edit AVIF in a browser | Decode through the browser, then wrap Canvas RGBA bytes with `Image::from_bytes`; report unsupported-browser failures |
| Convert AVIF pixels on native | Choose and integrate an independent host decoder, then supply RGBA8 to PixelForge |
| Encode AVIF | `avif_encode` remains a JS host adapter; see the README format table for opaque-image and encoder requirements |

Public signatures for image processing, PNG/GIF/QOI/BMP, JPEG adapters, WebP Lossless and TIFF are unchanged. Nearest resize no longer overflows its sample-position arithmetic. All three resizers produce transparent pixels at the requested size for valid empty sources; target dimensions below 1 still clamp to 1. BigTIFF detection, metadata and native CLI now reach the existing decoder subset.

Custom WASM hosts should reuse their input buffer and replace the instance when its length changes. The repository's `web/wasm-pipeline.js` is shared by the main thread and Worker. Rebuild Web artifacts when updating source.
