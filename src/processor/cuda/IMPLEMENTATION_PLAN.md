# Implement CUDA Basic GPU Image Processing

## 1. Objective

Extend the existing Jetson Orin Nano image-processing benchmark with a basic CUDA GPU implementation of RGB888-to-grayscale conversion and Sobel edge detection.

The implementation should investigate:

- GPU SIMT execution.
- Massive thread-level parallelism.
- CUDA thread-block and grid organization.
- Global-memory access.
- Thread-block geometry.
- GPU kernel execution latency.
- Kernel launch and synchronization overhead.
- CPU–GPU data-transfer overhead.
- GPU versus optimized CPU performance.

This implementation establishes the baseline for future shared-memory, thread-coarsening, kernel-fusion, and heterogeneous memory experiments.

## 2. Implementation Progress

- [x] Inspect existing repository structure.
- [x] Review existing serial grayscale and Sobel algorithms.
- [x] Review CPU benchmark interfaces and timing methodology.
- [x] Verify CUDA toolchain and target-device support.
- [x] Implement CUDA device-property reporting.
- [x] Implement basic grayscale kernel.
- [x] Implement basic Sobel kernel.
- [x] Implement CUDA processor interface.
- [x] Implement GPU buffer allocation and cleanup.
- [x] Implement explicit host-to-device and device-to-host transfers.
- [x] Implement combined grayscale and Sobel execution.
- [x] Implement configurable thread-block dimensions.
- [x] Implement CUDA event timing.
- [x] Implement synchronized host wall-clock timing.
- [x] Integrate benchmark framework.
- [x] Implement CSV performance reporting.
- [x] Verify bit-exact correctness.
- [ ] Validate memory access and kernel error handling.
- [x] Update build configuration.
- [x] Update README.
- [ ] Validate on Jetson Orin Nano.

NVCC 12.8 cross-built and linked the AArch64 `sm_87` executable.
Local `sm_86` tests on an RTX 3080
reported zero mismatches across 777 stage checks on the two fixture runs,
including synthetic frames. The local timing runs were CSV smoke checks.
Invalid block dimensions were rejected, and partial blocks and image
borders matched the serial output. Compute Sanitizer could not initialize
the WSL GPU debugger. Sanitizer validation, Jetson execution, measurements,
and profiling remain pending.

Update this checklist as implementation progresses.

Do not mark Jetson hardware validation complete unless execution has actually been performed on the target device.

## 3. Existing Project Review

Before modifying files:

- Inspect the existing serial, manual threading, OpenMP, and NEON implementations.
- Identify shared processor interfaces and image data structures.
- Determine the exact grayscale and Sobel mathematical algorithms.
- Inspect image-buffer layout and intermediate data types.
- Inspect magnitude calculation, thresholding, and border handling.
- Review the existing benchmark command-line interface.
- Review existing CSV fields and timing methodology.
- Identify reusable correctness-verification utilities.
- Inspect the existing Makefile or CMake configuration.

Preserve existing functionality and avoid duplicating shared code where practical.

Do not modify the CPU reference algorithms to simplify CUDA implementation.

## 4. CUDA Environment and Device Properties

Verify that the installed CUDA compiler and runtime support the target device.

Inspect the available toolchain using commands such as:

```bash
nvcc --version
```

Use CUDA runtime APIs to query device properties:

```cpp
cudaDeviceProp properties;
cudaGetDeviceProperties(&properties, device_id);
```

Report:

- GPU device name.
- Compute capability.
- Number of streaming multiprocessors.
- Warp size.
- Maximum threads per block.
- Maximum thread dimensions.
- Maximum grid dimensions.
- Available global memory.
- Shared memory per block.
- Integrated GPU status.
- Supported device capabilities relevant to the benchmark.

Write diagnostic information to stderr.

Do not assume all theoretical GPU resources are available to the application simultaneously.

## 5. CUDA Execution Organization

Use one CUDA thread per output pixel.

For a two-dimensional image:

```cpp
const int x = blockIdx.x * blockDim.x + threadIdx.x;
const int y = blockIdx.y * blockDim.y + threadIdx.y;

if (x >= width || y >= height)
{
    return;
}

const int index = y * width + x;
```

Use row-major image indexing.

Configure a default block size of 16 × 16 threads.

Calculate grid dimensions using ceiling division:

