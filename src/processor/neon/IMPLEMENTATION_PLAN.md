# Implement ARM NEON Data-Level Parallelism

## 1. Objective

Extend the existing Jetson Orin Nano image-processing benchmark to support ARM NEON SIMD acceleration for RGB888-to-grayscale conversion and Sobel edge detection.

Investigate three primary forms of CPU execution:

1. Sequential scalar execution.
2. Data-level parallelism using SIMD.
3. Combined thread-level and data-level parallelism using OpenMP and NEON.

Compare the results against the existing serial, manually multithreaded, and OpenMP processor implementations.

## 2. Implementation Progress

- [x] Inspect existing processor implementations and benchmark framework.
- [x] Review existing compiler optimization flags.
- [x] Determine whether the existing serial implementation is auto-vectorized.
- [x] Establish a controlled scalar reference.
- [x] Implement compiler auto-vectorization benchmark.
- [x] Implement OpenMP SIMD benchmark.
- [x] Implement manual NEON grayscale conversion.
- [x] Implement manual NEON Sobel edge detection.
- [x] Implement scalar tail and border handling.
- [x] Verify fixed-point arithmetic and intermediate bit widths.
- [x] Verify bit-exact output correctness.
- [x] Inspect generated AArch64 assembly.
- [x] Integrate NEON into the existing benchmark framework.
- [x] Implement OpenMP + NEON processing.
- [x] Support 1–6 OpenMP threads.
- [x] Extend CSV benchmark reporting.
- [x] Update build configuration.
- [x] Update README.
- [ ] Validate on Jetson Orin Nano.

Local validation used AArch64 GCC 13.3 and QEMU user-mode emulation.
The full CPU suite passed 4,536 output-plane comparisons with zero mismatches
and zero maximum absolute pixel difference, including under UBSan. A separate
guard-page check passed 1,690 dimension and buffer-placement cases.
Jetson timing and profiling remain pending.

Update this checklist as implementation progresses. Do not mark target-hardware validation complete unless it has actually been performed on the Jetson.

## 3. Existing Project Review

Before modifying source files:

- Inspect the repository structure and processor interfaces.
- Identify existing grayscale and Sobel algorithms.
- Determine image storage layout, pixel representation, intermediate data types, coefficients, and rounding behavior.
- Review border handling and edge thresholding.
- Inspect the existing manual threading and OpenMP implementations.
- Inspect benchmark timing boundaries, command-line arguments, CSV schema, and build configuration.
- Determine whether compiler auto-vectorization is already enabled.

Reuse existing interfaces and utility functions wherever possible.

Do not assume that the existing serial implementation is a true scalar implementation.

## 4. Experimental Configurations

Implement or expose the following execution configurations.

| Configuration | Thread-Level Parallelism | Data-Level Parallelism |
|---|---|---|
| serial_existing | No | Existing compiler behavior |
| scalar_controlled | No | Explicit vectorization disabled |
| auto_vectorized | No | Compiler-generated SIMD |
| omp_simd | No | Compiler-directed SIMD |
| neon | No | Explicit NEON intrinsics |
| manual_thread | Yes | Existing compiler behavior |
| openmp | Yes | Existing compiler behavior |
| openmp_scalar | Yes | Explicit vectorization disabled |
| openmp_neon | Yes | Explicit NEON intrinsics |

Use repository-specific naming conventions where appropriate.

At minimum, implement controlled scalar, auto-vectorized, NEON, and OpenMP + NEON configurations.

Preserve the existing serial and OpenMP benchmark configurations for historical comparison.

## 5. Compiler Auto-Vectorization

Investigate compiler-generated SIMD instructions before writing manual intrinsics.

Compare optimized scalar and auto-vectorized builds.

Suggested GCC scalar configuration:

```bash
-O3 -fno-tree-loop-vectorize -fno-tree-slp-vectorize
```

Suggested auto-vectorized configuration:

```bash
-O3 -mcpu=cortex-a78ae -ftree-vectorize
```

Generate compiler vectorization reports:

```bash
-fopt-info-vec-optimized
-fopt-info-vec-missed
```

Verify compiler support for the target CPU flag before using it.

Use equivalent target architecture and optimization settings for controlled comparisons, changing vectorization settings only where necessary.

Prefer separate translation units or equivalent isolated build configurations to avoid unintentionally changing optimization behavior in unrelated implementations.

Document:

- Which loops are successfully vectorized.
- Which loops fail to vectorize.
- Compiler-reported reasons for failed vectorization.
- Generated SIMD instructions.
- Performance differences.

## 6. OpenMP SIMD Directives

Implement compiler-directed SIMD processing using:

```cpp
#pragma omp simd
```

