#!/usr/bin/env node
// Exercise the same MoonAV1 animation binding used by the Playground without
// relying on browser image decoding or playback.
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import { AvifAnimation, AnimationPlayer } from "../web/avif-animation.js";

const bytes = new Uint8Array(await readFile(new URL("../assets/avif/animation.avif", import.meta.url)));
const animation = AvifAnimation.decode(bytes);
assert.ok(animation, "animated AVIF must decode through MoonAV1");
assert.equal(animation.frameCount, 2);
assert.equal(animation.width, 2);
assert.equal(animation.height, 2);
assert.deepEqual(animation.frames.map((frame) => frame.delayMs), [1000, 1000]);
assert.equal(animation.durationMs, 2000);

for (let index = 0; index < animation.frameCount; index++) {
  const pixels = animation.framePixels(index);
  assert.ok(pixels instanceof Uint8Array);
  assert.equal(pixels.length, animation.width * animation.height * 4);
  const alpha = index === 0 ? 255 : 128;
  for (let offset = 3; offset < pixels.length; offset += 4) assert.equal(pixels[offset], alpha);
}

for (const [timestamp, index] of [[0, 0], [999, 0], [1000, 1], [1999, 1], [2000, 0], [3456, 1]]) {
  assert.equal(animation.frameAtTimestamp(timestamp).index, index);
}
assert.equal(animation.frameAtTimestamp(-1), null);
assert.equal(animation.framePixels(-1), null);
assert.equal(animation.framePixels(2), null);
assert.equal(AvifAnimation.decode(Uint8Array.of(0, 0, 0, 0)), null);

const scheduled = [];
const canceled = [];
let timerId = 0;
const seen = [];
const player = new AnimationPlayer(animation, (index) => seen.push(index), {
  setTimer(callback, delay) {
    scheduled.push({ callback, delay });
    return ++timerId;
  },
  clearTimer(id) {
    canceled.push(id);
  },
});
assert.equal(player.select(0), true);
assert.deepEqual(seen, [0]);
player.play();
assert.equal(player.playing, true);
assert.equal(scheduled[0].delay, 1000);
scheduled.shift().callback();
assert.deepEqual(seen, [0, 1]);
assert.equal(scheduled[0].delay, 1000);
scheduled.shift().callback();
assert.deepEqual(seen, [0, 1, 0]);
player.pause();
assert.deepEqual(canceled, [3]);
assert.equal(player.playing, false);
assert.equal(player.next(), true);
assert.equal(player.index, 1);
assert.equal(player.previous(), true);
assert.equal(player.index, 0);
assert.equal(player.seekTimestamp(1000), true);
assert.equal(player.index, 1);
assert.equal(player.seekTimestamp(-1), false);
player.dispose();

console.log("OK AVIF animation: MoonAV1 frames, timing, alpha, looping, selection and playback scheduling");