```cpp
dim3 block(block_x, block_y);

dim3 grid(
    (width  + block.x - 1) / block.x,
    (height + block.y - 1) / block.y
);
```

Validate requested block dimensions against device limits.

The standard benchmark image contains:

```text
Width: 640
Height: 480
Pixels: 307200
Format: RGB888
```

For a 16 × 16 thread block:

```text
Threads per block: 256
Grid dimensions: 40 × 30
Blocks per grid: 1200
Logical threads per grid: 307200
Logical warps per grid: 9600
```

Document that these represent launched logical threads, not simultaneously executing physical CUDA cores.

## 6. Basic CUDA Grayscale Kernel

Implement a CUDA kernel equivalent to the existing serial RGB888-to-grayscale algorithm.

Suggested interface:

```cpp
__global__ void grayscale_basic_kernel(
    const uint8_t* rgb,
    uint8_t* gray,
    int width,
    int height);
```

Each CUDA thread should:

1. Determine its output pixel coordinates.
2. Validate image boundaries.
3. Load the corresponding RGB888 components from global memory.
4. Calculate grayscale using the existing arithmetic.
5. Store one grayscale output pixel to global memory.

Example organization:

```cpp
const int pixel = y * width + x;

const uint8_t r = rgb[3 * pixel];
const uint8_t g = rgb[3 * pixel + 1];
const uint8_t b = rgb[3 * pixel + 2];

// Apply the existing grayscale equation.

gray[pixel] = grayscale_value;
```

Preserve the exact existing coefficients, rounding, saturation, and intermediate arithmetic.

Do not assume a particular grayscale formula without inspecting the existing implementation.

Verify zero grayscale pixel mismatches against the CPU reference.

## 7. Basic CUDA Sobel Kernel

Implement a separate CUDA kernel equivalent to the existing serial Sobel algorithm.

Suggested interface:

```cpp
__global__ void sobel_basic_kernel(
    const uint8_t* gray,
    /* existing Sobel output type */ magnitude,
    /* existing edge output type */ edges,
    int width,
    int height,
    int threshold);
```

Adapt argument types to the existing processor interface.

Each CUDA thread should calculate one output pixel using its 3 × 3 grayscale neighborhood.

For standard Sobel operators:

```text
Gx:
-1  0  +1
-2  0  +2
-1  0  +1

Gy:
-1  -2  -1
 0   0   0
+1  +2  +1
```

Preserve the sign convention of the existing implementation.

### 7.1 Global-Memory Access

Load the required neighboring grayscale pixels directly from global memory.

Do not introduce shared-memory tiles or explicit register tiling.

Allow normal compiler optimization and GPU hardware caching.

### 7.2 Magnitude Calculation

Inspect the existing Sobel magnitude algorithm.

Preserve the existing calculation, whether it uses:

```text
abs(Gx) + abs(Gy)
```

or another magnitude expression.

Use sufficient intermediate arithmetic widths.

Do not replace the magnitude algorithm with an approximation.

### 7.3 Thresholding

Preserve the existing threshold comparison and output representation.

Match greater-than versus greater-than-or-equal comparison semantics.

### 7.4 Border Handling

Preserve CPU reference behavior for:

- First and last image rows.
- First and last image columns.
- Small images.
- Partial thread blocks.

Do not leave border output values uninitialized.

Ensure every required output pixel is assigned deterministically.

Verify zero Sobel magnitude and edge output mismatches.

## 8. Combined GPU Processing

Implement a combined grayscale and Sobel processing operation using two separate kernel launches.

```cpp
grayscale_basic_kernel<<<grid, block, 0, stream>>>(
    d_rgb,
    d_gray,
    width,
    height
);

sobel_basic_kernel<<<grid, block, 0, stream>>>(
    d_gray,
    d_magnitude,
    d_edges,
    width,
    height,
    threshold
);
```

Launch both kernels in the same CUDA stream.

The stream ordering must ensure grayscale processing completes before Sobel consumes its output.

Do not insert unnecessary host-side synchronization between the two kernel launches.

Keep the intermediate grayscale image in GPU memory.

Do not copy grayscale data back to the CPU between kernel launches.

Preserve grayscale, magnitude, and edge outputs required by the existing processor interface.

## 9. CUDA Memory Management

