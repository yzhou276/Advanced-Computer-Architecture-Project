# Codex Agent Instructions — Fixed-Point Grayscale and Sobel Benchmark

## Project goal
Implement and benchmark the same **640 × 480 RGB-to-grayscale + 3×3 Sobel** pipeline on a Jetson Orin Nano in three modes:
1. **CPU single-threaded** — sequential reference implementation.
2. **CPU multithreaded** — parallelize processing using C++ threads with configurable thread count.
3. **CPU + CUDA** — CPU coordinates input/output and launches CUDA grayscale and Sobel kernels.

Compare these software implementations with the existing **ZedBoard FPGA** streaming design. Prioritize correctness and repeatable architecture measurements. Neural-network recognition is out of scope unless the core comparison is finished.

## Fixed-point correctness — required before optimization
- Define one shared, documented numeric specification for **all** modes: RGB format; grayscale coefficient integers and scale; signedness and bit widths; intermediate widths; rounding/truncation; clipping/saturation; Sobel Gx/Gy kernels; gradient magnitude definition; output scaling; and border policy.
- Match the existing FPGA RTL behavior wherever possible. **Inspect RTL or ask for the missing specification; do not invent FPGA coefficients or claim bit-exact equivalence without verifying them.**
- Use integer/fixed-point arithmetic for the image-processing pipeline, not floating point. Widen intermediates to avoid unintended overflow; document any intentional wraparound or truncation.
- Reuse the same algorithmic definitions and test vectors in CPU single-thread, CPU multithread, and CUDA implementations. Keep implementation-specific concurrency separate from mathematical behavior.
- Verify grayscale, Sobel, and combined outputs against the CPU reference, with exact pixel comparisons where bit-exact matching is expected. Explicitly report any justified tolerance and mismatch counts.
- Specify the Sobel border behavior; do not read beyond image bounds.

## Source layout and documentation
- Use **Doxygen documentation style in every `.h`, `.hpp`, `.cpp`, `.cuh`, and `.cu` file**.
- Each file begins with `@file` and `@brief`; each public function, class, struct, and CUDA kernel has a concise `@brief`, `@param` descriptions, and `@return` where applicable.
- Separate logical code regions with short, readable section comments (for example: configuration, helpers, grayscale, Sobel, kernel launch, timing, validation). Include a **brief purpose comment** before each non-obvious chunk of code. Explain *why* and important constraints, not every line.
- Keep functions focused and names descriptive; avoid duplicated processing math and unnecessary abstractions. Keep comments synchronized with code changes.
- Use existing repository structure and build conventions when present; do not restructure unrelated files.

Example:

```cpp
/**
 * @file sobel_cpu.cpp
 * @brief Fixed-point grayscale and Sobel CPU reference implementation.
 */

// -----------------------------------------------------------------------------
// Sobel processing: compute output pixels using the shared fixed-point rules.
// -----------------------------------------------------------------------------
/**
 * @brief Apply the fixed-point Sobel filter to a grayscale image.
 * @param gray Input grayscale pixels in row-major order.
 * @param output Destination Sobel values in row-major order.
 * @param width Image width in pixels.
 * @param height Image height in pixels.
 */
void sobel_cpu(const uint8_t* gray, uint16_t* output,
               int width, int height);
```

## Implementation guidance
- **Single-thread CPU:** implement clear, deterministic grayscale and Sobel stages first; use this as the software correctness oracle.
- **Multithread CPU:** divide output into non-overlapping rows/tiles. Each thread may read neighboring input rows (Sobel halo), but writes only its assigned output. Avoid data races, unnecessary locking, and thread creation within timed per-frame processing unless explicitly measuring that overhead.
- **CUDA:** use separate grayscale and Sobel kernels initially to permit per-stage timing. Use appropriate global-memory access, bounds checks, and launch error checks. Only add fused kernels or other optimizations as clearly labeled additional variants.
- Keep camera acquisition separate from processing code so fixed-image benchmarks are reproducible before live CSI camera integration.

## Benchmarking and reporting
- Use identical images, resolution, fixed-point rules, and border handling for every implementation.
- Measure **grayscale**, **Sobel**, and **combined pipeline** timings separately. Report CPU single-thread, CPU multithread (including thread count), CUDA kernel-only, host-to-device transfer, device-to-host transfer, and GPU end-to-end time where applicable.
- Use steady-state repeated trials with warmup, and report at least median latency (ms/frame), throughput (frames/s), and test configuration. Distinguish host wall-clock timing from CUDA event timing and synchronize appropriately.
- Do not conflate FPGA **one-pixel-per-clock initiation interval** with first-pixel latency or measured end-to-end frame time. At 640 × 480, 307,200 active pixels require an ideal 3.072 ms at 100 MHz or 1.536 ms at 200 MHz, excluding pipeline fill, blanking, and buffering; these are estimates, not measurements.
- Document Jetson configuration, compiler flags, CPU thread count, GPU clocks/power mode if known, input image format, and whether camera capture is included.

## Agent workflow
1. Inspect existing code, build files, tests, and relevant FPGA RTL before editing.
2. State a short plan and identify unresolved fixed-point specifications.
3. Make minimal, incremental, well-documented changes, starting with correctness.
4. Build and run applicable unit tests and cross-implementation image comparisons.
5. Run benchmarks only in an appropriate hardware environment; never fabricate measurements.
6. Summarize changes, tests run, results, limitations, and next steps.
