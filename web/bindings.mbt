///|
/// Browser-facing binding for the MoonBit **js** backend. A `FixedArray[Byte]`
/// compiles to a JS `Uint8Array`, so a canvas `ImageData.data` buffer crosses
/// into MoonBit with zero copies. Filters are selected by integer id — see
/// `@pixelforge.Image::apply_filter_id` for the id table.
#export_name("apply_filter")
pub fn apply_filter(
  data : FixedArray[Byte],
  width : Int,
  height : Int,
  filter_id : Int,
  amount : Double,
) -> FixedArray[Byte] {
  @pixelforge.Image::from_bytes(width, height, data).apply_filter_id(
    filter_id, amount,
  ).data
}

///|
fn pipeline_filter(filter_id : Int, amount : Double) -> @pixelforge.Filter? {
  match filter_id {
    0 => Some(@pixelforge.Filter::Grayscale)
    1 => Some(@pixelforge.Filter::Invert)
    2 => Some(@pixelforge.Filter::Brightness(amount.to_int()))
    3 => Some(@pixelforge.Filter::Contrast(amount))
    4 => Some(@pixelforge.Filter::Blur)
    5 => Some(@pixelforge.Filter::Sharpen)
    6 => Some(@pixelforge.Filter::Emboss)
    7 => Some(@pixelforge.Filter::Edges)
    8 => Some(@pixelforge.Filter::Sobel)
    9 => Some(@pixelforge.Filter::Sepia)
    10 => Some(@pixelforge.Filter::Threshold(amount.to_int()))
    11 => Some(@pixelforge.Filter::Pixelate(amount.to_int()))
    12 => Some(@pixelforge.Filter::Median)
    13 => Some(@pixelforge.Filter::HistogramEqualize)
    14 => Some(@pixelforge.Filter::FlipHorizontal)
    15 => Some(@pixelforge.Filter::FlipVertical)
    16 => Some(@pixelforge.Filter::Posterize(amount.to_int()))
    17 => Some(@pixelforge.Filter::Gamma(amount))
    18 => Some(@pixelforge.Filter::Vignette(amount))
    19 => Some(@pixelforge.Filter::Scharr)
    20 => Some(@pixelforge.Filter::Canny(amount.to_int()))
    21 => Some(@pixelforge.Filter::Otsu)
    22 => Some(@pixelforge.Filter::DitherMono)
    _ => None
  }
}

///|
/// Applies a typed filter pipeline through the ordinary copy-on-write
/// `Pipeline::apply` path and returns a new buffer. This is primarily useful
/// for benchmarks that compare the single-copy pipeline with legacy
/// copy-on-write filters and the explicit in-place binding.
#export_name("apply_pipeline")
pub fn apply_pipeline(
  data : FixedArray[Byte],
  width : Int,
  height : Int,
  filter_ids : FixedArray[Int],
  amounts : FixedArray[Double],
) -> FixedArray[Byte] {
  if filter_ids.length() != amounts.length() {
    abort("apply_pipeline: filter_ids and amounts must have equal length")
  }
  let mut pipeline = @pixelforge.Pipeline::new()
  for i in 0..<filter_ids.length() {
    let filter = match pipeline_filter(filter_ids[i], amounts[i]) {
      Some(value) => value
      None => abort("apply_pipeline: unknown filter id \{filter_ids[i]}")
    }
    pipeline = pipeline.append(filter)
  }
  @pixelforge.Image::from_bytes(width, height, data).apply_pipeline(pipeline).data
}