Allocate GPU buffers using `cudaMalloc`.

Required buffers may include:

```text
d_rgb
d_gray
d_magnitude
d_edges
```

Determine buffer sizes using the existing data types.

For the standard 640 × 480 image:

```text
RGB888 input: 921600 bytes
8-bit grayscale: 307200 bytes
```

Determine Sobel magnitude and edge-buffer sizes from the existing implementation.

Allocate buffers once before warmup and timed benchmark iterations.

Release all CUDA allocations after the benchmark completes.

Use RAII or the repository's existing resource-management conventions where practical.

Check all CUDA API return values.

Implement explicit host-to-device and device-to-host transfers using `cudaMemcpy`.

Do not introduce pinned, managed, or mapped memory during this phase.

## 10. Benchmark Measurement Modes

Implement distinct measurement boundaries.

### 10.1 GPU-Resident Kernel Processing

Allocate GPU buffers and transfer the input image before timing.

Measure:

- Grayscale kernel execution.
- Sobel kernel execution.
- Combined grayscale and Sobel kernel sequence.

Do not include host-to-device or device-to-host copies in these measurements.

Do not perform correctness comparisons within timed regions.

### 10.2 Host-to-Host Processing

Measure the complete operation beginning with an existing CPU-resident RGB888 input and ending with valid CPU-resident outputs.

Include:

1. Host-to-device RGB input transfer.
2. Grayscale kernel.
3. Sobel kernel.
4. Device-to-host transfers of required outputs.
5. Completion synchronization.

Exclude allocation, image-file loading, and output-file writing.

Use the same output requirements as the CPU implementation.

### 10.3 Transfer Measurements

Measure host-to-device and device-to-host transfer latency separately.

Document exactly which buffers are transferred.

Do not assume that shared physical DRAM eliminates logical CUDA copy overhead.

### 10.4 Host Submission and Completion

Measure synchronized host wall-clock time for launching and completing the GPU-resident kernel sequence.

This provides an additional measurement of application-visible latency, including host submission and completion synchronization.

Do not interpret the difference between host wall-clock time and CUDA event time as a precise isolated kernel-launch cost.

## 11. CUDA Timing Methodology

Use CUDA events for GPU execution timing.

Example:

```cpp
cudaEventRecord(start, stream);

grayscale_basic_kernel<<<grid, block, 0, stream>>>(...);

sobel_basic_kernel<<<grid, block, 0, stream>>>(...);

cudaEventRecord(stop, stream);
cudaEventSynchronize(stop);

float elapsed_ms = 0.0f;

cudaEventElapsedTime(
    &elapsed_ms,
    start,
    stop
);
```

Create CUDA events before the timed benchmark loop.

Do not include event creation and destruction in measured latency.

For host-to-host processing, use the existing `std::chrono::steady_clock` timing framework.

Ensure all required GPU operations have completed before stopping host-side timing.

Use separate measurement passes for individual stages and combined processing where necessary to avoid perturbing the combined execution.

Initialize the CUDA context before warmup and timed measurements.

## 12. Thread-Block Configuration Sweep

Support the following initial block configurations:

| Block dimensions | Threads per block |
|---|---:|
| 8 × 8 | 64 |
| 16 × 8 | 128 |
| 16 × 16 | 256 |
| 32 × 4 | 128 |
| 32 × 8 | 256 |
| 32 × 16 | 512 |

Optionally test 32 × 32 blocks if supported.

Evaluate grayscale and Sobel independently because their optimal block geometries may differ.

For the initial combined benchmark, use the same block geometry for both kernels to simplify comparison.

Report:

- Block dimensions.
- Grid dimensions.
- Threads per block.
- Total launched blocks.
- Total launched threads.
- Logical warps per block.
- Execution latency.

Preserve the same pixel computation and indexing semantics across configurations.

Do not introduce thread coarsening during this sweep.

## 13. Benchmark Integration

Reuse the existing CPU benchmark architecture and command-line conventions.

Standard input image:

```text
src/img/original/JWST_first_image_640x480_rgb888.raw
```

Default benchmark settings:

```text
Trials: 1000
Warmups: 10
Width: 640
Height: 480
Format: RGB888
```

Support configurable trial counts:

```text
100
500
1000
2000
5000
```

Suggested executable:

```text
build/processor-cuda/benchmark_gpu_cuda
```

