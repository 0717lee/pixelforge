// MoonAV1-backed AVIF animation access for the Playground and Node checks.
import {
  avif_animation_decode,
  avif_animation_frame_count,
  avif_animation_frame_info,
  avif_animation_frame_at_timestamp,
  avif_animation_frame_rgba,
} from "./dist/web.js";

function frameInfo(values) {
  if (!values || values.length < 6) return null;
  return {
    index: values[0],
    timestamp: values[1],
    duration: values[2],
    timescale: values[3],
    width: values[4],
    height: values[5],
    delayMs: values[3] > 0 ? Math.floor(values[2] * 1000 / values[3]) : 0,
  };
}

export class AvifAnimation {
  constructor(handle) {
    this.handle = handle;
    this.frameCount = avif_animation_frame_count(handle);
    if (!Number.isInteger(this.frameCount) || this.frameCount < 1) {
      throw new Error("MoonAV1 returned an empty AVIF animation");
    }
    this.frames = Array.from({ length: this.frameCount }, (_, index) => {
      const info = frameInfo(avif_animation_frame_info(handle, index));
      if (!info || info.index !== index) throw new Error("MoonAV1 returned invalid frame metadata");
      return info;
    });
    this.width = this.frames[0].width;
    this.height = this.frames[0].height;
    this.timescale = this.frames[0].timescale;
    this.duration = this.frames.reduce((sum, frame) => sum + frame.duration, 0);
    this.durationMs = this.frames.reduce((sum, frame) => sum + frame.delayMs, 0);
  }

  static decode(data) {
    const handle = avif_animation_decode(data);
    return handle ? new AvifAnimation(handle) : null;
  }

  framePixels(index) {
    if (!Number.isInteger(index) || index < 0 || index >= this.frameCount) return null;
    return avif_animation_frame_rgba(this.handle, index);
  }

  frameAtTimestamp(timestamp) {
    if (!Number.isInteger(timestamp) || timestamp < 0) return null;
    return frameInfo(avif_animation_frame_at_timestamp(this.handle, timestamp));
  }
}

export class AnimationPlayer {
  constructor(animation, onFrame, {
    setTimer = (callback, delay) => setTimeout(callback, delay),
    clearTimer = (id) => clearTimeout(id),
  } = {}) {
    if (!(animation instanceof AvifAnimation)) throw new TypeError("AnimationPlayer expects an AvifAnimation");
    if (typeof onFrame !== "function") throw new TypeError("AnimationPlayer expects an onFrame callback");
    this.animation = animation;
    this.onFrame = onFrame;
    this.setTimer = setTimer;
    this.clearTimer = clearTimer;
    this.index = 0;
    this.playing = false;
    this.timer = null;
  }

  select(index, { emit = true } = {}) {
    if (!Number.isInteger(index) || index < 0 || index >= this.animation.frameCount) return false;
    this.index = index;
    if (emit) this.onFrame(index, this.animation.frames[index]);
    return true;
  }

  next() {
    return this.select((this.index + 1) % this.animation.frameCount);
  }

  previous() {
    return this.select((this.index - 1 + this.animation.frameCount) % this.animation.frameCount);
  }

  seekTimestamp(timestamp) {
    const info = this.animation.frameAtTimestamp(timestamp);
    return info ? this.select(info.index) : false;
  }

  schedule() {
    if (!this.playing) return;
    const delay = Math.max(1, this.animation.frames[this.index].delayMs);
    this.timer = this.setTimer(() => {
      this.timer = null;
      if (!this.playing) return;
      this.next();
      this.schedule();
    }, delay);
  }

  play() {
    if (this.playing) return;
    this.playing = true;
    this.schedule();
  }

  pause() {
    this.playing = false;
    if (this.timer !== null) this.clearTimer(this.timer);
    this.timer = null;
  }

  toggle() {
    if (this.playing) this.pause();
    else this.play();
  }

  dispose() {
    this.pause();
  }
}
