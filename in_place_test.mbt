///|
fn in_place_fixture(width : Int, height : Int) -> @pixelforge.Image {
  let image = @pixelforge.Image::new(width, height)
  for y in 0..<height {
    for x in 0..<width {
      let i = y * width + x
      image.set_pixel(
        x,
        y,
        ((i * 37 + 11) % 256).to_byte(),
        ((i * 73 + 29) % 256).to_byte(),
        ((i * 19 + 47) % 256).to_byte(),
        ((i * 41 + 5) % 256).to_byte(),
      )
    }
  }
  image
}

///|
fn assert_bytes_eq(
  actual : FixedArray[Byte],
  expected : FixedArray[Byte],
) -> Unit raise {
  assert_eq(actual.length(), expected.length())
  for i in 0..<actual.length() {
    assert_eq(actual[i], expected[i])
  }
}

///|
test "in-place point pipeline matches immutable output and preserves alpha" {
  let source = in_place_fixture(7, 5)
  let before = source.copy()
  let pipeline = @pixelforge.Pipeline::new()
    .append(Grayscale)
    .append(Invert)
    .append(Brightness(17))
    .append(Contrast(1.25))
    .append(Sepia)
    .append(Posterize(7))
    .append(Gamma(1.4))
    .append(Vignette(0.65))
    .append(FlipHorizontal)
    .append(FlipVertical)
  let expected = source
    .apply_filter_id(0, 0.0)
    .apply_filter_id(1, 0.0)
    .apply_filter_id(2, 17.0)
    .apply_filter_id(3, 1.25)
    .apply_filter_id(9, 0.0)
    .apply_filter_id(16, 7.0)
    .apply_filter_id(17, 1.4)
    .apply_filter_id(18, 0.65)
    .apply_filter_id(14, 0.0)
    .apply_filter_id(15, 0.0)
  let copied = source.apply_pipeline(pipeline)
  assert_bytes_eq(copied.data, expected.data)
  assert_bytes_eq(source.data, before.data)
  let mutable = source.copy()
  let returned = mutable.apply_pipeline_in_place(pipeline)
  assert_bytes_eq(returned.data, mutable.data)
  assert_bytes_eq(mutable.data, expected.data)
  assert_bytes_eq(source.data, before.data)
  let point = source.copy()
  ignore(point.apply_filter_in_place(0, 0.0))
  for y in 0..<source.height {
    for x in 0..<source.width {
      assert_eq(point.get_pixel(x, y).3, source.get_pixel(x, y).3)
    }
  }
}

///|
test "fused invert brightness preserves clamps and in-place semantics" {
  let source = @pixelforge.Image::new(4, 1)
  source.set_pixel(0, 0, b'\x00', b'\x0A', b'\xF5', b'\x11')
  source.set_pixel(1, 0, b'\x0A', b'\xF5', b'\xFF', b'\x22')
  source.set_pixel(2, 0, b'\xF5', b'\xFF', b'\x00', b'\x33')
  source.set_pixel(3, 0, b'\xFF', b'\x00', b'\x0A', b'\x44')
  let before = source.copy()
  let pipeline = @pixelforge.Pipeline::new()
    .append(Invert)
    .append(Brightness(20))
  let expected = source.apply_filter_id(1, 0.0).apply_filter_id(2, 20.0)
  let copied = source.apply_pipeline(pipeline)
  assert_bytes_eq(copied.data, expected.data)
  assert_bytes_eq(source.data, before.data)
  let mutable = source.copy()
  let returned = mutable.apply_pipeline_in_place(pipeline)
  assert_bytes_eq(returned.data, mutable.data)
  assert_bytes_eq(mutable.data, expected.data)
  assert_bytes_eq(source.data, before.data)
}

///|
test "owned neighborhood-heavy pipeline matches legacy filters byte for byte" {
  let source = in_place_fixture(8, 5)
  let before = source.copy()
  let pipeline = @pixelforge.Pipeline::new()
    .append(Brightness(9))
    .append(Blur)
    .append(Sharpen)
    .append(Median)
    .append(Sobel)
    .append(Posterize(5))
  let expected = source
    .apply_filter_id(2, 9.0)
    .apply_filter_id(4, 0.0)
    .apply_filter_id(5, 0.0)
    .apply_filter_id(12, 0.0)
    .apply_filter_id(8, 0.0)
    .apply_filter_id(16, 5.0)
  let copied = source.apply_pipeline(pipeline)
  assert_bytes_eq(copied.data, expected.data)
  assert_bytes_eq(source.data, before.data)
  let mutable = source.copy()
  ignore(mutable.apply_pipeline_in_place(pipeline))
  assert_bytes_eq(mutable.data, expected.data)
  assert_bytes_eq(source.data, before.data)
}

