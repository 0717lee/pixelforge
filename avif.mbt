///|
/// Decodes the primary AVIF image to owned RGBA8 pixels using MoonAV1 0.2.3.
/// Supports the decoder's still-image, alpha and grid paths on js, wasm-gc
/// and native. Use `avif_decode_animation` for animated sequences.
/// Returns None for invalid, unsupported or resource-limited input.
pub fn avif_decode(data : Array[Byte]) -> Image? {
  match @moonav1.avif_decode_rgba(data) {
    Some(image) =>
      Some(Image::from_bytes(image.width, image.height, image.data))
    None => None
  }
}

///|
/// One decoded AVIF animation frame. Timing values use the animation's
/// `timescale` units per second; `image` is owned straight RGBA8 data.
pub struct AvifAnimationFrame {
  index : Int
  timestamp : Int
  duration : Int
  timescale : Int
  image : Image
}

///|
/// A fully decoded AVIF animation in presentation order. Frames own their
/// pixels independently of the input and of one another.
pub struct AvifAnimation {
  timescale : Int
  frames : Array[AvifAnimationFrame]
}

///|
/// Decodes every frame of an AVIF animation through MoonAV1, including
/// auxiliary alpha tracks. Returns None for static, invalid, unsupported or
/// resource-limited input.
pub fn avif_decode_animation(data : Array[Byte]) -> AvifAnimation? {
  match @moonav1.avif_decode_animation(data) {
    Some(decoded) => {
      let frames : Array[AvifAnimationFrame] = []
      for frame in decoded.frames {
        frames.push({
          index: frame.index,
          timestamp: frame.timestamp,
          duration: frame.duration,
          timescale: frame.timescale,
          image: Image::from_bytes(
            frame.image.width,
            frame.image.height,
            frame.image.data,
          ),
        })
      }
      Some({ timescale: decoded.timescale, frames, })
    }
    None => None
  }
}

///|
/// Decodes an animation and returns the frame visible at `timestamp`.
/// Playback loops at the track duration; negative timestamps return None.
pub fn avif_decode_animation_frame(
  data : Array[Byte],
  timestamp : Int,
) -> Image? {
  match avif_decode_animation(data) {
    Some(animation) =>
      animation.frame_at_timestamp(timestamp).map(frame => frame.image)
    None => None
  }
}

///|
/// Number of frames in the animation.
pub fn AvifAnimation::frame_count(self : AvifAnimation) -> Int {
  self.frames.length()
}

///|
/// Selects a frame by zero-based index without decoding again.
pub fn AvifAnimation::frame_at(
  self : AvifAnimation,
  index : Int,
) -> AvifAnimationFrame? {
  if index < 0 || index >= self.frames.length() {
    None
  } else {
    Some(self.frames[index])
  }
}

///|
/// Total duration in timescale units.
pub fn AvifAnimation::duration(self : AvifAnimation) -> Int {
  let mut total = 0
  for frame in self.frames {
    total += frame.duration
  }
  total
}

///|
/// Checked total used by timestamp selection. MoonAV1 durations are positive
/// and their sum must fit in the signed 32-bit timeline range.
fn AvifAnimation::checked_duration(self : AvifAnimation) -> Int64? {
  let mut total = 0L
  for frame in self.frames {
    let duration = frame.duration.to_int64()
    if duration <= 0L || duration > 0x7FFFFFFFL - total {
      return None
    }
    total += duration
  }
  Some(total)
}

///|
/// Selects the frame visible at a media timestamp, looping at the track
/// duration. Negative timestamps, empty animations, nonpositive frame
/// durations, timeline accumulation overflow and frame-end overflow return None.
pub fn AvifAnimation::frame_at_timestamp(
  self : AvifAnimation,
  timestamp : Int,
) -> AvifAnimationFrame? {
  if timestamp < 0 || self.timescale <= 0 || self.frames.length() == 0 {
    return None
  }
  let total = match self.checked_duration() {
    Some(value) => value
    None => return None
  }
  if total <= 0L {
    return None
  }
  let t = timestamp.to_int64() % total
  for frame in self.frames {
    let end = frame.timestamp.to_int64() + frame.duration.to_int64()
    if end > 0x7FFFFFFFL {
      return None
    }
    if t < end {
      return Some(frame)
    }
  }
  None
}

///|
/// Frame duration in milliseconds, rounded down.
pub fn AvifAnimationFrame::delay_ms(self : AvifAnimationFrame) -> Int {
  if self.timescale <= 0 {
    0
  } else {
    (self.duration.to_int64() * 1000L / self.timescale.to_int64()).to_int()
  }
}
