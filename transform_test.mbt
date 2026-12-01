///|
/// Geometry transform tests on tiny fixtures where every destination pixel can
/// be located by hand.

///|
test "flip_horizontal mirrors columns" {
  let f = gray_image(2, 1, [10, 20]).flip_horizontal()
  assert_eq(f.get_pixel(0, 0).0.to_int(), 20)
  assert_eq(f.get_pixel(1, 0).0.to_int(), 10)
}

///|
test "flip_vertical mirrors rows" {
  let f = gray_image(1, 2, [10, 20]).flip_vertical()
  assert_eq(f.get_pixel(0, 0).0.to_int(), 20)
  assert_eq(f.get_pixel(0, 1).0.to_int(), 10)
}

///|
test "rotate90 turns a row into a column, clockwise" {
  let r = gray_image(2, 1, [10, 20]).rotate90()
  assert_eq(r.width, 1)
  assert_eq(r.height, 2)
  assert_eq(r.get_pixel(0, 0).0.to_int(), 10)
  assert_eq(r.get_pixel(0, 1).0.to_int(), 20)
}

///|
test "double horizontal flip is identity" {
  let img = gray_image(3, 1, [1, 2, 3])
  let back = img.flip_horizontal().flip_horizontal()
  assert_eq(back.get_pixel(0, 0).0.to_int(), 1)
  assert_eq(back.get_pixel(1, 0).0.to_int(), 2)
  assert_eq(back.get_pixel(2, 0).0.to_int(), 3)
}

///|
test "public flips preserve RGBA order without mutating the source" {
  let source = @pixelforge.Image::new(2, 2)
  source.set_pixel(0, 0, b'\x01', b'\x02', b'\x03', b'\x04')
  source.set_pixel(1, 0, b'\x05', b'\x06', b'\x07', b'\x08')
  source.set_pixel(0, 1, b'\x09', b'\x0A', b'\x0B', b'\x0C')
  source.set_pixel(1, 1, b'\x0D', b'\x0E', b'\x0F', b'\x10')
  let before = source.copy()
  let horizontal = source.flip_horizontal()
  assert_eq(horizontal.data, [
    b'\x05', b'\x06', b'\x07', b'\x08', b'\x01', b'\x02', b'\x03', b'\x04', b'\x0D',
    b'\x0E', b'\x0F', b'\x10', b'\x09', b'\x0A', b'\x0B', b'\x0C',
  ])
  let vertical = source.flip_vertical()
  assert_eq(vertical.data, [
    b'\x09', b'\x0A', b'\x0B', b'\x0C', b'\x0D', b'\x0E', b'\x0F', b'\x10', b'\x01',
    b'\x02', b'\x03', b'\x04', b'\x05', b'\x06', b'\x07', b'\x08',
  ])
  assert_eq(source.data, before.data)
  horizontal.set_pixel(0, 0, b'\x01', b'\x02', b'\x03', b'\x04')
  assert_eq(source.data, before.data)
}

///|
test "horizontal flip handles empty and single-pixel materialized outputs" {
  let empty = @pixelforge.Image::new(0, 7).flip_horizontal()
  assert_eq(empty.width, 0)
  assert_eq(empty.height, 7)
  assert_eq(empty.data.length(), 0)
  let single = @pixelforge.Image::new(1, 1)
  single.set_pixel(0, 0, b'\x11', b'\x22', b'\x33', b'\x44')
  let flipped = single.flip_horizontal()
  assert_eq(flipped.get_pixel(0, 0), (b'\x11', b'\x22', b'\x33', b'\x44'))
  flipped.set_pixel(0, 0, b'\x00', b'\x00', b'\x00', b'\x00')
  assert_eq(single.get_pixel(0, 0), (b'\x11', b'\x22', b'\x33', b'\x44'))
}
