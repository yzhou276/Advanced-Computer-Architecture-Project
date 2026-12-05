
# Agent Instructions — CPU Fixed-Point Sobel Edge Detection

## Project Objective

Implement and benchmark a fixed-point image-processing pipeline
based on the MATLAB reference:

`sobel_test_using_python_compressed_image.m`

Develop three CPU implementations:
1. Single-threaded C++ reference
2. Multithreaded C++ using std::thread
3. Multithreaded C++ using OpenMP

The implementations must perform identical grayscale conversion
and Sobel edge detection. Only execution parallelism should differ.

The project will later compare these results against FPGA and CUDA.

## Reference Algorithm

### Input
- Resolution: 640 x 480
- Format: RGB888
- Layout: Interleaved RGB, row-major
- Input file: rgb888_640_480_raw.raw

### Grayscale
- Input channels: unsigned 8-bit
- Formula: gray = (77*R + 150*G + 29*B) >> 8
- Intermediate sum: unsigned 16-bit
- Output: unsigned 8-bit
- Use integer arithmetic, not floating point.

### Sobel
Use the following 3x3 kernels:

Gx:
    -1  0  +1
    -2  0  +2
    -1  0  +1

Gy:
    +1  +2  +1
     0   0   0
    -1  -2  -1

- Signed gradient width: 11 bits
- Unsigned magnitude width: 12 bits
- Magnitude: abs(Gx) + abs(Gy)
- Output: uint8_t(magnitude >> 4)
- Border: Zero-fill the outer one-pixel border.
- Optional threshold: magnitude > 200.

Use int32_t for intermediate signed calculations.
Verify the numerical ranges before narrowing values.

All implementations must be bit-exact.

## Code Organization

Current structure:

src/
  cpu/
    sobel_cpu.cpp
    sobel_cpu_threaded.cpp
  main.cpp

include/
  fixed_point.hpp
  raw_input.hpp
  sobel_cpu.hpp
  sobel_cpu_threaded.hpp
tests/
benchmarks/

Keep shared algorithms and interfaces in common files where useful.

Do not duplicate input/output or benchmark functionality unnecessarily.

## C++ Documentation Standards

Use Doxygen documentation for all C++ source and header files.

Every file must contain:
- @file
- @brief
- Optional @details describing its purpose

Document public functions with:
- @brief
- @param
- @return, where applicable
- @note for important assumptions

Divide each source file into logical sections with brief comments:

// ============================================================================
// Configuration and Constants
// ============================================================================

// ============================================================================
// Helper Functions
// ============================================================================

// ============================================================================
// Processing Implementation
// ============================================================================

// ============================================================================
// Entry Point
// ============================================================================

Comment the purpose of each major code block.
Avoid commenting every individual statement.

Keep functions small and readable.

## Phase 1 — Single-Threaded CPU

Implement the baseline first.

Tasks:
1. Load and validate RGB888 input.
2. Convert RGB to grayscale using integer arithmetic.
3. Implement the 3x3 Sobel operation.
4. Generate the unsigned 8-bit Sobel magnitude image.
5. Save grayscale and Sobel results as raw files.
6. Compare results against MATLAB reference outputs.

Requirements:
- Use sequential loops.
- Avoid OpenMP, threads, and CUDA.
- Prioritize numerical correctness and readability.
- Keep grayscale and Sobel callable independently.
- Do not optimize before validating correctness.

Completion criteria:
- Exact output dimensions and file sizes.
- Bit-exact agreement with MATLAB golden outputs.
- No unexpected arithmetic overflow.
- Successful build and execution.

## Phase 2 — std::thread Multithreading

Implement a multithreaded CPU version using the same algorithms.

Parallelization:
- Partition output image rows among worker threads.
- Assign each worker a non-overlapping output region.
- All threads may read immutable input data.
- Each thread writes only to its assigned output rows.
- Sobel workers must access neighboring input rows safely.
- Do not partition Sobel input into isolated chunks that
  lose required neighboring pixels.

Requirements:
- Use std::thread.
- Support configurable thread count.
- Handle thread counts exceeding available image rows.
- Avoid mutexes in independent pixel-processing loops.
- Avoid unnecessary memory copies.
- Join all worker threads before consuming results.

