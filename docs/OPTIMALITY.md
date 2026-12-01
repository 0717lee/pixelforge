# Horizontal flip optimality

## Claim

For an image of width `W` and height `H`, PixelForge's out-of-place
`Image::flip_horizontal` is asymptotically optimal in time and output space
under the materialized-output model defined below.

## Contract and model

- The source is an immutable RGBA buffer `S` with `4WH` bytes.
- The result is an independently allocated, fully materialized RGBA buffer
  `D` with `4WH` bytes. It is not a lazy view and does not alias `S`.
- For every pixel `(x, y)` and channel `c in {0,1,2,3}`:

  `D[4(yW + x) + c] = S[4(yW + (W - 1 - x)) + c]`

- Time is measured by byte writes to the materialized output. Allocation,
  index arithmetic and source reads are unit-cost operations. Space is the
  number of bytes required for the returned buffer.

## Lower bound

Let `B = 4WH`. A correct implementation must produce `B` output bytes.
For each output position, an adversary may choose the corresponding source
byte independently of every other position. If an implementation omits a write
to any output position, that position retains an arbitrary initial value and
the result is incorrect for some input. Therefore every output byte must be
written at least once:

`T(W,H) = Omega(B) = Omega(WH)`

The returned buffer itself contains `B` bytes, so output space is also
`Omega(B)`.

## Matching implementation

`Image::flip_horizontal` allocates a fresh `Image` and visits every pixel
exactly once. Its inner loop writes R, G, B and A, for exactly `4WH` channel
writes. All index calculations are constant-time per pixel. Hence:

`T(W,H) = Theta(WH)`, `OutputSpace(W,H) = Theta(WH)`

`Image::new` also zero-initializes the fresh buffer before the channel writes.
That adds at most one additional linear pass and does not change the Theta
bound. The implementation therefore meets the lower bound asymptotically.

## Edge cases

- If `W = 0` or `H = 0`, then `B = 0`; the loops perform no pixel writes and
  the lower bound is zero.
- If `W = 1`, every pixel maps to itself, but the independent materialized
  output still requires `4H` writes under this contract.
- The source-preservation and non-aliasing assumptions are covered by
  `transform_test.mbt`.

## Scope

This proof establishes asymptotic optimality for the specified operation and
model. It does not claim minimum wall-clock time, optimal constant factors,
cache behavior, SIMD throughput, allocation cost, or optimality of the in-place
flip, vertical flip, pipelines, or any other operation.