Apply SIMD directives to independent grayscale pixel loops and independent Sobel output-pixel loops where valid.

For Sobel, preserve neighboring-pixel read dependencies and independent output writes.

Do not assert alignment, aliasing, or independence guarantees that the existing interfaces cannot satisfy.

Verify that SIMD directives generate vector instructions.

Compare OpenMP SIMD against ordinary compiler auto-vectorization and manual NEON intrinsics.

This configuration should not create additional CPU threads.

## 7. Manual NEON Grayscale Implementation

Implement RGB888-to-grayscale conversion using ARM NEON intrinsics.

Include:

```cpp
#include <arm_neon.h>
```

### 7.1 Interleaved RGB888 Loading

RGB888 input contains interleaved color components:

```text
R0 G0 B0 R1 G1 B1 R2 G2 B2 ...
```

Investigate:

```cpp
uint8x16x3_t rgb = vld3q_u8(input);
```

A complete vector load consumes 48 bytes and deinterleaves 16 RGB pixels into three 128-bit vectors.

```text
R vector: R0 R1 ... R15
G vector: G0 G1 ... G15
B vector: B0 B1 ... B15
```

### 7.2 Vector Arithmetic

Preserve the exact grayscale equation implemented in the existing serial reference.

Investigate suitable intrinsics, including:

```cpp
vmull_u8()
vmlal_u8()
vmull_high_u8()
vmlal_high_u8()
vshrn_n_u16()
vcombine_u8()
vst1q_u8()
```

The appropriate intermediate width depends on the existing coefficient values and rounding behavior.

For example, a fixed-point weighted grayscale calculation may require widening 8-bit color components to 16-bit or 32-bit intermediate values.

Do not assume that 16-bit arithmetic is sufficient without verifying the maximum intermediate result.

### 7.3 Vector Tail Handling

Process complete SIMD vectors first.

Handle any remaining pixels using the existing scalar algorithm.

Do not perform a full vector load when fewer than the required input bytes remain.

Validate widths and image sizes that are not multiples of 8 or 16.

### 7.4 Correctness

Verify:

- RGB channel ordering.
- Grayscale coefficient equivalence.
- Fixed-point intermediate widths.
- Rounding and narrowing behavior.
- Saturation behavior, if applicable.
- Zero grayscale output mismatches.

## 8. Manual NEON Sobel Implementation

Implement SIMD-based Sobel processing using adjacent output pixels as independent SIMD lanes.

### 8.1 Sliding Window Organization

For each output row, use three neighboring grayscale input rows.

```text
Top row:      P00 P01 P02 P03 ...
Middle row:   P10 P11 P12 P13 ...
Bottom row:   P20 P21 P22 P23 ...
```

Each Sobel output pixel uses a 3×3 input window.

Vectorize multiple adjacent output pixels using overlapping vector loads from the three input rows.

Investigate contiguous loads and vector extraction operations where appropriate.

### 8.2 Sobel Gradient Computation

Preserve the existing Sobel gradient equations.

For standard Sobel coefficients:

```text
Gx = (P02 + 2*P12 + P22)
   - (P00 + 2*P10 + P20)

Gy = (P20 + 2*P21 + P22)
   - (P00 + 2*P01 + P02)
```

The sign convention must match the existing implementation.

For unsigned 8-bit grayscale input, each standard Sobel gradient lies between -1020 and +1020.

Use signed intermediate arithmetic with sufficient bit width.

Investigate appropriate widening, addition, subtraction, absolute-value, and shift intrinsics.

### 8.3 Magnitude Calculation

Inspect the existing magnitude computation before implementation.

Possible algorithms include:

```text
abs(Gx) + abs(Gy)
sqrt(Gx*Gx + Gy*Gy)
```

Preserve whichever algorithm is used by the existing serial reference.

Use sufficient intermediate bit widths for squared gradients when applicable.

Do not replace exact magnitude calculations with approximate alternatives merely to simplify SIMD implementation.

If a portion of the magnitude calculation cannot be vectorized efficiently while retaining exact correctness, implement a documented hybrid vector/scalar approach.

### 8.4 Thresholding

Preserve the existing threshold comparison and edge-output format.

Investigate NEON vector comparison and selection intrinsics.

Preserve exact comparison semantics, including greater-than versus greater-than-or-equal behavior.

### 8.5 Border Handling

Preserve existing behavior for:

- First and last image rows.
- First and last image columns.
- Partial SIMD vectors near the right image boundary.
- Small images.

Ensure that all vector loads remain within valid input memory.

### 8.6 SIMD Lane Width

Determine the practical number of Sobel output pixels processed per vector iteration.

