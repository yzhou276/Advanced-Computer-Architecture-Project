# ARM NEON Processor Development Instructions

## Objective

Implement and maintain ARM NEON SIMD-based grayscale conversion and Sobel edge detection for the Jetson Orin Nano computer architecture benchmarking project.

The primary objective is to evaluate CPU data-level parallelism (DLP) independently and in combination with OpenMP thread-level parallelism (TLP).

## Target Architecture

- NVIDIA Jetson Orin Nano.
- ARM Cortex-A78AE CPU.
- AArch64 instruction set.
- Six CPU cores.
- 128-bit ARM Advanced SIMD (NEON) vector registers.
- Shared-memory CPU execution environment.

## Development Rules

- Read `IMPLEMENTATION_PLAN.md` before implementing major changes.
- Inspect the existing serial, manual threading, and OpenMP implementations.
- Reuse existing processor interfaces, benchmark utilities, and image buffers.
- Follow existing repository coding and naming conventions.
- Preserve all existing functionality and benchmark datasets.
- Avoid unnecessary refactoring and code duplication.
- Keep platform-specific SIMD implementations isolated from portable reference implementations.

## Algorithm Requirements

- Preserve the existing RGB888 input format.
- Preserve grayscale coefficients, fixed-point arithmetic, rounding, and saturation behavior.
- Preserve Sobel gradient calculations, magnitude, thresholding, and border handling.
- Produce bit-exact results against the serial reference.
- Do not substitute approximate mathematical operations unless explicitly authorized.
- Do not change algorithms solely to improve benchmark performance.

## NEON Implementation Requirements

- Use ARM NEON intrinsics provided by `<arm_neon.h>`.
- Use 128-bit SIMD operations where appropriate.
- Use widening arithmetic when intermediate values exceed the input element width.
- Prevent arithmetic overflow and unintended signed or unsigned conversions.
- Exploit contiguous memory access and interleaved RGB888 loads.
- Exploit overlapping neighboring pixels for Sobel filtering.
- Handle vector tails using scalar fallback or another verified safe approach.
- Support image widths that are not multiples of the SIMD vector width.
- Prevent out-of-bounds memory accesses.
- Avoid unnecessary memory allocations and intermediate copies.

## Experimental Isolation

Maintain distinct execution configurations for:

- Serial scalar execution.
- Compiler auto-vectorization.
- OpenMP SIMD directives.
- Manual ARM NEON intrinsics.
- Manual threading.
- OpenMP thread-level parallelism.
- OpenMP combined with ARM NEON.

Do not assume that the existing serial implementation is scalar. Inspect compiler optimization settings and generated assembly.

Keep compiler settings consistent wherever possible and document any intentional differences.

Verify actual SIMD instruction generation before describing an implementation as vectorized.

## OpenMP and NEON Integration

- Reuse the existing OpenMP implementation where appropriate.
- Support 1–6 participating CPU threads.
- Use static scheduling as the default.
- Prefer the existing shared parallel-region approach for combined processing.
- Assign independent output regions to participating threads.
- Preserve required synchronization between grayscale and Sobel processing.
- Prevent overlapping output writes and data races.

## Benchmark Requirements

- Reuse the existing CPU benchmark framework.
- Preserve the existing timing methodology.
- Support configurable trial and warmup counts.
- Measure grayscale, Sobel, and combined processing latency.
- Report mean latency, median latency, FPS, speedup, and parallel efficiency.
- Report both serial-relative speedup and implementation-relative scaling speedup.
- Exclude file I/O, console printing, memory allocation, and correctness verification from timed processing regions.
- Use identical input data and equivalent measurement boundaries across implementations.
- Record compiler flags, CPU thread count, SIMD implementation, and scheduling policy.
- Never fabricate benchmark results.

## Validation

- Verify zero grayscale pixel mismatches.
- Verify zero Sobel magnitude mismatches.
- Verify zero edge output mismatches.
- Test image dimensions that are not divisible by vector width or thread count.
- Test minimum supported image dimensions and border conditions.
- Verify safe memory access and arithmetic behavior.
- Inspect generated assembly for NEON instructions.
- Distinguish local correctness testing from target-hardware performance testing.

## Scope Restrictions

- Do not introduce CUDA acceleration during this implementation phase.
- Do not modify the FPGA implementation.
- Do not introduce neural network processing.
- Do not introduce unrelated image-processing optimizations.
- Do not overwrite existing benchmark results.

## Documentation

Document:

- SIMD architecture and vector lane organization.
- Grayscale and Sobel vectorization strategies.
- Fixed-point arithmetic and intermediate bit widths.
- Memory access patterns.
- Vector-tail and border handling.
- Compiler settings and assembly verification.
- Benchmark methodology and execution commands.
- Implementation limitations.

At the completion of each implementation task, report:

- Modified and newly created files.
- Architectural and implementation decisions.
- Build and correctness test results.
- Remaining limitations.
- Commands for reproducing the benchmarks.