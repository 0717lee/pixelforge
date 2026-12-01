///|
fn timing_animation(first : Int, second : Int) -> AvifAnimation {
  let image = Image::new(1, 1)
  {
    timescale: 1000,
    frames: [
      {
        index: 0,
        timestamp: 0,
        duration: first,
        timescale: 1000,
        image,
      },
      {
        index: 1,
        timestamp: first,
        duration: second,
        timescale: 1000,
        image: image.copy(),
      },
    ],
  }
}

///|
test "animation timestamp selection validates every duration and accumulated total" {
  let valid = timing_animation(1000, 1000)
  assert_eq(valid.frame_at_timestamp(1000).unwrap().index, 1)
  assert_true(timing_animation(0, 1000).frame_at_timestamp(0) is None)
  assert_true(timing_animation(-500, 1000).frame_at_timestamp(0) is None)
  assert_true(timing_animation(1000, 0).frame_at_timestamp(0) is None)
  assert_true(timing_animation(0x7FFFFFFF, 1).frame_at_timestamp(0) is None)
}

///|
test "animation timestamp selection rejects frame end overflow with valid total duration" {
  let animation = timing_animation(1000, 1000)
  animation.frames[1] = { ..animation.frames[1], timestamp: 0x7FFFFFFF }
  assert_eq(animation.duration(), 2000)
  assert_true(animation.frame_at_timestamp(1000) is None)
}