A 128-bit register can contain:

- 16 unsigned 8-bit elements.
- 8 signed 16-bit elements.
- 4 signed 32-bit elements.

Document the selected vector width and whether multiple vectors are required for widened arithmetic.

Do not assume that 16 input bytes imply 16 fully computed Sobel outputs per instruction.

## 9. Assembly Verification

Inspect generated AArch64 assembly using compiler assembly output or objdump.

Example:

```bash
g++ -S -O3 -mcpu=cortex-a78ae source.cpp
```

Or:

```bash
objdump -d -C benchmark_cpu_neon
```

Investigate instruction patterns such as:

```text
ld3
ld1
umull
umlal
smull
add
sub
abs
ushr
shrn
xtn
st1
```

Not every instruction is required, and actual generated instructions depend on the implementation and compiler.

Verify that:

- Controlled scalar processing does not use packed SIMD arithmetic in the target processing loops.
- Auto-vectorized processing contains vector instructions where reported.
- Manual NEON processing generates the expected vector arithmetic.
- Unnecessary spills, scalar extraction, and redundant loads are minimized.

Document representative assembly snippets and relate them to the original C++ implementation.

## 10. OpenMP + NEON Implementation

Combine manual NEON vectorization with the existing OpenMP thread-level parallelism.

Use OpenMP to distribute independent image regions across CPU threads.

Each participating thread should execute NEON-vectorized grayscale and Sobel computations within its assigned region.

Support:

```text
1, 2, 3, 4, 5, 6 threads
```

Use static scheduling as the default policy.

Prefer the existing shared parallel-region approach:

```cpp
#pragma omp parallel num_threads(num_threads)
{
    #pragma omp for schedule(static)
    for (...)
    {
        // NEON grayscale processing of assigned rows
    }

    // Required implicit barrier

    #pragma omp for schedule(static)
    for (...)
    {
        // NEON Sobel processing of assigned rows
    }
}
```

Parallelize over rows or appropriately defined vector blocks.

Do not invoke a complete-image NEON processor independently from every OpenMP thread.

Ensure that neighboring grayscale rows are available before Sobel processing begins.

Avoid overlapping output writes and redundant processing.

Preserve the existing OpenMP implementation as a comparison baseline.

## 11. Benchmark Integration

Integrate the implementation with the existing CPU benchmarking framework.

Reuse the existing image:

```text
processor/JWST_first_image_640x480_rgb888.raw
```

Image configuration:

```text
Width: 640
Height: 480
Format: RGB888
Pixels: 307200
```

Support configurable trial counts:

```text
100
500
1000
2000
5000
```

Preserve the default of 10 warmup iterations.

Follow the existing benchmark command-line conventions.

Suggested executable interface:

```bash
./benchmark_cpu_neon \
    processor/JWST_first_image_640x480_rgb888.raw \
    1000 neon 10
```

Suggested additional execution modes:

```text
scalar
auto_vectorized
omp_simd
neon
openmp_neon
all
```

Adapt these modes to the actual benchmark architecture rather than introducing incompatible command-line arguments.

Measure:

- Grayscale latency.
- Sobel latency.
- Combined processing latency.

Use equivalent timing boundaries for all implementations.

Exclude memory allocation, file I/O, console output, and correctness verification from the timed processing region.

## 12. Performance Metrics

Preserve the existing metrics:

- Mean execution time.
- Median execution time.
- Mean-based processing FPS.
- Median-based processing FPS.
- Speedup relative to the existing serial reference.
- Parallel efficiency.

Add controlled scalar-relative SIMD speedup:

```text
DLP speedup = scalar_controlled_time / SIMD_time
```

Add implementation-relative thread scaling:

```text
TLP scaling = implementation_time_1_thread /
              implementation_time_N_threads
```

Add combined TLP + DLP speedup:

```text
Combined speedup = scalar_controlled_time /
                   openmp_neon_time_N_threads
```

Calculate thread scaling efficiency as:

```text
Efficiency (%) = 100 * TLP_scaling / N
```

Do not interpret SIMD vector lane utilization and CPU thread-level efficiency as interchangeable metrics.

For single-thread SIMD implementations, report SIMD speedup rather than describing speedup as thread-level parallel efficiency.

If practical, extend reporting to include:

- Standard deviation.
- Minimum and maximum latency.
- P95 latency.
- P99 latency.
- Optional individual trial measurements.

Clearly distinguish processing-only throughput estimates from measured end-to-end FPS.

## 13. Experimental Methodology

### Experiment A: Single-Core DLP Comparison

Compare:

```text
Controlled scalar
Existing serial
Compiler auto-vectorization
OpenMP SIMD
Manual NEON
```