///|
/// Applies a complete numeric filter pipeline directly to `data` and returns
/// the same buffer. `filter_ids` and `amounts` are parallel arrays; their
/// lengths must match. Point operations and flips mutate the caller buffer;
/// neighborhood operations rebind owned scratch and copy back once. Unknown
/// ids remain identities. The single-filter `apply_filter` API remains
/// copy-on-write for callers that need an unchanged source buffer.
#export_name("apply_pipeline_in_place")
pub fn apply_pipeline_in_place(
  data : FixedArray[Byte],
  width : Int,
  height : Int,
  filter_ids : FixedArray[Int],
  amounts : FixedArray[Double],
) -> FixedArray[Byte] {
  if filter_ids.length() != amounts.length() {
    abort(
      "apply_pipeline_in_place: filter_ids and amounts must have equal length",
    )
  }
  let mut pipeline = @pixelforge.Pipeline::new()
  for i in 0..<filter_ids.length() {
    let filter = pipeline_filter(filter_ids[i], amounts[i])
    if filter is Some(value) {
      pipeline = pipeline.append(value)
    }
  }
  @pixelforge.Image::from_bytes(width, height, data).apply_pipeline_in_place(
    pipeline,
  ).data
}

///|
/// Encodes an RGBA buffer as a PNG file using the library's own pure-MoonBit
/// encoder (`@pixelforge.png_encode`), so the playground's download button
/// exercises the codec instead of `canvas.toBlob`. Returns the file bytes as
/// a `Uint8Array`.
#export_name("encode_png")
pub fn encode_png(
  data : FixedArray[Byte],
  width : Int,
  height : Int,
) -> FixedArray[Byte] {
  let bytes = @pixelforge.png_encode(
    @pixelforge.Image::from_bytes(width, height, data),
  )
  let out = FixedArray::make(bytes.length(), b'\x00')
  for i in 0..<bytes.length() {
    out[i] = bytes[i]
  }
  out
}

///|
/// 256-bin luma histogram of an RGBA buffer, for the playground's live
/// histogram panel. Returns a `FixedArray[Int]` (a plain JS array of 256
/// numbers on the js backend).
#export_name("luma_histogram")
pub fn luma_histogram(
  data : FixedArray[Byte],
  width : Int,
  height : Int,
) -> FixedArray[Int] {
  @pixelforge.Image::from_bytes(width, height, data).histogram_luma()
}

///|
fn animation_frame_info(
  frame : @pixelforge.AvifAnimationFrame,
) -> FixedArray[Int] {
  FixedArray::makei(6, fn(i) {
    match i {
      0 => frame.index
      1 => frame.timestamp
      2 => frame.duration
      3 => frame.timescale
      4 => frame.image.width
      5 => frame.image.height
      _ => 0
    }
  })
}

///|
/// Decodes an AVIF animation once and returns an owned handle for the
/// Playground. Static or invalid input returns None.
#export_name("avif_animation_decode")
pub fn avif_animation_decode(
  data : FixedArray[Byte],
) -> @pixelforge.AvifAnimation? {
  let bytes : Array[Byte] = []
  for byte in data {
    bytes.push(byte)
  }
  @pixelforge.avif_decode_animation(bytes)
}

///|
#export_name("avif_animation_frame_count")
pub fn avif_animation_frame_count(
  animation : @pixelforge.AvifAnimation,
) -> Int {
  animation.frame_count()
}

///|
/// Returns [index, timestamp, duration, timescale, width, height].
#export_name("avif_animation_frame_info")
pub fn avif_animation_frame_info(
  animation : @pixelforge.AvifAnimation,
  index : Int,
) -> FixedArray[Int]? {
  animation.frame_at(index).map(animation_frame_info)
}

///|
/// Returns the same metadata shape for a looping media timestamp.
#export_name("avif_animation_frame_at_timestamp")
pub fn avif_animation_frame_at_timestamp(
  animation : @pixelforge.AvifAnimation,
  timestamp : Int,
) -> FixedArray[Int]? {
  animation.frame_at_timestamp(timestamp).map(animation_frame_info)
}

///|
/// Returns the selected frame's owned RGBA8 pixels. The buffer remains valid
/// for the lifetime of the animation handle and must be treated as read-only.
#export_name("avif_animation_frame_rgba")
pub fn avif_animation_frame_rgba(
  animation : @pixelforge.AvifAnimation,
  index : Int,
) -> FixedArray[Byte]? {
  animation.frame_at(index).map(frame => frame.image.data)
}
