///|
/// A square (odd-sized) convolution kernel plus its normalization terms.
///
/// `weights` are stored row-major with `size * size` entries. Each output
/// channel is `(sum(weight_i * neighbor_i) / divisor) + bias`, clamped back
/// into `[0, 255]`. Keeping `divisor` and `bias` on the kernel lets a single
/// `convolve` implementation serve blur, sharpen, emboss and edge kernels.
pub(all) struct Kernel {
  size : Int
  weights : Array[Double]
  divisor : Double
  bias : Double
}

///|
/// Builds a kernel, aborting if the shape is invalid (even/negative size or a
/// weight count that does not match `size * size`).
pub fn Kernel::new(
  size : Int,
  weights : Array[Double],
  divisor : Double,
  bias : Double,
) -> Kernel {
  if size <= 0 || size % 2 == 0 {
    abort("Kernel::new: size must be a positive odd number")
  }
  if size.to_int64() * size.to_int64() != weights.length().to_int64() {
    abort("Kernel::new: weights length must equal size * size")
  }
  if divisor == 0.0 ||
    divisor.is_nan() ||
    divisor.is_inf() ||
    bias.is_nan() ||
    bias.is_inf() {
    abort("Kernel::new: normalization must be finite and divisor nonzero")
  }
  for weight in weights {
    if weight.is_nan() || weight.is_inf() {
      abort("Kernel::new: weights must be finite")
    }
  }
  { size, weights, divisor, bias, }
}

///|
/// 3x3 box blur: unweighted average of the neighborhood.
pub fn Kernel::box_blur() -> Kernel {
  Kernel::new(3, [1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0, 1.0], 9.0, 0.0)
}

///|
/// 3x3 Gaussian blur approximation with weights summing to 16.
pub fn Kernel::gaussian_blur() -> Kernel {
  Kernel::new(3, [1.0, 2.0, 1.0, 2.0, 4.0, 2.0, 1.0, 2.0, 1.0], 16.0, 0.0)
}

///|
/// 3x3 sharpen: boosts the center and subtracts its 4-neighbors.
pub fn Kernel::sharpen() -> Kernel {
  Kernel::new(3, [0.0, -1.0, 0.0, -1.0, 5.0, -1.0, 0.0, -1.0, 0.0], 1.0, 0.0)
}

///|
/// 3x3 Laplacian edge kernel; flat regions collapse to black.
pub fn Kernel::edges() -> Kernel {
  Kernel::new(
    3,
    [-1.0, -1.0, -1.0, -1.0, 8.0, -1.0, -1.0, -1.0, -1.0],
    1.0,
    0.0,
  )
}

///|
/// 3x3 emboss kernel with a +128 bias so flat areas render as mid-gray relief.
pub fn Kernel::emboss() -> Kernel {
  Kernel::new(3, [-2.0, -1.0, 0.0, -1.0, 1.0, 1.0, 0.0, 1.0, 2.0], 1.0, 128.0)
}

///|
/// Clamps a coordinate into `[0, limit)` so kernels sample a repeated edge
/// pixel instead of wrapping or reading out of bounds ("clamp-to-edge").
fn clamp_coord(v : Int, limit : Int) -> Int {
  if v < 0 {
    0
  } else if v >= limit {
    limit - 1
  } else {
    v
  }
}

