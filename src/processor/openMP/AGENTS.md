# OpenMP Processor Development Instructions

## Objective

Implement and maintain OpenMP-based grayscale conversion and Sobel edge detection for the Jetson Orin Nano computer architecture benchmarking project.

The primary objective is to evaluate OpenMP thread-level parallelism against serial CPU and manually managed multithreaded CPU implementations.

## Development Rules

- Read `IMPLEMENTATION_PLAN.md` before implementing major changes.
- Inspect and reuse existing processor interfaces and benchmark utilities.
- Follow existing repository coding conventions.
- Preserve existing serial and multithreaded implementations.
- Avoid unnecessary refactoring and code duplication.
- Do not modify existing benchmark datasets.

## Algorithm Requirements

- Preserve RGB888 input and existing grayscale output formats.
- Preserve fixed-point coefficients, rounding, and saturation behavior.
- Preserve Sobel magnitude, thresholding, and border handling.
- All outputs must be bit-exact with the serial reference.

## OpenMP Requirements

- Support 1–6 participating threads.
- Use static scheduling by default.
- Support static, dynamic, and guided scheduling.
- Support separate and combined parallel-region implementations.
- Preserve synchronization between grayscale and Sobel processing.
- Avoid unnecessary locks, atomic operations, and memory allocations.
- Prevent data races and overlapping output writes.
- Record actual participating thread counts.

## Benchmark Requirements

- Reuse the existing benchmark framework.
- Preserve existing timing methodology and compiler optimization settings.
- Support grayscale, Sobel, and combined processing measurements.
- Support configurable trial and warmup counts.
- Exclude file I/O, console output, and correctness verification from timed regions.
- Report mean and median latency, FPS, speedup, and parallel efficiency.
- Use the serial implementation as the common performance reference.
- Clearly document measurement boundaries.
- Never fabricate performance results.

## Scope Restrictions

- Do not introduce manual NEON SIMD optimization.
- Do not introduce explicit OpenMP SIMD directives.
- Do not introduce CUDA acceleration.
- Do not change mathematical algorithms to improve benchmark performance.
- Do not modify unrelated processor implementations unless required for benchmark integration.

## Validation

- Verify zero grayscale, Sobel magnitude, and edge output mismatches.
- Test all supported thread counts.
- Test image dimensions that are not evenly divisible by thread count.
- Build and run available correctness tests.
- Distinguish local testing from Jetson hardware testing.

## Documentation

Update relevant documentation when implementation interfaces, build procedures, benchmark options, or measurement methodologies change.

At the completion of each implementation task, report:

- Modified and newly created files.
- Implementation decisions.
- Build and test results.
- Remaining limitations.
- Commands for reproducing benchmarks.