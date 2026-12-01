///|
/// Reference copy of the original insertion-sort median, kept only as a
/// byte-for-byte oracle for the optimized implementation.
fn oracle_median_channel(img : Image, x : Int32, y : Int32, ch : Int32) -> Byte {
  let vals = FixedArray::make(9, 0)
  let mut k = 0
  for dy in -1..<2 {
    for dx in -1..<2 {
      let sx = clamp_coord(x + dx, img.width)
      let sy = clamp_coord(y + dy, img.height)
      vals[k] = img.data[(sy * img.width + sx) * 4 + ch].to_int()
      k = k + 1
    }
  }
  for i in 1..<9 {
    let value = vals[i]
    let mut j = i - 1
    while j >= 0 && vals[j] > value {
      vals[j + 1] = vals[j]
      j = j - 1
    }
    vals[j + 1] = value
  }
  clamp_byte(vals[4])
}

///|
fn oracle_median(img : Image) -> Image {
  let out = Image::new(img.width, img.height)
  for y in 0..<img.height {
    for x in 0..<img.width {
      let base = (y * img.width + x) * 4
      out.data[base] = oracle_median_channel(img, x, y, 0)
      out.data[base + 1] = oracle_median_channel(img, x, y, 1)
      out.data[base + 2] = oracle_median_channel(img, x, y, 2)
      out.data[base + 3] = img.data[base + 3]
    }
  }
  out
}

///|
/// Reference copy of the original double-precision convolution.
fn oracle_convolve(img : Image, kernel : Kernel) -> Image {
  let out = Image::new(img.width, img.height)
  let radius = kernel.size / 2
  for y in 0..<img.height {
    for x in 0..<img.width {
      let mut sum_r = 0.0
      let mut sum_g = 0.0
      let mut sum_b = 0.0
      for ky in 0..<kernel.size {
        for kx in 0..<kernel.size {
          let sx = clamp_coord(x + kx - radius, img.width)
          let sy = clamp_coord(y + ky - radius, img.height)
          let weight = kernel.weights[ky * kernel.size + kx]
          let base = (sy * img.width + sx) * 4
          sum_r = sum_r + img.data[base].to_int().to_double() * weight
          sum_g = sum_g + img.data[base + 1].to_int().to_double() * weight
          sum_b = sum_b + img.data[base + 2].to_int().to_double() * weight
        }
      }
      let base = (y * img.width + x) * 4
      out.data[base] = clamp_byte(
        (sum_r / kernel.divisor + kernel.bias).to_int(),
      )
      out.data[base + 1] = clamp_byte(
        (sum_g / kernel.divisor + kernel.bias).to_int(),
      )
      out.data[base + 2] = clamp_byte(
        (sum_b / kernel.divisor + kernel.bias).to_int(),
      )
      out.data[base + 3] = img.data[base + 3]
    }
  }
  out
}

///|
fn oracle_grayscale(img : Image) -> Image {
  let out = Image::new(img.width, img.height)
  for p in 0..<(img.width * img.height) {
    let base = p * 4
    let y = (
        299 * img.data[base].to_int() +
        587 * img.data[base + 1].to_int() +
        114 * img.data[base + 2].to_int()
      ) /
      1000
    out.data[base] = y.to_byte()
    out.data[base + 1] = y.to_byte()
    out.data[base + 2] = y.to_byte()
    out.data[base + 3] = img.data[base + 3]
  }
  out
}

///|
fn oracle_gradient_edges(
  img : Image,
  gx : Array[Int32],
  gy : Array[Int32],
) -> Image {
  let gray = oracle_grayscale(img)
  let out = Image::new(img.width, img.height)
  for y in 0..<img.height {
    for x in 0..<img.width {
      let mut sx = 0
      let mut sy = 0
      for ky in 0..<3 {
        for kx in 0..<3 {
          let px = clamp_coord(x + kx - 1, img.width)
          let py = clamp_coord(y + ky - 1, img.height)
          let base = (py * img.width + px) * 4
          let lum = gray.data[base].to_int()
          let k = ky * 3 + kx
          sx = sx + lum * gx[k]
          sy = sy + lum * gy[k]
        }
      }
      let v = clamp_byte(iabs(sx) + iabs(sy))
      let base = (y * img.width + x) * 4
      out.data[base] = v
      out.data[base + 1] = v
      out.data[base + 2] = v
      out.data[base + 3] = img.data[base + 3]
    }
  }
  out
}