Completion criteria:
- Bit-exact match with single-threaded CPU output.
- Deterministic output across repeated executions.
- No data races or out-of-bounds accesses.
- Performance measurements for multiple thread counts.

## Phase 3 — OpenMP Multithreading

Implement an OpenMP version using the same shared arithmetic.

Requirements:
- Use #pragma omp parallel for where appropriate.
- Parallelize outer row loops.
- Use appropriate private/local variables.
- Ensure output pixels are written independently.
- Support configurable OpenMP thread count.
- Disable dynamic thread adjustment for controlled benchmarks.
- Avoid nested parallel regions unless justified.

Completion criteria:
- Bit-exact match with the single-threaded CPU baseline.
- Correctness across different thread counts.
- No data races.
- Reproducible benchmark results.

Do not introduce SIMD directives or change arithmetic as
part of the initial OpenMP implementation.

## Phase 4 — Benchmarking

Benchmark these stages separately:
1. RGB to grayscale
2. Sobel processing
3. Combined grayscale and Sobel pipeline

Measure:
- Single-thread CPU latency
- std::thread CPU latency
- OpenMP CPU latency
- Frames per second
- Speedup relative to single-thread CPU
- Parallel efficiency

Speedup = T_serial / T_parallel

Efficiency = Speedup / thread_count

Benchmark requirements:
- Use std::chrono::steady_clock for timing.
- Use the same input image for every implementation.
- Exclude file I/O from compute-only measurements.
- Separate thread creation and setup overhead when useful.
- Include a full processing-path measurement.
- Warm up before collecting timing data.
- Perform multiple measured iterations.
- Report median and average latency.
- Keep input data and compiler settings consistent.
- Prevent unused computations from being optimized away.
- Record CPU model, compiler flags, thread count,
  image resolution, and build configuration.

Save results in CSV format.

Do not claim performance improvements without measurements.

## Phase 5 — Correctness Testing

Compare:
- MATLAB reference vs. single-thread CPU
- Single-thread CPU vs. std::thread
- Single-thread CPU vs. OpenMP

Required test cases:
- Original 640x480 RGB888 image
- All-black image
- All-white image
- Constant grayscale image
- Horizontal and vertical edge patterns
- Small images for boundary testing
- Multiple CPU thread counts

Verify:
- Grayscale output
- Sobel magnitude output
- Border handling
- Maximum absolute pixel difference
- Number of mismatched pixels

Required result for validated implementations:
- Maximum difference = 0
- Mismatched pixels = 0

## Phase 6 — Performance Analysis

After correctness validation:

1. Compare serial and parallel CPU performance.
2. Measure thread scaling.
3. Identify synchronization and thread-creation overhead.
4. Investigate memory bandwidth and cache behavior.
5. Explain cases where additional threads do not improve speed.
6. Compare these results with the existing FPGA pipeline.

Keep mathematical equivalence when optimizing.

Optional improvements:
- Persistent worker threads
- Cache-aware row partitioning
- Compiler vectorization analysis
- SIMD optimizations

Perform optimizations separately from the baseline experiments.

## Agent Development Workflow

Follow these steps for every implementation phase:

1. Inspect the MATLAB reference and existing C++ code.
2. Identify the required files and interfaces.
3. Describe the proposed implementation briefly.
4. Implement one development phase at a time.
5. Apply Doxygen documentation and code-section comments.
6. Compile with appropriate compiler warnings.
7. Execute correctness tests.
8. Run relevant benchmarks only after correctness passes.
9. Summarize changes, test results, and limitations.

Do not proceed to the next phase if correctness tests fail.

Never silently change:
- Fixed-point coefficients
- Arithmetic shifts
- Sobel kernel coefficients
- Magnitude calculation
- Border behavior
- Input pixel layout

Do not add CUDA code during these CPU development phases.

## Final Deliverables

- Single-threaded C++ implementation
- std::thread multithreaded implementation
- OpenMP multithreaded implementation
- Shared image I/O and fixed-point helpers
- Correctness comparison tests
- Benchmark executable
- CSV benchmark results
- Documentation explaining execution and build commands

All implementations must prioritize numerical correctness,
reproducibility, and clear architectural comparisons.