///|
/// Convolves the image with `kernel`, processing R, G and B independently and
/// preserving alpha. Out-of-bounds neighbors are clamped to the edge. This is
/// the compute-heavy core the WebAssembly demo is built to show off.
pub fn Image::convolve(self : Image, kernel : Kernel) -> Image {
  ignore(Kernel::new(kernel.size, kernel.weights, kernel.divisor, kernel.bias))
  let out = Image::new(self.width, self.height)
  let radius = kernel.size / 2
  let edge_kernel = kernel.size == 3 &&
    kernel.divisor == 1.0 &&
    kernel.bias == 0.0 &&
    kernel.weights[0] == -1.0 &&
    kernel.weights[1] == -1.0 &&
    kernel.weights[2] == -1.0 &&
    kernel.weights[3] == -1.0 &&
    kernel.weights[4] == 8.0 &&
    kernel.weights[5] == -1.0 &&
    kernel.weights[6] == -1.0 &&
    kernel.weights[7] == -1.0 &&
    kernel.weights[8] == -1.0
  let emboss_kernel = kernel.size == 3 &&
    kernel.divisor == 1.0 &&
    kernel.bias == 128.0 &&
    kernel.weights[0] == -2.0 &&
    kernel.weights[1] == -1.0 &&
    kernel.weights[2] == 0.0 &&
    kernel.weights[3] == -1.0 &&
    kernel.weights[4] == 1.0 &&
    kernel.weights[5] == 1.0 &&
    kernel.weights[6] == 0.0 &&
    kernel.weights[7] == 1.0 &&
    kernel.weights[8] == 2.0
  fn write_result(
    base : Int,
    sum_r : Double,
    sum_g : Double,
    sum_b : Double,
  ) -> Unit {
    out.data[base] = clamp_byte((sum_r / kernel.divisor + kernel.bias).to_int())
    out.data[base + 1] = clamp_byte(
      (sum_g / kernel.divisor + kernel.bias).to_int(),
    )
    out.data[base + 2] = clamp_byte(
      (sum_b / kernel.divisor + kernel.bias).to_int(),
    )
    out.data[base + 3] = self.data[base + 3]
  }
  fn write_interior(base : Int, x : Int, y : Int) -> Unit {
    if edge_kernel || emboss_kernel {
      let top = base - self.width * 4
      let bottom = base + self.width * 4
      let mut sum_r = 0
      let mut sum_g = 0
      let mut sum_b = 0
      for ch in 0..<3 {
        let tl = self.data[top - 4 + ch].to_int()
        let tc = self.data[top + ch].to_int()
        let tr = self.data[top + 4 + ch].to_int()
        let ml = self.data[base - 4 + ch].to_int()
        let mc = self.data[base + ch].to_int()
        let mr = self.data[base + 4 + ch].to_int()
        let bl = self.data[bottom - 4 + ch].to_int()
        let bc = self.data[bottom + ch].to_int()
        let br = self.data[bottom + 4 + ch].to_int()
        let sum = if edge_kernel {
          mc * 8 - tl - tc - tr - ml - mr - bl - bc - br
        } else {
          -2 * tl - tc - ml + mc + mr + bc + 2 * br
        }
        if ch == 0 {
          sum_r = sum
        }
        if ch == 1 {
          sum_g = sum
        }
        if ch == 2 {
          sum_b = sum
        }
      }
      write_result(
        base,
        sum_r.to_double(),
        sum_g.to_double(),
        sum_b.to_double(),
      )
      return
    }
    let mut sum_r = 0.0
    let mut sum_g = 0.0
    let mut sum_b = 0.0
    for ky in 0..<kernel.size {
      for kx in 0..<kernel.size {
        let w = kernel.weights[ky * kernel.size + kx]
        if w == 0.0 {
          continue
        }
        let sample = ((y + ky - radius) * self.width + x + kx - radius) * 4
        sum_r = sum_r + self.data[sample].to_int().to_double() * w
        sum_g = sum_g + self.data[sample + 1].to_int().to_double() * w
        sum_b = sum_b + self.data[sample + 2].to_int().to_double() * w
      }
    }
    write_result(base, sum_r, sum_g, sum_b)
  }
  fn write_border(base : Int, x : Int, y : Int) -> Unit {
    let mut sum_r = 0.0
    let mut sum_g = 0.0
    let mut sum_b = 0.0
    for ky in 0..<kernel.size {
      for kx in 0..<kernel.size {
        let w = kernel.weights[ky * kernel.size + kx]
        if w == 0.0 {
          continue
        }
        let sx = clamp_coord(x + kx - radius, self.width)
        let sy = clamp_coord(y + ky - radius, self.height)
        let sample = (sy * self.width + sx) * 4
        sum_r = sum_r + self.data[sample].to_int().to_double() * w
        sum_g = sum_g + self.data[sample + 1].to_int().to_double() * w
        sum_b = sum_b + self.data[sample + 2].to_int().to_double() * w
      }
    }
    write_result(base, sum_r, sum_g, sum_b)
  }
  for y in radius..<(self.height - radius) {
    for x in radius..<(self.width - radius) {
      write_interior((y * self.width + x) * 4, x, y)
    }
  }
  let top_end = if radius < self.height { radius } else { self.height }
  let bottom_limit = self.height - radius
  let bottom_start = if bottom_limit < top_end { top_end } else { bottom_limit }
  for y in 0..<top_end {
    for x in 0..<self.width {
      write_border((y * self.width + x) * 4, x, y)
    }
  }
  for y in bottom_start..<self.height {
    for x in 0..<self.width {
      write_border((y * self.width + x) * 4, x, y)
    }
  }
  for y in top_end..<bottom_start {
    let left_end = if radius < self.width { radius } else { self.width }
    let right_limit = self.width - radius
    let right_start = if right_limit < left_end {
      left_end
    } else {
      right_limit
    }
    for x in 0..<left_end {
      write_border((y * self.width + x) * 4, x, y)
    }
    for x in right_start..<self.width {
      write_border((y * self.width + x) * 4, x, y)
    }
  }
  out
}