///|
test "in-place mixed pipeline matches legacy neighborhood filters byte for byte" {
  let source = in_place_fixture(6, 4)
  let before = source.copy()
  let pipeline = @pixelforge.Pipeline::new()
    .append(Brightness(9))
    .append(Blur)
    .append(FlipHorizontal)
    .append(Sharpen)
    .append(Sepia)
    .append(Median)
    .append(FlipVertical)
    .append(Posterize(5))
  let expected = source
    .apply_filter_id(2, 9.0)
    .apply_filter_id(4, 0.0)
    .apply_filter_id(14, 0.0)
    .apply_filter_id(5, 0.0)
    .apply_filter_id(9, 0.0)
    .apply_filter_id(12, 0.0)
    .apply_filter_id(15, 0.0)
    .apply_filter_id(16, 5.0)
  let copied = source.apply_pipeline(pipeline)
  assert_bytes_eq(copied.data, expected.data)
  assert_bytes_eq(source.data, before.data)
  let mutable = source.copy()
  ignore(mutable.apply_pipeline_in_place(pipeline))
  assert_bytes_eq(mutable.data, expected.data)
  assert_bytes_eq(source.data, before.data)
}

///|
test "empty in-place pipeline is an identity while apply remains a copy" {
  let source = in_place_fixture(3, 2)
  let before = source.copy()
  let mutable = source.copy()
  ignore(mutable.apply_pipeline_in_place(@pixelforge.Pipeline::new()))
  assert_bytes_eq(mutable.data, before.data)
  let copied = source.apply_pipeline(@pixelforge.Pipeline::new())
  assert_bytes_eq(copied.data, before.data)
  copied.set_pixel(0, 0, b'\x00', b'\x00', b'\x00', b'\x00')
  assert_bytes_eq(source.data, before.data)
}

///|
test "in-place dispatch preserves defaults identities and unknown ids" {
  let source = in_place_fixture(4, 3)
  let cases = [
    (0, 0.0),
    (1, 0.0),
    (2, 0.0),
    (2, -255.0),
    (2, 255.0),
    (3, 0.0),
    (3, 1.0),
    (3, 3.0),
    (9, 0.0),
    (10, 0.0),
    (11, 1.0),
    (12, 0.0),
    (13, 0.0),
    (14, 0.0),
    (15, 0.0),
    (16, 1.0),
    (16, 256.0),
    (17, 0.0),
    (17, 0.1),
    (18, 0.0),
    (18, 2.0),
    (20, 0.0),
    (21, 0.0),
    (22, 0.0),
    (999, 0.0),
  ]
  for (id, amount) in cases {
    let expected = source.apply_filter_id(id, amount)
    let mutable = source.copy()
    ignore(mutable.apply_filter_in_place(id, amount))
    assert_bytes_eq(mutable.data, expected.data)
  }
}

///|
test "in-place filters accept empty and single-pixel images" {
  for (width, height) in [(0, 0), (0, 5), (5, 0), (1, 1)] {
    let source = in_place_fixture(width, height)
    for
      (id, amount) in [
        (0, 0.0),
        (4, 0.0),
        (12, 0.0),
        (14, 0.0),
        (15, 0.0),
        (18, 0.5),
      ] {
      let expected = source.apply_filter_id(id, amount)
      let mutable = source.copy()
      ignore(mutable.apply_filter_in_place(id, amount))
      assert_bytes_eq(mutable.data, expected.data)
    }
  }
}

///|
test "in-place scratch pipelines preserve caller buffer identity" {
  let source = in_place_fixture(5, 4)
  let pipeline = @pixelforge.Pipeline::new()
    .append(Brightness(0))
    .append(Contrast(1.0))
    .append(Blur)
    .append(Sharpen)
    .append(Brightness(3))
  let expected = source
    .apply_filter_id(2, 0.0)
    .apply_filter_id(3, 1.0)
    .apply_filter_id(4, 0.0)
    .apply_filter_id(5, 0.0)
    .apply_filter_id(2, 3.0)
  let mutable = source.copy()
  let returned = mutable.apply_pipeline_in_place(pipeline)
  assert_bytes_eq(mutable.data, expected.data)
  returned.set_pixel(0, 0, b'\x01', b'\x02', b'\x03', b'\x04')
  assert_eq(mutable.get_pixel(0, 0).0.to_int(), 1)
  assert_eq(mutable.get_pixel(0, 0).1.to_int(), 2)
  assert_eq(mutable.get_pixel(0, 0).2.to_int(), 3)
  assert_eq(mutable.get_pixel(0, 0).3.to_int(), 4)
}
