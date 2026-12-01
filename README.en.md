# PixelForge

[![CI](https://github.com/0717lee/pixelforge/actions/workflows/ci.yml/badge.svg)](https://github.com/0717lee/pixelforge/actions/workflows/ci.yml)

[简体中文](README.md) | English · [Mooncakes](https://mooncakes.io/docs/0717lee/pixelforge)

PixelForge is a MoonBit RGBA8 library with filters, geometry, drawing, analysis and codecs, plus a native CLI and browser Playground. The core supports JavaScript, wasm-gc and native; the Playground also provides a linear-memory WebAssembly engine.

**The current version is `0.21.1`.** It keeps the public API unchanged, optimizes point and neighborhood filters, Canny, lazy pipeline copies, flips and adjacent-operation fusion, and documents the Θ(4WH) optimality of horizontal flipping under the independent, fully materialized RGBA output model. `avif_decode(bytes)` and CLI AVIF input conversion continue to use `0717lee/moonav1@0.2.3`, and builds use `moonc 1.0.0-rc1+3c0520448`. Upgrading from `0.21.0` requires no call-site changes; see the [migration guide](docs/MIGRATION.md) and [optimality proof](docs/OPTIMALITY.md). The historical GitHub `v1.0.0` marker corresponds to the earlier `0.10.0` package, not the current version. See [CHANGELOG](CHANGELOG.md) for history.

Development toolchain activation is described in [CONTRIBUTING](CONTRIBUTING.md); CI covers wasm-gc, js and native.

## Quick start

Install the [MoonBit toolchain](https://www.moonbitlang.com/download/), create a project, and add the dependency:

```sh
moon new pixel-demo --user demo_user
cd pixel-demo
moon add 0717lee/pixelforge@0.21.1
```

Set `cmd/main/moon.pkg` to:

```moonbit
import {
  "0717lee/pixelforge",
}

pkgtype(kind: "executable")
```

Replace `cmd/main/main.mbt` with this complete example:

```moonbit
///|
fn main {
  let image = @pixelforge.Image::new(2, 1)
  image.set_pixel(0, 0, b'\xFF', b'\x00', b'\x00', b'\xFF')
  image.set_pixel(1, 0, b'\x00', b'\xFF', b'\x00', b'\xFF')
  let pipeline = @pixelforge.Pipeline::new()
    .append(@pixelforge.Filter::Grayscale)
    .append(@pixelforge.Filter::Brightness(10))
  let processed = image.apply_pipeline(pipeline)
  let png = @pixelforge.png_encode(processed)
  let decoded = match @pixelforge.png_decode(png) {
    Some(value) => value
    None => abort("PNG decoding failed")
  }
  if decoded.data != processed.data {
    abort("PNG round-trip changed pixels")
  }
  println("\{decoded.width}x\{decoded.height} PNG round-trip OK")
}
```

Run `moon run cmd/main`; expected output is `2x1 PNG round-trip OK`. Select another backend with `--target js` or `--target native`; native requires a platform C compiler. The same example lives in [cmd/quickstart](https://github.com/0717lee/pixelforge/blob/main/cmd/quickstart/main.mbt); run `moon run cmd/quickstart` in this repository to exercise the current source.

## Features and API

| Category | Main capabilities |
| --- | --- |
| Filters and tone | Grayscale, invert, brightness, contrast, threshold, sepia, pixelate, median, histogram equalization, posterize, gamma, vignette, saturation, hue, HSL lightness, levels, auto contrast |
| Convolution and edges | Custom `Kernel` / `convolve`, Gaussian/box blur, sharpen, emboss, Laplacian, Sobel, Scharr, Canny, bilateral filtering, unsharp mask |
| Geometry and drawing | Crop, pad, flips, rotation, affine matrices, nearest/bilinear/bicubic resize, lines/rectangles/circles, 5×7 bitmap text, source-over and eight blend modes |
| Analysis and features | RGB/luma histograms and statistics, Otsu/Sauvola/local-mean thresholds, morphology, skeletons, components/region statistics/contours, Harris, HOG, LBP, integral images, distance transform, flood fill |
| Comparison and noise | aHash/dHash/Hamming distance, MSE/PSNR/SSIM, deterministic Gaussian and salt-and-pepper noise, Floyd–Steinberg dithering |
| Composition and traversal | Typed `Filter` / `Pipeline`, in-place `apply_filter_in_place` / `apply_pipeline_in_place`, numeric dispatch, pixel-buffer-sharing `for_each_tile` / `for_each_row` |

Current public signatures are in [pkg.generated.mbti](pkg.generated.mbti); source documentation comments describe parameters. The [mooncakes API documentation](https://mooncakes.io/docs/0717lee/pixelforge) describes the published package.

`Image` stores row-major RGBA bytes and requires `width * height * 4` bytes. `from_bytes` wraps the original buffer, so modifying it also changes the image; use `copy()` for independent ownership. Filters, geometry and `Pipeline::apply` return new images; `Pipeline::apply` copies one working buffer, mutates point/flip buffers and rebinds neighborhood results without copying them back, leaving the source unchanged. `set_pixel`, drawing and text methods mutate images. Hosts that own a reusable buffer can explicitly call `Image::apply_filter_in_place(filter_id, amount)` or `Image::apply_pipeline_in_place(pipeline)`: point operations and flips write directly to the pixels, neighborhood operations use one temporary result, and an empty pipeline leaves the image unchanged. Tiles and rows share their source pixels.

`mse` / `psnr` compare RGBA channels; `luma_mse` / `ssim` use Rec.601 luma and ignore alpha. `ssim` uses one population-statistics window over the whole image; equal-sized empty images return 1. By default, bilinear/bicubic resize interpolates RGBA channels independently without converting to premultiplied alpha.

In the development checkout, `image.thumbnail(320, 240)` uses alpha-weighted bilinear sampling
to fit inside the bounds without cropping or enlarging, returning an independent
buffer. The shorter dimension rounds down to at least one pixel; nonpositive
bounds clamp to one, and empty images retain their dimensions. The CLI equivalent
is `--fit 320x240`: both bounds must be positive integers, and resizing runs
before the filter pipeline.

Thumbnails prevent hidden RGB in fully transparent pixels from tinting visible
colors. For exact dimensions, use
`image.resize_bilinear(320, 240, alpha_weighted=true)`; omitting the option retains
independent RGBA interpolation. Weighted mode returns straight RGBA, makes newly
sampled pixels transparent black when alpha rounds to zero, and preserves all
bytes for same-size resizes. It uses encoded channel values, not linear light.

## Formats and backends

“Core” means JavaScript, wasm-gc and native. The Playground uses browser decoders for still images and MoonAV1 for AVIF animations; their support is separate from the core codecs.

| Format | Core decode | Core encode | Main boundaries |
| --- | --- | --- | --- |
| PNG | Yes | Yes | Non-interlaced, 8-bit grayscale/grayscale-alpha/palette/RGB/RGBA; tRNS; CRC-32/Adler-32 checks; RGBA8 output |
| GIF | Yes | Yes | LZW, interlacing, transparency; single-frame encoding, at most 256 palette entries, alpha < 128 becomes transparent; exceeding limits aborts |
| QOI | Yes | Yes | Lossless RGBA round trips |
| BMP | Yes | Yes | Uncompressed 24/32-bit; 24-bit output drops alpha |
| JPEG | Yes | Yes | Baseline JPEG through `mizchi/image`; lossy, drops alpha; `jpeg_encode(image, quality)` |
| WebP | Lossless VP8L | Lossless VP8L | Predictor, cross-color, subtract-green and color-indexing transforms; no lossy VP8 decoding |
| TIFF | Subset | No | Classic: chunky 8-bit grayscale/RGB/RGBA, strips or tiles, uncompressed/PackBits/LZW/Deflate, Predictor=2; BigTIFF: one strip, uncompressed/PackBits/LZW, offsets and values within supported Int bounds |
| AVIF | MoonAV1 RGBA8 still-image and animation decode | JS host adapter | `avif_decode` / `avif_decode_animation` support js/wasm-gc/native within MoonAV1 0.2.3's decoding limits; encoding accepts opaque images only and requires Canvas AVIF encoding in browsers; the dependency uses local `ffmpeg` in Node.js; native/wasm-gc encoding aborts |

`detect_image_format()` recognizes signatures; `image_metadata()` reads supported dimensions. Neither proves that complete pixel data is decodable. TIFF/BigTIFF detection supports both byte orders. AVIF metadata follows the primary item's associated `ispe`; track-only sequences without primary-item dimensions are unsupported.

`gif_decode_all()` returns frame images, offsets, delays, transparency indices and disposal metadata; callers handle playback and compositing. `gif_decode()` returns the first frame. `avif_decode()` returns an owned RGBA8 buffer for the primary AVIF image, including MoonAV1's still-image, alpha and grid paths. Invalid, unsupported or resource-limited inputs return `None`. `avif_decode_animation(bytes)` returns an `AvifAnimation` whose frames own RGBA8 pixels and expose index, timestamp, duration and timescale. Use `frame_at(index)` for frame-number selection or `frame_at_timestamp(timestamp)` for looping media-time selection; `avif_decode_animation_frame(bytes, timestamp)` is the single-frame convenience entry point. Timestamp selection rejects nonpositive frame durations, total-duration overflow and frame-end overflow. MoonAV1 synchronizes color and auxiliary alpha tracks.

Operators use `moonbitlang/core`; AVIF decoding uses `0717lee/moonav1`; JPEG decode/encode, WebP encoding and AVIF encoding use `mizchi/image`; the native CLI uses `moonbitlang/x/fs`. Dependency versions and attribution are in [moon.mod](moon.mod) and [THIRD_PARTY_NOTICES](THIRD_PARTY_NOTICES.md).

## Errors, sizes and parameters

The development checkout validates codec dimensions, offsets and container
structure, and bounds PNG/TIFF output during decompression. Drawing clips work
to the canvas with wide coordinate arithmetic; mosaic, histogram and distance
operations use wide intermediates for large images. Invalid kernels abort;
nonfinite or noninvertible affine matrices return `None` from `invert` and abort
when passed to `Image::affine`. Workers report unavailable WASM explicitly.

- Pixel decoders return `Image?` (multi-frame GIF returns an optional frame array). Malformed input or unsupported variants return `None`, which callers must handle.
- `Image::new` / `from_bytes` abort for negative dimensions, more than 100,000,000 pixels, or a mismatched buffer length. `abort` is a panic that terminates the current execution, not a recoverable decoding error handled by `catch`. Out-of-bounds pixel access and mismatched comparison/compositing sizes also abort.
- Either dimension may be zero. All three resizers clamp target dimensions to at least 1; an empty source produces a transparent image at that size. Follow each operator's own contract for other operations.
- Encoders may abort on format restrictions. Check format support, sizes, GIF palettes and AVIF alpha first. Hosts should limit upload bytes and pixels according to their memory budget.
- `Pipeline` and numeric dispatch share defaults: threshold ≤ 0 means 128; pixel block < 2 means 8; posterize levels < 2 means 4; gamma ≤ 0 means 2.2; vignette ≤ 0 means 0.5; Canny high threshold ≤ 0 means 100. Use direct `threshold(0)` / `vignette(0.0)` for explicit zero values. The numeric id table is in [dispatch.mbt](dispatch.mbt).

## Browser Playground and performance

From the repository root, with Node.js 22 or newer:

```sh
node serve.mjs
```

Open [localhost:8123](http://localhost:8123). Upload, drag/drop or paste images; edit parameterized pipelines; undo/redo; switch JS/WASM or Worker mode; download PNG. Both JS main-thread and Worker pipelines call `apply_pipeline_in_place` once and reuse their owned pixel buffers; single-filter `apply_filter` still returns a new buffer. GIF preview retains animation while processing edits the loaded frame. AVIF animations are decoded by MoonAV1 and support looping playback, pause, previous/next frame and a timeline slider; the selected frame can enter the processing pipeline. Still AVIF and WebP continue to use browser decoding.

Uploads are limited to 20 MiB, 16,000,000 pixels and an 8192-pixel side. Previews scale to a 1024-pixel longest edge; downloads use that resolution. Use the library or CLI for original-resolution processing.

Main-thread and Worker processing share [WasmPipeline](web/wasm-pipeline.js): equal buffer lengths reuse one allocation; length changes replace the instance so old memory can be collected. `process_in_place` reuses the caller's buffer for point operations and flips, while neighborhood operations allocate one temporary result. Hosts using low-level `alloc` must also manage instance lifetimes instead of allocating indefinitely on every render.

Relative speed depends on input, filters, host and copying costs. The page comparison uses the current preview and pipeline, warms each engine once, then averages ten runs. It includes pixel copies and computation, but excludes decoding, painting and Worker messaging. Run the reproducible Node.js benchmark with:

```sh
node scripts/benchmark.mjs
```

It compares the legacy copy-on-write JS pipeline, ordinary `Pipeline::apply`, the explicit in-place JS pipeline and WASM across point-only and neighborhood-heavy workloads, reporting Node/OS/CPU, fixed input and operations, warmup/sample counts, median/p95 and WASM memory after checking pixel equality. On 2026-12-01, the local fixed 512x512 medians were 101.33, 54.72, 47.05 and 74.16 ms for point-only, and 205.00, 196.89, 215.79 and 131.41 ms for neighborhood-heavy. The first round measured about 1.8x point-only and 1.3x neighborhood-chain speedups against the legacy copy-on-write loop, including pipeline ownership benefits. The second round used identical APIs: point-only was effectively neutral at 512/1024; at 2048 the ordinary pipeline measured 0.928x while explicit in-place measured 1.049x. Neighborhood chains improved about 1.3-1.5x for ordinary pipelines and 1.7-1.9x for explicit in-place pipelines, all with byte-identical output. The third round measured 1.59-1.65x for ordinary point-only pipelines, 1.65-1.70x for explicit in-place point-only pipelines, 2.45-2.72x for ordinary neighborhood pipelines and 2.14-2.58x for explicit in-place neighborhood pipelines against the preserved second-round tree, still with byte-identical output. The fourth round writes public flips directly into the output buffer for 1.59-2.53x and fuses adjacent Invert -> Brightness operations for 1.17-1.19x. Results do not describe browser performance or imply a universal speed ratio.

## CLI

```sh
moon run --target native cmd/cli -- --help
moon run --target native cmd/cli -- info --input input.tiff
moon run --target native cmd/cli -- convert --from png --to qoi --pipeline grayscale,contrast:1.2 --input input.png --output output.qoi
```

`info` reads only metadata for AVIF; `convert` accepts AVIF input and applies filters before encoding PNG, QOI or other supported outputs. AVIF output remains unsupported. Example: `moon run --target native cmd/cli -- convert --from avif --to png --pipeline grayscale --input input.avif --output output.png`. See the [CLI guide](https://github.com/0717lee/pixelforge/blob/main/cmd/cli/README.md) for formats, pipelines, exit behavior and file replacement. CLI examples are excluded from the mooncakes library package; use a repository checkout.

## Development and contributions

See [CONTRIBUTING](CONTRIBUTING.md) for the toolchain, checks, conventions and generated Web artifacts. The [release guide](docs/RELEASING.md) covers version, package documentation and GitHub Release synchronization.

Directory entry points: core code and tests at the root; examples in `cmd/`; Playground in `web/`; linear-memory bindings in `wasmcore/`; build, documentation, CLI and benchmark scripts in `scripts/`.

Include the version, backend and minimal reproduction in issues. Follow [SECURITY](SECURITY.md) for private reports and [CODE_OF_CONDUCT](CODE_OF_CONDUCT.md) for participation.

## License

[Apache-2.0](LICENSE); attribution is in [THIRD_PARTY_NOTICES](THIRD_PARTY_NOTICES.md).
