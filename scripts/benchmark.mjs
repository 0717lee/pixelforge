#!/usr/bin/env node
// Reproducible host-side benchmark; no image I/O, canvas or Worker transport.
// Usage: node scripts/benchmark.mjs [--filter id] [--size 512|1024|2048]
import assert from "node:assert/strict";
import { readFile } from "node:fs/promises";
import os from "node:os";
import { apply_filter, apply_pipeline, apply_pipeline_in_place } from "../web/dist/web.js";
import { WasmPipeline } from "../web/wasm-pipeline.js";

function cliOption(name, fallback) {
  const index = process.argv.indexOf(name);
  if (index < 0) return fallback;
  const value = process.argv[index + 1];
  if (value === undefined) throw new Error(`${name} requires a value`);
  return value;
}

const size = Number(cliOption("--size", "512"));
if (![512, 1024, 2048].includes(size)) {
  throw new Error("--size must be one of 512, 1024, 2048");
}
const filterOption = cliOption("--filter", null);
const filterId = filterOption === null ? null : Number(filterOption);
if (filterId !== null && (!Number.isInteger(filterId) || filterId < 0 || filterId > 22)) {
  throw new Error("--filter must be an integer from 0 through 22");
}
const width = size, height = size, warmup = 5, samples = 20;
const gaussianWeights = [1, 2, 1, 2, 4, 2, 1, 2, 1];
const sharpenWeights = [0, -1, 0, -1, 5, -1, 0, -1, 0];

function clampByte(value) {
  return value < 0 ? 0 : value > 255 ? 255 : value;
}

function clampCoord(value, limit) {
  return value < 0 ? 0 : value >= limit ? limit - 1 : value;
}

// Reference copy of the original MoonBit convolution, including its
// row-major double accumulation and truncation order.
function legacyConvolve(src, width, height, kernel) {
  const out = new Uint8ClampedArray(src.length);
  const radius = Math.floor(kernel.size / 2);
  for (let y = 0; y < height; y++) {
    for (let x = 0; x < width; x++) {
      let sumR = 0, sumG = 0, sumB = 0;
      for (let ky = 0; ky < kernel.size; ky++) {
        for (let kx = 0; kx < kernel.size; kx++) {
          const sx = clampCoord(x + kx - radius, width);
          const sy = clampCoord(y + ky - radius, height);
          const weight = kernel.weights[ky * kernel.size + kx];
          const sample = (sy * width + sx) * 4;
          sumR += src[sample] * weight;
          sumG += src[sample + 1] * weight;
          sumB += src[sample + 2] * weight;
        }
      }
      const base = (y * width + x) * 4;
      out[base] = clampByte(Math.trunc(sumR / kernel.divisor + kernel.bias));
      out[base + 1] = clampByte(Math.trunc(sumG / kernel.divisor + kernel.bias));
      out[base + 2] = clampByte(Math.trunc(sumB / kernel.divisor + kernel.bias));
      out[base + 3] = src[base + 3];
    }
  }
  return out;
}

// Reference copy of the original per-channel insertion-sort median.
function legacyMedian(src, width, height) {
  const out = new Uint8ClampedArray(src.length);
  for (let y = 0; y < height; y++) {
    for (let x = 0; x < width; x++) {
      const base = (y * width + x) * 4;
      for (let ch = 0; ch < 3; ch++) {
        const values = new Array(9);
        let k = 0;
        for (let dy = -1; dy < 2; dy++) {
          for (let dx = -1; dx < 2; dx++) {
            const sx = clampCoord(x + dx, width);
            const sy = clampCoord(y + dy, height);
            values[k++] = src[(sy * width + sx) * 4 + ch];
          }
        }
        for (let i = 1; i < 9; i++) {
          const value = values[i];
          let j = i - 1;
          while (j >= 0 && values[j] > value) {
            values[j + 1] = values[j];
            j--;
          }
          values[j + 1] = value;
        }
        out[base + ch] = values[4];
      }
      out[base + 3] = src[base + 3];
    }
  }
  return out;
}

function legacyFilter(src, width, height, id, amount) {
  if (id === 4) {
    return legacyConvolve(src, width, height, { size: 3, weights: gaussianWeights, divisor: 16, bias: 0 });
  }
  if (id === 5) {
    return legacyConvolve(src, width, height, { size: 3, weights: sharpenWeights, divisor: 1, bias: 0 });
  }
  if (id === 12) return legacyMedian(src, width, height);
  return apply_filter(src, width, height, id, amount);
}

const workloads = filterId === null ? {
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
} : {
  singleFilter: [{ id: filterId, amount: 0 }],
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
      for (const { id, amount } of operations) pixels = legacyFilter(pixels, width, height, id, amount);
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
  width, height, singleFilter: filterId, input: "RGBA byte at index i = i % 251", warmup, samples,
  oracle: "original insertion-sort median and double convolution for ids 4, 5 and 12; current single-filter API otherwise",
  measured: "source copy plus legacy copy-on-write filters, ordinary Pipeline::apply, in-place filters or WASM; excludes decoding, canvas and Worker transport",
  pixelEquality: true, benchmarks, wasmMemoryBytes: wasm.instance.exports.memory.buffer.byteLength,
}, null, 2));
