# CUDA Basic Processor Development Instructions

## Objective

Implement and maintain the baseline CUDA GPU image-processing implementation for the Jetson Orin Nano computer architecture benchmarking project.

The primary objective is to evaluate GPU SIMT parallelism against the existing serial CPU, manual threading, OpenMP, ARM NEON, and OpenMP + NEON implementations.

This implementation establishes the reference GPU baseline for subsequent CUDA optimization experiments.

## Target Architecture

- NVIDIA Jetson Orin Nano.
- NVIDIA Ampere integrated GPU.
- CUDA compute capability 8.7.
- SIMT execution model.
- 32 threads per warp.
- CPU and GPU share physical system DRAM.
- CUDA C++ programming environment.

Query actual device properties at runtime rather than hardcoding GPU resource assumptions.

## Development Rules

- Read `IMPLEMENTATION_PLAN.md` before implementing major changes.
- Inspect the existing processor implementations and benchmark infrastructure.
- Reuse existing processor interfaces, image formats, algorithms, and utility functions.
- Follow existing repository coding and naming conventions.
- Preserve all existing CPU implementations and benchmark datasets.
- Avoid unnecessary refactoring and code duplication.
- Keep CUDA-specific code isolated from portable CPU implementations.

## Algorithm Requirements

- Preserve the existing RGB888 input format.
- Preserve grayscale coefficients, fixed-point arithmetic, rounding, and saturation behavior.
- Preserve Sobel gradient equations, magnitude calculation, thresholding, and border handling.
- Produce bit-exact outputs against the existing serial CPU reference.
- Do not introduce approximate arithmetic solely to improve GPU performance.

## CUDA Basic Implementation Requirements

- Implement separate grayscale and Sobel CUDA kernels.
- Assign one output pixel to each CUDA thread.
- Use global memory for input, intermediate, and output image buffers.
- Use conventional CUDA thread-block and grid indexing.
- Support configurable thread-block dimensions.
- Ensure adjacent threads access adjacent image locations where possible.
- Handle arbitrary supported image dimensions.
- Prevent out-of-bounds memory accesses and data races.
- Preserve all required dependencies between grayscale and Sobel processing.
- Check CUDA API return values and kernel launch errors.

## Memory Management

- Use `cudaMalloc` and `cudaFree` for GPU buffers.
- Use explicit `cudaMemcpy` operations for CPU–GPU data transfer.
- Preallocate all image buffers before timed benchmark iterations.
- Reuse allocations across trials.
- Do not perform unnecessary CPU–GPU transfers between grayscale and Sobel kernels.
- Keep intermediate grayscale data GPU-resident during combined processing.

## Benchmark Requirements

- Reuse the existing benchmark methodology and command-line conventions.
- Support configurable trial and warmup counts.
- Use CUDA events for GPU kernel execution timing.
- Use synchronized host wall-clock timing for host-to-host processing latency.
- Report grayscale, Sobel, combined kernel, transfer, and total processing latency.
- Report mean and median execution time, processing FPS, and speedup.
- Report latency distribution metrics where supported by the existing benchmark framework.
- Clearly distinguish GPU-resident execution from host-to-host processing.
- Exclude file I/O, allocation, correctness verification, and console output from timed regions.
- Preserve CSV output on stdout and diagnostic logging on stderr.
- Never fabricate benchmark results.

## Experimental Isolation

This implementation is intended to establish the basic GPU SIMT baseline.

Do not introduce:

- Shared-memory tiling.
- Thread coarsening.
- Register tiling.
- Warp shuffle optimizations.
- Kernel fusion.
- CUDA Graphs.
- Asynchronous multistream processing.
- Unified or mapped memory optimizations.
- Tensor Core acceleration.
- Neural network processing.

These techniques belong to subsequent implementation phases.

Normal compiler register allocation, hardware caching, and conventional coalescing-friendly indexing are permitted.

## Validation

- Verify zero grayscale pixel mismatches.
- Verify zero Sobel magnitude mismatches.
- Verify zero edge output mismatches.
- Test image dimensions not evenly divisible by block dimensions.
- Test minimum supported dimensions and boundary conditions.
- Verify CUDA kernel launch and synchronization correctness.
- Use Compute Sanitizer where available.
- Distinguish local build validation from Jetson target-hardware validation.

## Documentation

Document:

- CUDA execution model.
- Thread, warp, block, and grid organization.
- Global-memory access patterns.
- Kernel dependencies.
- Memory allocation and transfer behavior.
- Timing measurement boundaries.
- GPU device properties.
- Build and execution instructions.
- Benchmark output format.
- Known limitations.

At completion of each implementation task, report modified files, implementation decisions, build results, correctness results, limitations, and reproducible benchmark commands.