///|
/// Smaller of two integers, kept local so the block/window filters stay
/// dependency-free.
fn imin(a : Int, b : Int) -> Int {
  if a < b {
    a
  } else {
    b
  }
}

///|
/// Sepia tone: the classic warm photographic look, using the widely used
/// Microsoft sepia coefficients scaled by 1000 for exact integer math.
pub fn Image::sepia(self : Image) -> Image {
  self.copy().sepia_in_place()
}

///|
fn Image::sepia_in_place(self : Image) -> Image {
  for p in 0..<self.pixel_count() {
    let base = p * 4
    let r = self.data[base].to_int()
    let g = self.data[base + 1].to_int()
    let b = self.data[base + 2].to_int()
    self.data[base] = clamp_byte((393 * r + 769 * g + 189 * b) / 1000)
    self.data[base + 1] = clamp_byte((349 * r + 686 * g + 168 * b) / 1000)
    self.data[base + 2] = clamp_byte((272 * r + 534 * g + 131 * b) / 1000)
  }
  self
}

///|
/// Binary threshold: pixels whose luma is at least `level` become white, the
/// rest black. Useful for masks and high-contrast stylization.
pub fn Image::threshold(self : Image, level : Int) -> Image {
  self.copy().threshold_in_place(level)
}

///|
fn Image::threshold_in_place(self : Image, level : Int) -> Image {
  for p in 0..<self.pixel_count() {
    let base = p * 4
    let r = self.data[base].to_int()
    let g = self.data[base + 1].to_int()
    let b = self.data[base + 2].to_int()
    let y = (299 * r + 587 * g + 114 * b) / 1000
    let v = if y >= level { 255 } else { 0 }
    self.data[base] = v.to_byte()
    self.data[base + 1] = v.to_byte()
    self.data[base + 2] = v.to_byte()
  }
  self
}

///|
/// Pixelate (mosaic): replaces each `block` x `block` tile with its average
/// color. Edge tiles are clipped to the image bounds.
pub fn Image::pixelate(self : Image, block : Int) -> Image {
  let size = if block < 1 { 1 } else { block }
  let out = Image::new(self.width, self.height)
  let blocks_y = if self.height == 0 { 0 } else { (self.height - 1) / size + 1 }
  let blocks_x = if self.width == 0 { 0 } else { (self.width - 1) / size + 1 }
  for byi in 0..<blocks_y {
    for bxi in 0..<blocks_x {
      let y0 = byi * size
      let x0 = bxi * size
      let y1 = y0 + imin(size, self.height - y0)
      let x1 = x0 + imin(size, self.width - x0)
      let mut sr = 0L
      let mut sg = 0L
      let mut sb = 0L
      let mut count = 0
      for y in y0..<y1 {
        for x in x0..<x1 {
          let base = (y * self.width + x) * 4
          sr = sr + self.data[base].to_int().to_int64()
          sg = sg + self.data[base + 1].to_int().to_int64()
          sb = sb + self.data[base + 2].to_int().to_int64()
          count = count + 1
        }
      }
      let ar = clamp_byte((sr / count.to_int64()).to_int())
      let ag = clamp_byte((sg / count.to_int64()).to_int())
      let ab = clamp_byte((sb / count.to_int64()).to_int())
      for y in y0..<y1 {
        for x in x0..<x1 {
          let base = (y * self.width + x) * 4
          out.data[base] = ar
          out.data[base + 1] = ag
          out.data[base + 2] = ab
          out.data[base + 3] = self.data[base + 3]
        }
      }
    }
  }
  out
}