Suggested command:

```bash
./build/processor-cuda/benchmark_gpu_cuda \
    src/img/original/JWST_first_image_640x480_rgb888.raw \
    1000 basic 10 \
    > cuda_basic_1000.csv \
    2> cuda_basic_1000.log
```

Support a block-size sweep mode, such as:

```bash
./build/processor-cuda/benchmark_gpu_cuda \
    src/img/original/JWST_first_image_640x480_rgb888.raw \
    1000 basic_sweep 10
```

These execution-mode names are suggestions.

Adapt the interface to the actual repository architecture and document the final command-line arguments.

## 14. Performance Metrics

Preserve existing benchmark metrics:

- Mean latency in milliseconds.
- Median latency in milliseconds.
- Mean-based processing FPS.
- Median-based processing FPS.
- Speedup relative to controlled scalar CPU execution.
- Speedup relative to existing serial execution.

Use:

```text
Mean FPS = 1000 / mean_latency_ms

Median FPS = 1000 / median_latency_ms

Speedup = CPU_reference_latency / GPU_latency
```

Add GPU-specific metrics:

- Host-to-device transfer latency.
- Device-to-host transfer latency.
- Combined kernel latency.
- Synchronized host submission and completion latency.
- Total host-to-host latency.
- Pixel throughput.
- Thread-block geometry.
- Grid geometry.

Where supported, also report:

- Standard deviation.
- Minimum and maximum latency.
- P95 latency.
- P99 latency.

Do not calculate CUDA parallel efficiency by dividing speedup by the number of CUDA cores or launched threads.

GPU occupancy and hardware utilization should be evaluated separately using appropriate profiling tools.

## 15. CPU Performance References

Preserve the existing CPU benchmark results.

The previously measured representative combined latencies are:

| CPU implementation | Median latency |
|---|---:|
| Existing serial | 2.0355 ms |
| Controlled scalar | 1.9082 ms |
| Manual threading, 6 workers | 0.8239 ms |
| Auto-vectorized | 0.5006 ms |
| OpenMP SIMD | 0.5007 ms |
| Manual NEON | 0.4687 ms |
| OpenMP scalar, 6 threads | 0.3326 ms |
| OpenMP, 6 threads | 0.3228 ms |
| OpenMP + NEON, 6 threads | 0.0879 ms |

These values are historical references from previous experiments, not newly measured results.

If practical, reuse the existing CPU implementations to measure contemporary reference values under the same operating conditions.

Compare the GPU against both:

1. Controlled scalar CPU execution.
2. Optimized six-thread OpenMP + NEON execution.

Report GPU-resident kernel comparisons separately from host-to-host comparisons.

Do not claim an end-to-end GPU speedup using kernel-only timing.

## 16. Correctness Verification

Use the existing serial CPU processor as the functional reference.

Compare:

```text
Grayscale output
Sobel magnitude output
Thresholded edge output
```

Report mismatch counts for every tested CUDA configuration.

All configurations must produce:

```text
mismatches gray=0 sobel=0 edges=0
```

Test:

- Standard 640 × 480 JWST image.
- Image widths not divisible by block width.
- Image heights not divisible by block height.
- Minimum supported image dimensions.
- Uniform black and white images.
- Maximum-contrast edges.
- Random RGB888 images.

Use Compute Sanitizer where available:

```bash
compute-sanitizer --tool memcheck ./benchmark_gpu_cuda ...
```

Do not use sanitizer-enabled runs for performance measurements.

Verify CUDA allocation, launch, execution, and synchronization errors.

## 17. CSV Output

Keep CSV output on stdout and diagnostic information on stderr.

Reuse the existing benchmark schema where practical.

Suggested additional fields:

```csv
implementation,architecture,stage,timing_scope,block_x,block_y,threads_per_block,grid_x,grid_y,trials,warmups,mean_ms,median_ms,mean_based_fps,median_based_fps,scalar_speedup,optimized_cpu_speedup
```

Suggested timing scopes:

```text
kernel
gpu_resident_host_wall
transfer
host_to_host
```

Suggested stages:

```text
grayscale
sobel
combined
h2d
d2h
```

Only emit stage and timing-scope combinations that are meaningful.

Record sufficient metadata to reproduce each configuration.

Do not overwrite existing CPU benchmark datasets.

