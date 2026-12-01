///|
/// Horizontal mirror: `dst(x, y) = src(width-1-x, y)`. Each pixel's four
/// channels travel together, so alpha is preserved per pixel.
pub fn Image::flip_horizontal(self : Image) -> Image {
  let out = Image::new(self.width, self.height)
  for y in 0..<self.height {
    let row = y * self.width * 4
    for x in 0..<self.width {
      let src = row + (self.width - 1 - x) * 4
      let dst = row + x * 4
      out.data[dst] = self.data[src]
      out.data[dst + 1] = self.data[src + 1]
      out.data[dst + 2] = self.data[src + 2]
      out.data[dst + 3] = self.data[src + 3]
    }
  }
  out
}

///|
fn Image::flip_horizontal_in_place(self : Image) -> Image {
  ignore(self.pixel_count())
  for y in 0..<self.height {
    for x in 0..<(self.width / 2) {
      let left = (y * self.width + x) * 4
      let right = (y * self.width + (self.width - 1 - x)) * 4
      let (r, g, b, a) = (
        self.data[left],
        self.data[left + 1],
        self.data[left + 2],
        self.data[left + 3],
      )
      self.data[left] = self.data[right]
      self.data[left + 1] = self.data[right + 1]
      self.data[left + 2] = self.data[right + 2]
      self.data[left + 3] = self.data[right + 3]
      self.data[right] = r
      self.data[right + 1] = g
      self.data[right + 2] = b
      self.data[right + 3] = a
    }
  }
  self
}

///|
/// Vertical mirror: `dst(x, y) = src(x, height-1-y)`.
pub fn Image::flip_vertical(self : Image) -> Image {
  let out = Image::new(self.width, self.height)
  let row_bytes = self.width * 4
  for y in 0..<self.height {
    let src = (self.height - 1 - y) * row_bytes
    let dst = y * row_bytes
    for i in 0..<row_bytes {
      out.data[dst + i] = self.data[src + i]
    }
  }
  out
}

///|
fn Image::flip_vertical_in_place(self : Image) -> Image {
  ignore(self.pixel_count())
  for y in 0..<(self.height / 2) {
    let other = self.height - 1 - y
    for x in 0..<self.width {
      let top = (y * self.width + x) * 4
      let bottom = (other * self.width + x) * 4
      let (r, g, b, a) = (
        self.data[top],
        self.data[top + 1],
        self.data[top + 2],
        self.data[top + 3],
      )
      self.data[top] = self.data[bottom]
      self.data[top + 1] = self.data[bottom + 1]
      self.data[top + 2] = self.data[bottom + 2]
      self.data[top + 3] = self.data[bottom + 3]
      self.data[bottom] = r
      self.data[bottom + 1] = g
      self.data[bottom + 2] = b
      self.data[bottom + 3] = a
    }
  }
  self
}

///|
/// Rotates the image 90° clockwise. The result is `height x width`, so this
/// is a library-level transform and is intentionally not exposed through the
/// fixed-size `apply_filter_id` dispatch.
pub fn Image::rotate90(self : Image) -> Image {
  let out = Image::new(self.height, self.width)
  for y in 0..<self.height {
    for x in 0..<self.width {
      let nx = self.height - 1 - y
      let ny = x
      let src = (y * self.width + x) * 4
      let dst = (ny * out.width + nx) * 4
      out.data[dst] = self.data[src]
      out.data[dst + 1] = self.data[src + 1]
      out.data[dst + 2] = self.data[src + 2]
      out.data[dst + 3] = self.data[src + 3]
    }
  }
  out
}
