#!/usr/bin/env node
// Reproducible host-side benchmark; no image I/O, canvas or Worker transport.
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import os from "node:os";
import { apply_filter, apply_pipeline, apply_pipeline_in_place } from "../web/dist/web.js";
import { WasmPipeline } from "../web/wasm-pipeline.js";

const width = 512, height = 512, warmup = 5, samples = 20;
const workloads = {
  pointOnly: [
    { id: 0, amount: 0 }, { id: 1, amount: 0 }, { id: 2, amount: 17 },
    { id: 3, amount: 1.25 }, { id: 9, amount: 0 }, { id: 14, amount: 0 },
    { id: 15, amount: 0 }, { id: 16, amount: 5 }, { id: 17, amount: 1.4 },
    { id: 18, amount: 0.65 },
  ],
  neighborhoodHeavy: [
    { id: 2, amount: 9 }, { id: 4, amount: 0 }, { id: 5, amount: 0 },
    { id: 12, amount: 0 }, { id: 8, amount: 0 }, { id: 16, amount: 5 },
  ],
};
const source = Uint8ClampedArray.from({ length: width * height * 4 }, (_, i) => i % 251);
const wasm = new WasmPipeline(await WebAssembly.compile(await readFile(new URL("../web/dist/wasmcore.wasm", import.meta.url))));
const engines = ["jsLegacy", "jsPipeline", "jsInPlace", "wasm"];

function measure(operations) {
  const filterIds = operations.map(op => op.id);
  const amounts = operations.map(op => op.amount);
  const runners = {
    jsLegacy() {
      let pixels = new Uint8ClampedArray(source);
      for (const { id, amount } of operations) pixels = apply_filter(pixels, width, height, id, amount);
      return pixels;
    },
    jsPipeline() {
      return apply_pipeline(new Uint8ClampedArray(source), width, height, filterIds, amounts);
    },
    jsInPlace() {
      const pixels = new Uint8ClampedArray(source);
      apply_pipeline_in_place(pixels, width, height, filterIds, amounts);
      return pixels;
    },
    wasm() { return wasm.apply(new Uint8ClampedArray(source), width, height, operations); },
  };
  const expected = Buffer.from(runners.jsLegacy());
  for (const engine of engines.slice(1)) {
    assert.deepEqual(Buffer.from(runners[engine]()), expected, `${engine} pixels differ from legacy filters`);
  }
  for (let i = 0; i < warmup; i++) { for (const engine of engines) runners[engine](); }
  const timings = Object.fromEntries(engines.map(engine => [engine, []]));
  for (let i = 0; i < samples; i++) {
    // Rotate order to reduce systematic engine bias.
    for (let j = 0; j < engines.length; j++) {
      const engine = engines[(i + j) % engines.length];
      const start = performance.now();
      runners[engine]();
      timings[engine].push(performance.now() - start);
    }
  }
  const results = {};
  for (const [engine, values] of Object.entries(timings)) {
    values.sort((a, b) => a - b);
    results[engine] = {
      medianMs: (values[samples / 2 - 1] + values[samples / 2]) / 2,
      p95Ms: values[Math.ceil(samples * 0.95) - 1],
    };
  }
  return { operations, results };
}

const benchmarks = Object.fromEntries(
  Object.entries(workloads).map(([name, operations]) => [name, measure(operations)]),
);
const manifest = await readFile(new URL("../moon.mod", import.meta.url), "utf8");
console.log(JSON.stringify({
  version: manifest.match(/^version\s*=\s*"([^"]+)"/m)[1],
  node: process.version, platform: `${os.platform()} ${os.release()} ${os.arch()}`, cpu: os.cpus()[0].model,
  width, height, input: "RGBA byte at index i = i % 251", warmup, samples,
  measured: "source copy plus legacy copy-on-write filters, ordinary Pipeline::apply, in-place filters or WASM; excludes decoding, canvas and Worker transport",
  pixelEquality: true, benchmarks, wasmMemoryBytes: wasm.instance.exports.memory.buffer.byteLength,
}, null, 2));
