# Releasing PixelForge

This checkout documents **0.21.1**. Its source package, CLI, installation
instructions and GitHub release use the same version. It keeps the public API
unchanged and optimizes filters, pipelines, flips and adjacent operations; do not
overwrite old tags or reuse published package versions.

## Prepare the release

1. Complete the checks in [CONTRIBUTING](../CONTRIBUTING.md), including the
   runnable bilingual quickstart, native CLI file tests and bounded WASM memory.
2. Review [CHANGELOG](../CHANGELOG.md), [migration notes](MIGRATION.md), the public
   interface diff and [third-party notices](../THIRD_PARTY_NOTICES.md).
3. Before publication, align the module, CLI, both README version paragraphs and
   install commands with the release version. Update migration instructions and
   date the changelog entry. Keep historical release entries intact.
4. Run `node scripts/check-docs.mjs` again and inspect `moon package --list`
   before creating the distributable package. CLI examples, local build output,
   screenshots, personal documents and local reference trees are excluded by
   `.moonignore`. Git's local/global ignore rules do not define package contents.
5. Review the final diff and use the maintainer's authorization for committing,
   pushing, package publication and the GitHub tag/release. CI and verification
   scripts perform validation only; they do not publish anything.

## Publish and verify

Publish the approved commit with `moon publish`, and create GitHub tag/release
`v0.21.1` from the same commit. Use the release description below. After the
registry updates, verify its version label, README, generated API and a fresh
`moon add 0717lee/pixelforge@0.21.1` quickstart. Confirm the GitHub release points
to the approved commit and its CI is green. Update the release status in the
handoff with the registry and release links.

Historical `0.18.0` and `0.19.0` documentation describes those packages and
should remain available. Publishing a new version updates the latest package
documentation; editing `main` alone does not change the registry's published
README.

## 0.21.1 release description

Title: **0.21.1 — faster filters and pipelines**

This release keeps the public API and output bytes unchanged while optimizing
point filters, median and neighborhood kernels, Sobel/Scharr, Canny, lazy
ordinary pipelines, explicit in-place pipelines, direct-buffer flips and adjacent
`Invert -> Brightness` fusion. Same-API alternating A/B measured 1.59-1.65x for
ordinary point-only pipelines, 2.45-2.72x for ordinary neighborhood pipelines and
1.59-2.53x for direct flips on the named workloads.

It also documents the asymptotic lower bound for public horizontal flipping and
adds empty, single-pixel, source-preservation and non-aliasing regression tests.
See [OPTIMALITY](OPTIMALITY.md) for the exact output model and limits of the proof.

## Historical 0.21.0 release description

Title: **0.21.0 — owned pipelines and AVIF animation**

Ordinary `Pipeline::apply` now copies the source once, mutates point-operation
and flip buffers, and rebinds neighborhood results directly without copying them
back. Explicit `apply_filter_in_place` and `apply_pipeline_in_place` remain
pointer-stable for caller-owned buffers. Empty, point-only, neighborhood-heavy
and mixed pipelines stay byte-identical to the previous copy-on-write output.

This release also adds MoonAV1-backed `avif_decode_animation`,
`AvifAnimation` frame/timing APIs, looping timestamp selection and a single-frame
convenience decoder. The Playground gains AVIF animation playback, pause,
previous/next frame and timeline controls while still-image AVIF and WebP use
browser decoding.

The reproducible benchmark now compares legacy copy-on-write filters, ordinary
`Pipeline::apply`, explicit in-place filters and WASM across point-only and
neighborhood-heavy workloads after checking pixel equality.

## Historical 0.19.0 release description

Title: **0.19.0 — WASM memory, resize and BigTIFF fixes**

PixelForge now reuses its WebAssembly pixel buffer across renders and replaces
the instance when the buffer size changes. Main-thread and Worker pipelines
share the same lifecycle, with repeated-render memory and pixel regressions.

Nearest-neighbor resizing uses overflow-safe sample arithmetic, and all three
resizers return transparent output for empty sources. BigTIFF identification,
metadata and native CLI conversion now reach the existing decoder subset in
both byte orders.

This release removes the old AV1/AVIF parser and pixel-decoding APIs. AVIF
signature detection, supported primary-image metadata, browser-native loading
and the JS encoding adapter remain. See the migration guide before upgrading.

Both READMEs now contain a runnable example, format/backend matrix, explicit
error and ownership contracts, and reproducible benchmark instructions. CI
checks documentation examples, native file conversion and WASM memory behavior.
