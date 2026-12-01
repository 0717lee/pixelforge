///|
/// Canny edge detector: the full classic pipeline — Gaussian smoothing,
/// Sobel gradients, non-maximum suppression along the quantized gradient
/// direction, then double thresholding with hysteresis edge tracking.
/// Output is a binary map (255 = edge, 0 = background).

///|
/// Fixed 3x3 Gaussian blur on one byte plane, using the same integer
/// separable sliding windows as `Image::blur`.
fn blur_luma(
  luma : FixedArray[Byte],
  width : Int,
  height : Int,
) -> FixedArray[Byte] {
  let out = FixedArray::make(width * height, b'\x00')
  if width == 0 || height == 0 {
    return out
  }
  let ring = FixedArray::make(3 * width, 0)
  fn write_horizontal(dst : Int, y : Int) -> Unit {
    let row = y * width
    if width == 1 {
      ring[dst] = luma[row].to_int() * 4
      return
    }
    let first = luma[row].to_int()
    let second = luma[row + 1].to_int()
    ring[dst] = first * 3 + second
    if width > 2 {
      let third = luma[row + 2].to_int()
      let mut sum = first + second * 2 + third
      ring[dst + 1] = sum
      for x in 2..<(width - 1) {
        sum = sum +
          luma[row + x + 1].to_int() +
          luma[row + x].to_int() -
          luma[row + x - 2].to_int() -
          luma[row + x - 1].to_int()
        ring[dst + x] = sum
      }
    }
    ring[dst + width - 1] = luma[row + width - 2].to_int() +
      luma[row + width - 1].to_int() * 3
  }
  write_horizontal(0, 0)
  if height > 1 {
    write_horizontal(width, 1)
  }
  for y in 0..<height {
    if y > 0 && y + 1 < height {
      write_horizontal((y + 1) % 3 * width, y + 1)
    }
    let above_y = if y == 0 { 0 } else { y - 1 }
    let below_y = if y + 1 < height { y + 1 } else { y }
    let above = above_y % 3 * width
    let current = y % 3 * width
    let below = below_y % 3 * width
    let out_row = y * width
    for x in 0..<width {
      let sum = ring[above + x] + ring[current + x] * 2 + ring[below + x]
      out[out_row + x] = (sum / 16).to_byte()
    }
  }
  out
}

///|
/// Runs Canny edge detection with the given hysteresis thresholds
/// (`low < high`, both compared against the L1 gradient magnitude
/// `|Gx| + |Gy|`). Pixels above `high` seed edges; pixels above `low`
/// survive only when 8-connected to a seed. Alpha is preserved.
pub fn Image::canny(self : Image, low : Int, high : Int) -> Image {
  let w = self.width
  let h = self.height
  let n = w * h
  let luma = FixedArray::make(n, b'\x00')
  for p in 0..<n {
    let base = p * 4
    let y = (
        299 * self.data[base].to_int() +
        587 * self.data[base + 1].to_int() +
        114 * self.data[base + 2].to_int()
      ) /
      1000
    luma[p] = y.to_byte()
  }
  let gray = blur_luma(luma, w, h)
  let mag : FixedArray[Int] = FixedArray::make(n, 0)
  let direction : FixedArray[Byte] = FixedArray::make(n, b'\x00')
  fn gradient_at(x : Int, y : Int) -> (Int, Int) {
    if x == 0 || x + 1 >= w || y == 0 || y + 1 >= h {
      let left_x = clamp_coord(x - 1, w)
      let right_x = clamp_coord(x + 1, w)
      let top_y = clamp_coord(y - 1, h)
      let bottom_y = clamp_coord(y + 1, h)
      let top_row = top_y * w
      let bottom_row = bottom_y * w
      let middle_row = y * w
      let top_left = gray[top_row + left_x].to_int()
      let top = gray[top_row + x].to_int()
      let top_right = gray[top_row + right_x].to_int()
      let left = gray[middle_row + left_x].to_int()
      let right = gray[middle_row + right_x].to_int()
      let bottom_left = gray[bottom_row + left_x].to_int()
      let bottom = gray[bottom_row + x].to_int()
      let bottom_right = gray[bottom_row + right_x].to_int()
      let sx = top_right +
        bottom_right -
        top_left -
        bottom_left +
        (right - left) * 2
      let sy = bottom_left +
        bottom_right -
        top_left -
        top_right +
        (bottom - top) * 2
      return (sx, sy)
    }
    let row = y * w
    let above = row - w
    let below = row + w
    let top_left = gray[above + x - 1].to_int()
    let top = gray[above + x].to_int()
    let top_right = gray[above + x + 1].to_int()
    let left = gray[row + x - 1].to_int()
    let right = gray[row + x + 1].to_int()
    let bottom_left = gray[below + x - 1].to_int()
    let bottom = gray[below + x].to_int()
    let bottom_right = gray[below + x + 1].to_int()
    let sx = top_right +
      bottom_right -
      top_left -
      bottom_left +
      (right - left) * 2
    let sy = bottom_left +
      bottom_right -
      top_left -
      top_right +
      (bottom - top) * 2
    (sx, sy)
  }
  for y in 0..<h {
    for x in 0..<w {
      let (sx, sy) = gradient_at(x, y)
      let p = y * w + x
      mag[p] = iabs(sx) + iabs(sy)
      let ax = iabs(sx).to_double()
      let ay = iabs(sy).to_double()
      // 0/1/2/3 encode (1, 0), (0, 1), (1, 1), (1, -1).
      let dir = if ay <= 0.41421356 * ax {
        0
      } else if ax <= 0.41421356 * ay {
        1
      } else if sx * sy > 0 {
        2
      } else {
        3
      }
      direction[p] = dir.to_byte()
    }
  }
  let state : Array[Int] = Array::make(n, 0)
  let stack : Array[Int] = []
  for y in 0..<h {
    for x in 0..<w {
      let p = y * w + x
      let m = mag[p]
      let mut thin = m
      // Zero magnitudes still reach thresholding: high <= 0 makes them strong.
      if m != 0 {
        let (dx, dy) = match direction[p].to_int() {
          0 => (1, 0)
          1 => (0, 1)
          2 => (1, 1)
          _ => (1, -1)
        }
        let q1 = clamp_coord(y + dy, h) * w + clamp_coord(x + dx, w)
        let q2 = clamp_coord(y - dy, h) * w + clamp_coord(x - dx, w)
        if !(m >= mag[q1] && m >= mag[q2]) {
          thin = 0
        }
      }
      if thin >= high {
        state[p] = 2
        stack.push(p)
      } else if thin >= low {
        state[p] = 1
      }
    }
  }
  while stack.length() > 0 {
    let p = stack.unsafe_pop()
    let px = p % w
    let py = p / w
    for dy in -1..<2 {
      for dx in -1..<2 {
        let nx = px + dx
        let ny = py + dy
        if nx < 0 || nx >= w || ny < 0 || ny >= h {
          continue
        }
        let q = ny * w + nx
        if state[q] == 1 {
          state[q] = 2
          stack.push(q)
        }
      }
    }
  }
  let out = Image::new(w, h)
  for p in 0..<n {
    let v : Byte = if state[p] == 2 { b'\xFF' } else { b'\x00' }
    let base = p * 4
    out.data[base] = v
    out.data[base + 1] = v
    out.data[base + 2] = v
    out.data[base + 3] = self.data[base + 3]
  }
  out
}
