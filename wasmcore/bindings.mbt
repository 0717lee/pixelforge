///|
/// Genuine-WebAssembly binding, compiled with the linear-memory `wasm` backend.
///
/// `alloc` returns a pixel buffer whose i32 address points straight at the data
/// inside the module's exported linear `memory` (verified: zero header offset),
/// so the JS host creates a `Uint8Array` view and bulk-copies canvas pixels in
/// with no per-element FFI. `process` runs a filter and returns the address of
/// a fresh result buffer, while `process_in_place` mutates the caller-owned
/// allocation for pointer-stable multi-operation pipelines.
#export_name("alloc")
pub fn alloc(len : Int) -> FixedArray[Byte] {
  FixedArray::make(len, b'\x00')
}

///|
/// Applies filter `filter_id` (see `@pixelforge.Image::apply_filter_id`) to the
/// `width` x `height` RGBA buffer at `buf` and returns the result buffer.
#export_name("process")
pub fn process(
  buf : FixedArray[Byte],
  width : Int,
  height : Int,
  filter_id : Int,
  amount : Double,
) -> FixedArray[Byte] {
  @pixelforge.Image::from_bytes(width, height, buf).apply_filter_id(
    filter_id, amount,
  ).data
}

///|
/// Applies one filter directly to `buf` and returns that exact array.
///
/// Point operations and flips reuse the caller's linear-memory pixels without
/// allocating a full-image result. Neighborhood operations allocate one
/// temporary MoonBit result and copy it back, preserving pointer stability for
/// the host buffer across the whole pipeline.
#export_name("process_in_place")
pub fn process_in_place(
  buf : FixedArray[Byte],
  width : Int,
  height : Int,
  filter_id : Int,
  amount : Double,
) -> FixedArray[Byte] {
  @pixelforge.Image::from_bytes(width, height, buf).apply_filter_in_place(
    filter_id, amount,
  ).data
}