///|
/// Fixed 3x3 Gaussian blur using integer separable sliding windows. The
/// horizontal and vertical passes keep exact weighted sums; only the final
/// output is divided by 16, matching the original kernel's truncation.
pub fn Image::blur(self : Image) -> Image {
  let out = Image::new(self.width, self.height)
  if self.width == 0 || self.height == 0 {
    return out
  }
  let row_ints = self.width * 3
  let ring = FixedArray::make(3 * row_ints, 0)
  fn write_horizontal(dst : Int, y : Int) -> Unit {
    let row = y * self.width * 4
    if self.width == 1 {
      for ch in 0..<3 {
        ring[dst + ch] = self.data[row + ch].to_int() * 4
      }
      return
    }
    for ch in 0..<3 {
      let first = self.data[row + ch].to_int()
      let second = self.data[row + 4 + ch].to_int()
      ring[dst + ch] = first * 3 + second
      if self.width > 2 {
        let third = self.data[row + 8 + ch].to_int()
        let mut sum = first + second * 2 + third
        ring[dst + 3 + ch] = sum
        for x in 2..<(self.width - 1) {
          let sample = row + x * 4 + ch
          sum = sum +
            self.data[sample + 4].to_int() +
            self.data[sample].to_int() -
            self.data[sample - 8].to_int() -
            self.data[sample - 4].to_int()
          ring[dst + x * 3 + ch] = sum
        }
      }
      let last = row + (self.width - 1) * 4 + ch
      ring[dst + (self.width - 1) * 3 + ch] = self.data[last - 4].to_int() +
        self.data[last].to_int() * 3
    }
  }
  write_horizontal(0, 0)
  if self.height > 1 {
    write_horizontal(row_ints, 1)
  }
  for y in 0..<self.height {
    if y > 0 && y + 1 < self.height {
      write_horizontal((y + 1) % 3 * row_ints, y + 1)
    }
    let above_y = if y == 0 { 0 } else { y - 1 }
    let below_y = if y + 1 < self.height { y + 1 } else { y }
    let above = above_y % 3 * row_ints
    let current = y % 3 * row_ints
    let below = below_y % 3 * row_ints
    let out_row = y * self.width * 4
    for x in 0..<self.width {
      for ch in 0..<3 {
        let index = x * 3 + ch
        let sum = ring[above + index] +
          ring[current + index] * 2 +
          ring[below + index]
        out.data[out_row + x * 4 + ch] = clamp_byte(sum / 16)
      }
      out.data[out_row + x * 4 + 3] = self.data[out_row + x * 4 + 3]
    }
  }
  out
}

///|
/// Sharpen convenience wrapper using the sparse five-point integer formula.
pub fn Image::sharpen(self : Image) -> Image {
  let out = Image::new(self.width, self.height)
  if self.width == 0 || self.height == 0 {
    return out
  }
  let stride = self.width * 4
  fn write_sharpened(
    base : Int,
    top : Int,
    left : Int,
    right : Int,
    bottom : Int,
  ) -> Unit {
    out.data[base] = clamp_byte(
      self.data[base].to_int() * 5 -
      self.data[top].to_int() -
      self.data[bottom].to_int() -
      self.data[left].to_int() -
      self.data[right].to_int(),
    )
    out.data[base + 1] = clamp_byte(
      self.data[base + 1].to_int() * 5 -
      self.data[top + 1].to_int() -
      self.data[bottom + 1].to_int() -
      self.data[left + 1].to_int() -
      self.data[right + 1].to_int(),
    )
    out.data[base + 2] = clamp_byte(
      self.data[base + 2].to_int() * 5 -
      self.data[top + 2].to_int() -
      self.data[bottom + 2].to_int() -
      self.data[left + 2].to_int() -
      self.data[right + 2].to_int(),
    )
    out.data[base + 3] = self.data[base + 3]
  }
  fn write_border(x : Int, y : Int) -> Unit {
    let base = (y * self.width + x) * 4
    let top = (clamp_coord(y - 1, self.height) * self.width + x) * 4
    let bottom = (clamp_coord(y + 1, self.height) * self.width + x) * 4
    let left = (y * self.width + clamp_coord(x - 1, self.width)) * 4
    let right = (y * self.width + clamp_coord(x + 1, self.width)) * 4
    write_sharpened(base, top, left, right, bottom)
  }
  for y in 1..<(self.height - 1) {
    for x in 1..<(self.width - 1) {
      let base = (y * self.width + x) * 4
      write_sharpened(base, base - stride, base - 4, base + 4, base + stride)
    }
  }
  for x in 0..<self.width {
    write_border(x, 0)
  }
  if self.height > 1 {
    for x in 0..<self.width {
      write_border(x, self.height - 1)
    }
    for y in 1..<(self.height - 1) {
      write_border(0, y)
      if self.width > 1 {
        write_border(self.width - 1, y)
      }
    }
  }
  out
}