## 18. Build Configuration

Integrate CUDA into the existing Makefile or CMake build system.

Use the installed CUDA compiler.

For Jetson Orin Nano, target compute capability 8.7 where supported.

Example NVCC configuration:

```bash
nvcc -O3 -arch=sm_87
```

Example CMake configuration:

```cmake
enable_language(CUDA)

set_target_properties(
    benchmark_gpu_cuda
    PROPERTIES CUDA_ARCHITECTURES 87
)
```

Adapt these examples to the existing build system.

Preserve compatible C++ language standards and CPU compiler settings.

Do not introduce fast-math options that change numerical behavior.

Do not break CPU-only builds on systems without CUDA.

## 19. GPU Profiling

Provide reproducible Nsight Compute profiling commands for the basic kernels.

Investigate supported metrics and sections covering:

- Kernel duration.
- Achieved occupancy.
- SM utilization.
- Memory throughput.
- Global-memory transactions.
- L1 and L2 cache behavior.
- Registers per thread.
- Warp execution efficiency.
- Warp stall reasons.
- Launch statistics.

Provide Nsight Systems commands for investigating:

- CPU-side kernel submission.
- CUDA API calls.
- Kernel execution timeline.
- Synchronization.
- Host-to-device and device-to-host transfers.

Use a small number of profiling iterations.

Do not combine profiler-instrumented timings with ordinary benchmark results.

Discover actual supported metrics for the installed Nsight version rather than assuming every metric is available.

If profiling tools are unavailable or fail on the target platform, document the limitation and preserve the ordinary benchmark implementation.

## 20. Experimental Methodology

### Experiment A: Initial Correctness

- Use 100 trials and 10 warmups.
- Use the default 16 × 16 block configuration.
- Verify bit-exact output.

### Experiment B: Basic GPU Performance

- Use 1000 trials and 10 warmups.
- Measure grayscale, Sobel, and combined kernel execution.
- Measure host-to-host latency.
- Compare against controlled scalar and optimized CPU references.

### Experiment C: Thread-Block Geometry

- Sweep supported block dimensions.
- Use 1000 trials per configuration.
- Compare grayscale and Sobel performance.
- Identify the fastest tested block geometry.

### Experiment D: Reproducibility

- Execute three independent benchmark runs.
- Use 1000 measured trials per run.
- Preserve each result file independently.
- Compare median and mean latency across runs.

### Experiment E: GPU Profiling

- Profile the default and fastest block configurations.
- Compare occupancy, memory behavior, and execution efficiency.
- Identify potential bottlenecks for the subsequent shared-memory implementation.

### Experiment F: Image Resolution Scaling

Optional after completing the standard benchmark.

Compare:

```text
640 × 480
1280 × 720
1920 × 1080
3840 × 2160
```

Benchmark the optimized CPU at the same resolutions when conducting CPU–GPU comparisons.

Preserve image format and algorithm semantics.

## 21. Documentation

Update README files with:

- CUDA basic architecture overview.
- SIMT execution organization.
- Thread, warp, block, and grid definitions.
- Grayscale and Sobel kernel organization.
- Global-memory access patterns.
- CPU–GPU memory-management behavior.
- Build instructions.
- Benchmark commands.
- Timing measurement boundaries.
- Correctness verification.
- Block-size sweep.
- CSV reporting format.
- Profiling commands.
- Known limitations.

## 22. Deliverables

Provide:

1. Basic CUDA grayscale kernel.
2. Basic CUDA Sobel kernel.
3. Combined two-kernel processor.
4. GPU memory-management implementation.
5. Configurable block dimensions.
6. CUDA device-property reporting.
7. CUDA event timing.
8. Synchronized host wall-clock timing.
9. Host-to-host latency measurement.
10. Integrated benchmark executable.
11. Bit-exact correctness verification.
12. CSV performance reporting.
13. Updated build configuration.
14. Updated README.
15. GPU profiling commands.
16. Summary of modified and newly created files.
17. Reproducible Jetson benchmark commands.

Build and validate using the available environment.

If the Jetson target is unavailable, distinguish compilation or local validation from actual hardware execution.

Do not fabricate benchmark or profiling results.

Do not implement shared-memory tiling, thread coarsening, kernel fusion, or other advanced CUDA optimizations during this phase.