///|
/// Median of nine integers through a 19-comparator sorting network. The
/// middle element is fully sorted, so duplicate values need no special case.
fn median9_locals(
  v0 : Int,
  v1 : Int,
  v2 : Int,
  v3 : Int,
  v4 : Int,
  v5 : Int,
  v6 : Int,
  v7 : Int,
  v8 : Int,
) -> Int {
  let mut v0 = v0
  let mut v1 = v1
  let mut v2 = v2
  let mut v3 = v3
  let mut v4 = v4
  let mut v5 = v5
  let mut v6 = v6
  let mut v7 = v7
  let mut v8 = v8
  if v0 > v1 {
    let tmp = v0
    v0 = v1
    v1 = tmp
  }
  if v3 > v4 {
    let tmp = v3
    v3 = v4
    v4 = tmp
  }
  if v6 > v7 {
    let tmp = v6
    v6 = v7
    v7 = tmp
  }
  if v1 > v2 {
    let tmp = v1
    v1 = v2
    v2 = tmp
  }
  if v4 > v5 {
    let tmp = v4
    v4 = v5
    v5 = tmp
  }
  if v7 > v8 {
    let tmp = v7
    v7 = v8
    v8 = tmp
  }
  if v0 > v1 {
    let tmp = v0
    v0 = v1
    v1 = tmp
  }
  if v3 > v4 {
    let tmp = v3
    v3 = v4
    v4 = tmp
  }
  if v6 > v7 {
    let tmp = v6
    v6 = v7
    v7 = tmp
  }
  if v0 > v3 {
    let tmp = v0
    v0 = v3
    v3 = tmp
  }
  if v5 > v8 {
    let tmp = v5
    v5 = v8
    v8 = tmp
  }
  if v4 > v7 {
    let tmp = v4
    v4 = v7
    v7 = tmp
  }
  if v3 > v6 {
    let tmp = v3
    v3 = v6
    v6 = tmp
  }
  if v1 > v4 {
    let tmp = v1
    v1 = v4
    v4 = tmp
  }
  if v2 > v5 {
    let tmp = v2
    v2 = v5
    v5 = tmp
  }
  if v4 > v7 {
    let tmp = v4
    v4 = v7
    v7 = tmp
  }
  if v4 > v2 {
    let tmp = v4
    v4 = v2
    v2 = tmp
  }
  if v6 > v4 {
    let tmp = v6
    v6 = v4
    v4 = tmp
  }
  if v4 > v2 {
    let tmp = v4
    v4 = v2
    v2 = tmp
  }
  v4
}

///|
#warnings("-unused_value")
fn median9(values : FixedArray[Int]) -> Int {
  median9_locals(
    values[0],
    values[1],
    values[2],
    values[3],
    values[4],
    values[5],
    values[6],
    values[7],
    values[8],
  )
}

///|
/// 3x3 median filter applied independently to R, G and B; alpha is preserved.
pub fn Image::median(self : Image) -> Image {
  let out = Image::new(self.width, self.height)
  if self.width == 0 || self.height == 0 {
    return out
  }
  let offsets = FixedArray::make(9, 0)
  let stride = self.width * 4
  fn write_median(base : Int) -> Unit {
    for ch in 0..<3 {
      let median = median9_locals(
        self.data[offsets[0] + ch].to_int(),
        self.data[offsets[1] + ch].to_int(),
        self.data[offsets[2] + ch].to_int(),
        self.data[offsets[3] + ch].to_int(),
        self.data[offsets[4] + ch].to_int(),
        self.data[offsets[5] + ch].to_int(),
        self.data[offsets[6] + ch].to_int(),
        self.data[offsets[7] + ch].to_int(),
        self.data[offsets[8] + ch].to_int(),
      )
      out.data[base + ch] = clamp_byte(median)
    }
    out.data[base + 3] = self.data[base + 3]
  }
  fn border_offsets(x : Int, y : Int) -> Unit {
    let mut k = 0
    for dy in -1..<2 {
      let sy = clamp_coord(y + dy, self.height)
      for dx in -1..<2 {
        let sx = clamp_coord(x + dx, self.width)
        offsets[k] = (sy * self.width + sx) * 4
        k = k + 1
      }
    }
  }
  for y in 1..<(self.height - 1) {
    for x in 1..<(self.width - 1) {
      let base = (y * self.width + x) * 4
      let top = base - stride
      let bottom = base + stride
      offsets[0] = top - 4
      offsets[1] = top
      offsets[2] = top + 4
      offsets[3] = base - 4
      offsets[4] = base
      offsets[5] = base + 4
      offsets[6] = bottom - 4
      offsets[7] = bottom
      offsets[8] = bottom + 4
      write_median(base)
    }
  }
  for x in 0..<self.width {
    let base = x * 4
    border_offsets(x, 0)
    write_median(base)
  }
  if self.height > 1 {
    for x in 0..<self.width {
      let base = ((self.height - 1) * self.width + x) * 4
      border_offsets(x, self.height - 1)
      write_median(base)
    }
    for y in 1..<(self.height - 1) {
      let left = y * self.width * 4
      border_offsets(0, y)
      write_median(left)
      if self.width > 1 {
        let right = left + (self.width - 1) * 4
        border_offsets(self.width - 1, y)
        write_median(right)
      }
    }
  }
  out
}