///|
/// Emboss convenience wrapper.
pub fn Image::emboss(self : Image) -> Image {
  self.convolve(Kernel::emboss())
}

///|
/// Laplacian edge convenience wrapper.
pub fn Image::edges(self : Image) -> Image {
  self.convolve(Kernel::edges())
}

///|
/// Absolute value for `Int`, kept local so the Sobel gradient stays in pure
/// integer arithmetic without pulling in an extra dependency.
fn iabs(v : Int) -> Int {
  if v < 0 {
    -v
  } else {
    v
  }
}

///|
/// Shared gradient-edge engine: reduces the image to one integer luma plane,
/// applies the sparse 3x3 gradient formula, and writes the L1 magnitude
/// `|Gx| + |Gy|`. Output is grayscale; alpha is preserved.
fn Image::gradient_edges(self : Image, outer : Int, middle : Int) -> Image {
  let out = Image::new(self.width, self.height)
  if self.width == 0 || self.height == 0 {
    return out
  }
  let luma = FixedArray::make(self.width * self.height, b'\x00')
  for p in 0..<luma.length() {
    let base = p * 4
    let y = (
        299 * self.data[base].to_int() +
        587 * self.data[base + 1].to_int() +
        114 * self.data[base + 2].to_int()
      ) /
      1000
    luma[p] = y.to_byte()
  }
  fn write_gradient(
    base : Int,
    top_left : Int,
    top : Int,
    top_right : Int,
    left : Int,
    right : Int,
    bottom_left : Int,
    bottom : Int,
    bottom_right : Int,
  ) -> Unit {
    let sx = (top_right + bottom_right - top_left - bottom_left) * outer +
      (right - left) * middle
    let sy = (bottom_left + bottom_right - top_left - top_right) * outer +
      (bottom - top) * middle
    let v = clamp_byte(iabs(sx) + iabs(sy))
    out.data[base] = v
    out.data[base + 1] = v
    out.data[base + 2] = v
    out.data[base + 3] = self.data[base + 3]
  }
  fn write_border(x : Int, y : Int) -> Unit {
    let left_x = clamp_coord(x - 1, self.width)
    let right_x = clamp_coord(x + 1, self.width)
    let top_y = clamp_coord(y - 1, self.height)
    let bottom_y = clamp_coord(y + 1, self.height)
    let top_row = top_y * self.width
    let bottom_row = bottom_y * self.width
    let middle_row = y * self.width
    write_gradient(
      (middle_row + x) * 4,
      luma[top_row + left_x].to_int(),
      luma[top_row + x].to_int(),
      luma[top_row + right_x].to_int(),
      luma[middle_row + left_x].to_int(),
      luma[middle_row + right_x].to_int(),
      luma[bottom_row + left_x].to_int(),
      luma[bottom_row + x].to_int(),
      luma[bottom_row + right_x].to_int(),
    )
  }
  for y in 1..<(self.height - 1) {
    let row = y * self.width
    let above = row - self.width
    let below = row + self.width
    for x in 1..<(self.width - 1) {
      write_gradient(
        (row + x) * 4,
        luma[above + x - 1].to_int(),
        luma[above + x].to_int(),
        luma[above + x + 1].to_int(),
        luma[row + x - 1].to_int(),
        luma[row + x + 1].to_int(),
        luma[below + x - 1].to_int(),
        luma[below + x].to_int(),
        luma[below + x + 1].to_int(),
      )
    }
  }
  for x in 0..<self.width {
    write_border(x, 0)
  }
  if self.height > 1 {
    for x in 0..<self.width {
      write_border(x, self.height - 1)
    }
    for y in 1..<(self.height - 1) {
      write_border(0, y)
      if self.width > 1 {
        write_border(self.width - 1, y)
      }
    }
  }
  out
}

///|
/// Sobel edge detection with the classic 1/2/1 operators.
pub fn Image::sobel(self : Image) -> Image {
  self.gradient_edges(1, 2)
}

///|
/// Scharr edge detection: same structure as Sobel but with 3/10/3 weights,
/// which are closer to rotational symmetry and give stronger, more uniform
/// responses on diagonal edges.
pub fn Image::scharr(self : Image) -> Image {
  self.gradient_edges(3, 10)
}