///|
fn oracle_canny(img : Image, low : Int32, high : Int32) -> Image {
  let w = img.width
  let h = img.height
  let n = w * h
  let gray = oracle_convolve(oracle_grayscale(img), Kernel::gaussian_blur())
  let gx : Array[Int32] = Array::make(n, 0)
  let gy : Array[Int32] = Array::make(n, 0)
  let mag : Array[Int32] = Array::make(n, 0)
  let kx = [-1, 0, 1, -2, 0, 2, -1, 0, 1]
  let ky = [-1, -2, -1, 0, 0, 0, 1, 2, 1]
  for y in 0..<h {
    for x in 0..<w {
      let mut sx = 0
      let mut sy = 0
      for j in 0..<3 {
        for i in 0..<3 {
          let px = clamp_coord(x + i - 1, w)
          let py = clamp_coord(y + j - 1, h)
          let lum = gray.data[(py * w + px) * 4].to_int()
          sx = sx + lum * kx[j * 3 + i]
          sy = sy + lum * ky[j * 3 + i]
        }
      }
      let p = y * w + x
      gx[p] = sx
      gy[p] = sy
      mag[p] = iabs(sx) + iabs(sy)
    }
  }
  let thin : Array[Int32] = Array::make(n, 0)
  for y in 0..<h {
    for x in 0..<w {
      let p = y * w + x
      let m = mag[p]
      if m == 0 {
        continue
      }
      let ax = iabs(gx[p]).to_double()
      let ay = iabs(gy[p]).to_double()
      let mut dx = 1
      let mut dy = 0
      if ay <= 0.41421356 * ax {
        dx = 1
        dy = 0
      } else if ax <= 0.41421356 * ay {
        dx = 0
        dy = 1
      } else if gx[p] * gy[p] > 0 {
        dx = 1
        dy = 1
      } else {
        dx = 1
        dy = -1
      }
      let q1 = clamp_coord(y + dy, h) * w + clamp_coord(x + dx, w)
      let q2 = clamp_coord(y - dy, h) * w + clamp_coord(x - dx, w)
      if m >= mag[q1] && m >= mag[q2] {
        thin[p] = m
      }
    }
  }
  let state : Array[Int32] = Array::make(n, 0)
  let stack : Array[Int32] = []
  for p in 0..<n {
    if thin[p] >= high {
      state[p] = 2
      stack.push(p)
    } else if thin[p] >= low {
      state[p] = 1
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
    out.data[base + 3] = img.data[base + 3]
  }
  out
}

///|
fn patterned_image(width : Int32, height : Int32, seed : Int32) -> Image {
  let img = Image::new(width, height)
  for y in 0..<height {
    for x in 0..<width {
      let index = y * width + x
      let r = (index * 7 + seed * 11 + index / 3) % 19 * 13
      let g = (index * 11 + seed * 5 + index / 7) % 23 * 11
      let b = (index * 13 + seed * 7 + index / 5) % 17 * 15
      let a = (index * 53 + seed * 29) % 256
      img.set_pixel(x, y, r.to_byte(), g.to_byte(), b.to_byte(), a.to_byte())
    }
  }
  img
}

///|
test "median sorting network handles every binary input including ties" {
  for mask in 0..<512 {
    let values = FixedArray::make(9, 0)
    let mut ones = 0
    for i in 0..<9 {
      values[i] = (mask >> i) & 1
      ones = ones + values[i]
    }
    assert_eq(median9(values), if ones >= 5 { 1 } else { 0 })
  }
}

///|
test "median blur and sharpen match the legacy implementations byte for byte" {
  for
    (width, height) in [
      (0, 0),
      (0, 3),
      (3, 0),
      (1, 1),
      (1, 5),
      (5, 1),
      (2, 2),
      (3, 3),
      (4, 3),
      (7, 5),
      (16, 13),
    ] {
    for seed in 0..<3 {
      let img = patterned_image(width, height, seed)
      assert_eq(img.median().data, oracle_median(img).data)
      assert_eq(
        img.blur().data,
        oracle_convolve(img, Kernel::gaussian_blur()).data,
      )
      assert_eq(
        img.sharpen().data,
        oracle_convolve(img, Kernel::sharpen()).data,
      )
    }
  }
}

///|
test "generic convolution preserves legacy semantics with sparse and fractional kernels" {
  let kernels = [
    Kernel::new(1, [1.0], 1.0, 0.0),
    Kernel::box_blur(),
    Kernel::gaussian_blur(),
    Kernel::sharpen(),
    Kernel::edges(),
    Kernel::emboss(),
    Kernel::new(3, [0.0, -0.5, 0.0, 0.0, 2.5, 0.0, 0.25, 0.0, 0.0], 1.5, -3.25),
    Kernel::new(
      5,
      [
        0.0, 0.0, 1.0, 0.0, 0.0, 0.0, -0.5, 0.0, 0.25, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
        0.0, 0.5, 0.0, -1.0, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0,
      ],
      2.0,
      7.0,
    ),
  ]
  for
    (width, height) in [
      (1, 1),
      (1, 4),
      (4, 1),
      (2, 2),
      (3, 3),
      (4, 3),
      (7, 5),
      (9, 8),
    ] {
    for seed in 0..<3 {
      let img = patterned_image(width, height, seed)
      for kernel in kernels {
        assert_eq(img.convolve(kernel).data, oracle_convolve(img, kernel).data)
      }
    }
  }
}

///|
test "sobel and scharr match the frozen legacy gradient byte for byte" {
  for
    (width, height) in [
      (0, 0),
      (0, 3),
      (3, 0),
      (1, 1),
      (1, 5),
      (5, 1),
      (2, 2),
      (2, 5),
      (5, 2),
      (3, 3),
      (4, 3),
      (7, 5),
      (16, 13),
    ] {
    for seed in 0..<3 {
      let img = patterned_image(width, height, seed)
      assert_eq(
        img.sobel().data,
        oracle_gradient_edges(img, [-1, 0, 1, -2, 0, 2, -1, 0, 1], [
          -1, -2, -1, 0, 0, 0, 1, 2, 1,
        ]).data,
      )
      assert_eq(
        img.scharr().data,
        oracle_gradient_edges(img, [-3, 0, 3, -10, 0, 10, -3, 0, 3], [
          -3, -10, -3, 0, 0, 0, 3, 10, 3,
        ]).data,
      )
    }
  }
}

///|
test "canny matches the frozen legacy pipeline byte for byte" {
  for
    (width, height) in [
      (0, 0),
      (0, 3),
      (3, 0),
      (1, 1),
      (1, 5),
      (5, 1),
      (2, 2),
      (3, 3),
      (4, 3),
      (7, 5),
      (16, 13),
    ] {
    for seed in 0..<3 {
      let img = patterned_image(width, height, seed)
      for
        (low, high) in [
          (-5, -1),
          (0, 0),
          (1, 1),
          (20, 50),
          (40, 100),
          (100, 40),
          (255, 255),
        ] {
        assert_eq(img.canny(low, high).data, oracle_canny(img, low, high).data)
      }
    }
  }
}