///|
/// Histogram equalization on luma: spreads the tonal range to maximize global
/// contrast. Builds the luma histogram, integrates it into a CDF, then remaps
/// every pixel through the normalized CDF. Output is grayscale.
pub fn Image::histogram_equalize(self : Image) -> Image {
  self.copy().histogram_equalize_in_place()
}

///|
fn Image::histogram_equalize_in_place(self : Image) -> Image {
  let n = self.pixel_count()
  let hist = FixedArray::make(256, 0)
  for p in 0..<n {
    let base = p * 4
    let y = (
        299 * self.data[base].to_int() +
        587 * self.data[base + 1].to_int() +
        114 * self.data[base + 2].to_int()
      ) /
      1000
    hist[y] = hist[y] + 1
  }
  let cdf = FixedArray::make(256, 0)
  let mut acc = 0
  for i in 0..<256 {
    acc = acc + hist[i]
    cdf[i] = acc
  }
  let mut cdf_min = 0
  for i in 0..<256 {
    if cdf[i] != 0 {
      cdf_min = cdf[i]
      break
    }
  }
  let denom = n - cdf_min
  let lut = FixedArray::make(256, 0)
  for i in 0..<256 {
    lut[i] = if denom <= 0 {
      i
    } else {
      ((cdf[i] - cdf_min).to_int64() * 255L / denom.to_int64()).to_int()
    }
  }
  for p in 0..<n {
    let base = p * 4
    let r = self.data[base].to_int()
    let g = self.data[base + 1].to_int()
    let b = self.data[base + 2].to_int()
    let y = (299 * r + 587 * g + 114 * b) / 1000
    let e = lut[y].to_byte()
    self.data[base] = e
    self.data[base + 1] = e
    self.data[base + 2] = e
  }
  self
}

///|
/// Posterize (tone separation): quantizes each channel into `levels` evenly
/// spaced tones, producing the classic poster/print look. `levels` is clamped
/// into `[2, 256]`; pure integer math keeps results exactly reproducible.
pub fn Image::posterize(self : Image, levels : Int) -> Image {
  self.copy().posterize_in_place(levels)
}

///|
fn Image::posterize_in_place(self : Image, levels : Int) -> Image {
  let l = if levels < 2 { 2 } else if levels > 256 { 256 } else { levels }
  let lut = FixedArray::make(256, b'\x00')
  for i in 0..<256 {
    lut[i] = clamp_byte(i * l / 256 * 255 / (l - 1))
  }
  for p in 0..<self.pixel_count() {
    let base = p * 4
    self.data[base] = lut[self.data[base].to_int()]
    self.data[base + 1] = lut[self.data[base + 1].to_int()]
    self.data[base + 2] = lut[self.data[base + 2].to_int()]
  }
  self
}