Use one participating CPU thread.

Compare grayscale, Sobel, and combined processing.

### Experiment B: OpenMP and NEON Scaling

Compare controlled OpenMP scalar, existing OpenMP, and OpenMP + NEON across:

```text
1, 2, 3, 4, 5, 6 threads
```

Use static scheduling and equivalent parallel-region organization.

Report both absolute performance and normalized scaling.

### Experiment C: Trial-Count Sensitivity

Run selected configurations using:

```text
100, 500, 1000, 2000, 5000 trials
```

Use 10 warmup iterations initially.

Compare performance convergence.

### Experiment D: CPU Profiling

If supported by the target platform, collect:

```text
task-clock
cycles
instructions
cache-references
cache-misses
context-switches
cpu-migrations
```

Use `perf stat` or existing profiling infrastructure.

Calculate IPC using measured cycles and instructions.

Determine whether SIMD reduces instruction count, changes IPC, or encounters cache and memory bandwidth limitations.

Do not assume that all ARM performance counters are available.

### Experiment E: Image Resolution Scaling

If time permits, benchmark additional image resolutions using controlled RGB888 inputs.

Investigate whether cache capacity and memory bandwidth limit SIMD or multithreaded performance as image size increases.

Do not use different resolutions for direct architecture speedup comparisons.

## 14. Correctness Verification

Use the existing serial implementation as the functional reference.

Report:

```text
Grayscale pixel mismatches
Sobel magnitude mismatches
Edge output mismatches
```

All equivalent implementations must produce zero mismatches.

Test:

- The standard 640 × 480 JWST image.
- Image widths not divisible by the selected SIMD width.
- Image heights not divisible by the thread count.
- Small valid images.
- Uniform black and white images.
- Maximum-contrast edges.
- Random RGB888 images.

Verify vector tails, border behavior, arithmetic overflow, and output-buffer ownership.

Use sanitizer builds where supported, but do not use sanitizer-enabled builds for performance comparisons.

## 15. CSV Output

Preserve compatibility with the existing CPU and OpenMP benchmark-analysis scripts where possible.

Suggested schema:

```csv
implementation,vectorization,threads,actual_threads,schedule,region,stage,trials,warmups,mean_ms,median_ms,mean_based_fps,median_based_fps,median_speedup,normalized_scaling_speedup,scaling_efficiency_pct
```

Optionally append:

```text
stddev_ms,p95_ms,p99_ms,min_ms,max_ms
```

Record sufficient metadata to distinguish:

- Controlled scalar.
- Compiler auto-vectorization.
- OpenMP SIMD.
- Explicit NEON intrinsics.
- OpenMP + NEON.
- Thread count.
- Compiler flags.
- Benchmark configuration.

Preserve existing benchmark files.

## 16. Build Configuration

Update the existing Makefile or CMake configuration.

Support AArch64 NEON implementations using the existing compiler toolchain.

Use appropriate compiler options, including:

```bash
-O3
-mcpu=cortex-a78ae
-fopenmp
```

Verify compiler and target support.

Do not use ARM32-specific NEON options such as `-mfpu=neon` for AArch64 builds.

Ensure controlled scalar and SIMD builds use equivalent optimization settings except for intentional experimental differences.

On unsupported host architectures, provide a clearly documented conditional build or disable the NEON-specific target.

Do not silently execute a scalar fallback while labeling the result as NEON performance.

## 17. Documentation

Update relevant README files with:

- Implementation overview.
- Target CPU architecture.
- SIMD vector lane organization.
- Grayscale vectorization strategy.
- Sobel vectorization strategy.
- Intermediate arithmetic widths.
- Tail and border handling.
- OpenMP integration.
- Build and execution instructions.
- Compiler vectorization reports.
- Representative assembly output.
- Benchmark methodology.
- CSV reporting format.
- Known limitations.

## 18. Deliverables

Provide:

1. Controlled scalar benchmark configuration.
2. Compiler auto-vectorization benchmark.
3. OpenMP SIMD benchmark.
4. Manual NEON grayscale implementation.
5. Manual NEON Sobel implementation.
6. OpenMP + NEON implementation.
7. Integrated benchmark support.
8. Updated build configuration.
9. Bit-exact correctness verification.
10. Assembly verification.
11. CSV performance reporting.
12. Updated documentation.
13. Summary of modified and newly created files.
14. Commands for reproducing experiments on the Jetson Orin Nano.

Build and validate using the available environment.

If Jetson hardware is unavailable, distinguish local build and correctness validation from target-hardware performance validation.

Do not fabricate benchmark results.

Do not introduce CUDA acceleration or unrelated optimizations during this implementation phase.
