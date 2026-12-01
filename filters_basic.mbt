///|
/// Applies a per-pixel transform to the R, G, B channels while leaving alpha
/// untouched, clamping every result back into `[0, 255]`. This is the shared
/// engine behind the point filters below, so each concrete filter only has to
/// express its channel math.
pub fn Image::map_rgb(
  self : Image,
  transform : (Int, Int, Int) -> (Int, Int, Int),
) -> Image {
  self.copy().map_rgb_in_place(transform)
}

///|
/// Applies `transform` directly to the owned pixel buffer and returns `self`.
/// Alpha is never written. Callers that need copy-on-write semantics should
/// use `map_rgb` or `apply_filter_in_place` on a copy.
fn Image::map_rgb_in_place(
  self : Image,
  transform : (Int, Int, Int) -> (Int, Int, Int),
) -> Image {
  let n = self.pixel_count()
  for p in 0..<n {
    let base = p * 4
    let r = self.data[base].to_int()
    let g = self.data[base + 1].to_int()
    let b = self.data[base + 2].to_int()
    let (nr, ng, nb) = transform(r, g, b)
    self.data[base] = clamp_byte(nr)
    self.data[base + 1] = clamp_byte(ng)
    self.data[base + 2] = clamp_byte(nb)
  }
  self
}

///|
/// Converts the image to grayscale using the Rec. 601 luma weights
/// (0.299, 0.587, 0.114). The weights are scaled by 1000 so the whole
/// computation stays in integer arithmetic and is bit-for-bit reproducible.
pub fn Image::grayscale(self : Image) -> Image {
  self.copy().grayscale_in_place()
}

///|
fn Image::grayscale_in_place(self : Image) -> Image {
  for p in 0..<self.pixel_count() {
    let base = p * 4
    let r = self.data[base].to_int()
    let g = self.data[base + 1].to_int()
    let b = self.data[base + 2].to_int()
    let y = (299 * r + 587 * g + 114 * b) / 1000
    self.data[base] = y.to_byte()
    self.data[base + 1] = y.to_byte()
    self.data[base + 2] = y.to_byte()
  }
  self
}

///|
/// Produces the photographic negative by flipping each channel around 255.
pub fn Image::invert(self : Image) -> Image {
  self.copy().invert_in_place()
}

///|
fn Image::invert_in_place(self : Image) -> Image {
  for p in 0..<self.pixel_count() {
    let base = p * 4
    self.data[base] = (255 - self.data[base].to_int()).to_byte()
    self.data[base + 1] = (255 - self.data[base + 1].to_int()).to_byte()
    self.data[base + 2] = (255 - self.data[base + 2].to_int()).to_byte()
  }
  self
}

///|
/// Applies invert followed by brightness in one pass. Inversion is exact and
/// brightness clamps after adding, so the intermediate byte round-trip is
/// preserved without writing and rereading the pixel buffer.
fn Image::invert_brightness_in_place(self : Image, delta : Int) -> Image {
  for p in 0..<self.pixel_count() {
    let base = p * 4
    self.data[base] = clamp_byte(255 - self.data[base].to_int() + delta)
    self.data[base + 1] = clamp_byte(255 - self.data[base + 1].to_int() + delta)
    self.data[base + 2] = clamp_byte(255 - self.data[base + 2].to_int() + delta)
  }
  self
}

///|
/// Shifts every channel by `delta` (negative darkens, positive brightens).
/// Out-of-range results saturate at 0 and 255.
pub fn Image::brightness(self : Image, delta : Int) -> Image {
  self.copy().brightness_in_place(delta)
}

///|
fn Image::brightness_in_place(self : Image, delta : Int) -> Image {
  for p in 0..<self.pixel_count() {
    let base = p * 4
    self.data[base] = clamp_byte(self.data[base].to_int() + delta)
    self.data[base + 1] = clamp_byte(self.data[base + 1].to_int() + delta)
    self.data[base + 2] = clamp_byte(self.data[base + 2].to_int() + delta)
  }
  self
}

///|
/// Scales contrast around the 128 mid-gray point. `factor > 1.0` boosts
/// contrast, `0.0 < factor < 1.0` flattens it, and `1.0` is a no-op.
pub fn Image::contrast(self : Image, factor : Double) -> Image {
  self.copy().contrast_in_place(factor)
}

///|
fn Image::contrast_in_place(self : Image, factor : Double) -> Image {
  for p in 0..<self.pixel_count() {
    let base = p * 4
    let r = self.data[base].to_int()
    let g = self.data[base + 1].to_int()
    let b = self.data[base + 2].to_int()
    self.data[base] = clamp_byte(
      ((r.to_double() - 128.0) * factor + 128.0).to_int(),
    )
    self.data[base + 1] = clamp_byte(
      ((g.to_double() - 128.0) * factor + 128.0).to_int(),
    )
    self.data[base + 2] = clamp_byte(
      ((b.to_double() - 128.0) * factor + 128.0).to_int(),
    )
  }
  self
}
