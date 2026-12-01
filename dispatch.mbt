fn resolve_filter(filter_id : Int, amount : Double) -> (Int, Double) {
  match filter_id {
    10 => (10, if amount.to_int() <= 0 { 128.0 } else { amount })
    11 => (11, if amount.to_int() < 2 { 8.0 } else { amount })
    16 => (16, if amount.to_int() < 2 { 4.0 } else { amount })
    17 => (17, if amount <= 0.0 { 2.2 } else { amount })
    18 => (18, if amount <= 0.0 { 0.5 } else { amount })
    20 => (20, if amount.to_int() <= 0 { 100.0 } else { amount })
    _ => (filter_id, amount)
  }
}

///|
/// Applies a filter selected by a numeric id. This single dispatch table is
/// shared by every host binding — the js browser binding, the linear-memory
/// wasm binding, and the native CLI — so they can never drift apart.
///
/// | id | filter | `amount` |
/// |----|--------|----------|
/// | 0 | grayscale | — |
/// | 1 | invert | — |
/// | 2 | brightness | delta (−255..255) |
/// | 3 | contrast | factor (0.0..3.0) |
/// | 4 | gaussian blur | — |
/// | 5 | sharpen | — |
/// | 6 | emboss | — |
/// | 7 | laplacian edges | — |
/// | 8 | sobel edges | — |
/// | 9 | sepia | — |
/// | 10 | threshold | level (default 128) |
/// | 11 | pixelate | block size (default 8) |
/// | 12 | median denoise | — |
/// | 13 | histogram equalize | — |
/// | 14 | flip horizontal | — |
/// | 15 | flip vertical | — |
/// | 16 | posterize | levels (default 4) |
/// | 17 | gamma | gamma value (default 2.2) |
/// | 18 | vignette | strength 0..1 (default 0.5) |
/// | 19 | scharr edges | — |
/// | 20 | canny edges | high threshold (default 100, low = high/2) |
/// | 21 | otsu auto threshold | — |
/// | 22 | floyd–steinberg dither (mono) | — |
pub fn Image::apply_filter_id(
  self : Image,
  filter_id : Int,
  amount : Double,
) -> Image {
  let (filter_id, amount) = resolve_filter(filter_id, amount)
  match filter_id {
    0 => self.grayscale()
    1 => self.invert()
    2 => self.brightness(amount.to_int())
    3 => self.contrast(amount)
    4 => self.blur()
    5 => self.sharpen()
    6 => self.emboss()
    7 => self.edges()
    8 => self.sobel()
    9 => self.sepia()
    10 => self.threshold(amount.to_int())
    11 => self.pixelate(amount.to_int())
    12 => self.median()
    13 => self.histogram_equalize()
    14 => self.flip_horizontal()
    15 => self.flip_vertical()
    16 => self.posterize(amount.to_int())
    17 => self.gamma(amount)
    18 => self.vignette(amount)
    19 => self.scharr()
    20 => {
      let high = amount.to_int()
      self.canny(high / 2, high)
    }
    21 => self.otsu()
    22 => self.dither_mono()
    _ => self.copy()
  }
}

///|
/// Copies `other`'s pixels into this image and returns `self`. Both images
/// must have identical geometry; alpha is copied with the color channels.
fn Image::copy_pixels_from(self : Image, other : Image) -> Image {
  if self.width != other.width ||
    self.height != other.height ||
    self.data.length() != other.data.length() {
    abort("Image::copy_pixels_from: image geometry differs")
  }
  for i in 0..<self.data.length() {
    self.data[i] = other.data[i]
  }
  self
}

///|
/// Applies one numeric filter directly to this image's owned pixel buffer.
///
/// Point operations and flips mutate the existing buffer. Neighborhood
/// operations allocate one temporary result and copy it back. Unknown ids and
/// exact identity parameters return `self` unchanged. Use `apply_filter_id`
/// when the source image must remain immutable.
pub fn Image::apply_filter_in_place(
  self : Image,
  filter_id : Int,
  amount : Double,
) -> Image {
  self.apply_filter_owned_or_in_place(filter_id, amount, true)
}

///|
/// Applies one filter to an owned working image. Point operations and flips
/// mutate the current buffer; neighborhood operations return a new image so
/// pipelines can rebind without copying the result back.
fn Image::apply_filter_owned(
  self : Image,
  filter_id : Int,
  amount : Double,
) -> Image {
  self.apply_filter_owned_or_in_place(filter_id, amount, false)
}

///|
fn Image::apply_filter_owned_or_in_place(
  self : Image,
  filter_id : Int,
  amount : Double,
  copy_back : Bool,
) -> Image {
  let (filter_id, amount) = resolve_filter(filter_id, amount)
  if filter_id < 0 ||
    filter_id > 22 ||
    (filter_id == 2 && amount == 0.0) ||
    (filter_id == 3 && amount == 1.0) {
    return self
  }
  match filter_id {
    0 => self.grayscale_in_place()
    1 => self.invert_in_place()
    2 => self.brightness_in_place(amount.to_int())
    3 => self.contrast_in_place(amount)
    9 => self.sepia_in_place()
    10 => self.threshold_in_place(amount.to_int())
    13 => self.histogram_equalize_in_place()
    14 => self.flip_horizontal_in_place()
    15 => self.flip_vertical_in_place()
    16 => self.posterize_in_place(amount.to_int())
    17 => self.gamma_in_place(amount)
    18 => self.vignette_in_place(amount)
    21 => self.otsu_in_place()
    22 => self.dither_mono_in_place()
    _ => {
      let result = self.apply_filter_id(filter_id, amount)
      if copy_back {
        self.copy_pixels_from(result)
      } else {
        result
      }
    }
  }
}
