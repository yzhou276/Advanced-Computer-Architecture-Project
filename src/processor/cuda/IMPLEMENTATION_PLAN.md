# CUDA GPU Optimization Implementation Plan — G1 Through G4

## 1. Objective

Extend the existing G0 basic CUDA grayscale and Sobel implementation with four architectural optimization stages:

- G1: Shared-memory tiling.
- G2: Thread coarsening.
- G3: Shared-memory tiling combined with thread coarsening.
- G4: Grayscale and Sobel kernel fusion.

The objective is to quantify the individual and combined effects of GPU memory hierarchy, data reuse, instruction-level parallelism, and kernel fusion.

The final implementations will be compared against the existing CPU and FPGA architectures.

## 2. Implementation Progress

### Baseline Review

- [x] Inspect existing G0 CUDA implementation.
- [x] Inspect existing benchmark and build infrastructure.
- [x] Verify G0 correctness.
- [x] Review CUDA timing boundaries.
- [ ] Establish reproducible G0 reference measurements.

### G1 — Shared-Memory Tiling

- [x] Implement cooperative grayscale tile loading.
- [x] Implement halo loading.
- [x] Implement block-level synchronization.
- [x] Implement shared-memory Sobel computation.
- [x] Validate partial blocks and image boundaries.
- [x] Verify bit-exact correctness.
- [ ] Benchmark supported tile dimensions.

### G2 — Thread Coarsening

- [x] Implement coarsened grayscale processing.
- [x] Implement coarsened Sobel processing.
- [x] Implement coalescing-friendly output mapping.
- [x] Support coarsening factors 1, 2, 4, and 8.
- [ ] Investigate register reuse.
- [x] Verify bit-exact correctness.
- [ ] Benchmark coarsening factors.

### G3 — Tiling and Coarsening

- [x] Design coarsened output tiles.
- [x] Implement cooperative shared-memory loading.
- [x] Implement multiple Sobel outputs per thread.
- [x] Validate shared-memory and register resource requirements.
- [x] Verify bit-exact correctness.
- [ ] Benchmark selected configurations.

### G4 — Kernel Fusion

- [x] Implement naive fused grayscale and Sobel kernel.
- [x] Implement shared-memory fused grayscale and Sobel kernel.
- [x] Preserve required grayscale outputs.
- [x] Verify bit-exact correctness.
- [ ] Benchmark fused implementations.

### Final Integration

- [x] Integrate all implementations into the CUDA benchmark.
- [x] Extend CSV reporting.
- [x] Update build configuration.
- [ ] Run three independent benchmark repetitions.
- [ ] Profile representative configurations.
- [ ] Produce a consolidated performance comparison.
- [x] Update documentation.
- [ ] Validate on Jetson Orin Nano.

The G0 sweep in `results/cuda/` provides a historical Jetson reference. The
consolidated executable measures a fresh, same-block G0 baseline in each
comparison. G0, G1, G2, G3, and both G4 kernels passed their independent
local GPU checks in implementation order. The integrated RTX 3080 suite
passed 4,730 stage checks for each of the two image-fixture runs with zero
mismatches. AArch64 `sm_87` was cross-built with NVCC 12.8. Its compiler
report showed 20 registers for G1 Sobel, 27 for G3 Sobel at factor 4, and
35 and 21 for G4A and G4B, respectively, with zero spills. G2 uses the
coalescing-friendly mapping. The optional register-reuse variant was
deferred. Compute Sanitizer could not initialize the local WSL GPU
debugger. Jetson optimization timings, profiling, and the final
performance comparison remain pending.

Update this checklist as implementation progresses.

Do not mark hardware validation complete unless the implementation has actually been tested on the Jetson.

## 3. G0 Baseline Validation

Before introducing new optimizations, inspect the existing basic CUDA implementation and benchmark results.

The G0 implementation consists of:

- Separate grayscale and Sobel kernels.
- One output pixel per CUDA thread.
- Global-memory input, intermediate, and output buffers.
- Explicit CPU–GPU memory copies.

Review the existing timing code, particularly:

- CUDA event placement.
- Stream synchronization.
- Kernel dependencies.
- GPU context initialization.
- Warmup methodology.
- Host wall-clock timing boundaries.

Previous measurements exhibited differences between independently measured stage latencies and combined kernel latency.

Verify timing correctness before using G0 as the optimization baseline.

Do not modify G0's mathematical processing algorithm.

Preserve the original benchmark results and generate new result files for controlled measurements.

## 4. G1 — Shared-Memory Tiled Sobel

### 4.1 Objective

Reduce redundant global-memory reads by exploiting overlapping Sobel input neighborhoods.

Keep the existing G0 grayscale kernel unchanged.

Replace only the basic global-memory Sobel kernel with a shared-memory tiled implementation.

The processing pipeline remains:

```text
RGB input
    |
G0 grayscale kernel
    |
Global-memory grayscale image
    |
G1 shared-memory Sobel kernel
    |
Magnitude and edge outputs
```

### 4.2 Shared-Memory Tile Organization

For a Bx by By output tile, allocate a grayscale input tile including a one-pixel halo:

```text
Shared tile width  = Bx + 2
Shared tile height = By + 2
```

For a 16 by 16 output tile:

```text
Output pixels:       256
Shared tile pixels:  324
Shared storage:      324 bytes for uint8_t grayscale
```

Example declaration:

```cpp
__shared__ uint8_t tile[BLOCK_Y + 2][BLOCK_X + 2];
```

Dynamic shared memory may be used if required by configurable block dimensions.

### 4.3 Cooperative Tile Loading

All participating threads should cooperatively load the input tile, including halo pixels.

Use a flattened cooperative loading loop or another safe equivalent.

Example organization:

```cpp
int tid = threadIdx.y * blockDim.x + threadIdx.x;

int threads = blockDim.x * blockDim.y;

for (int i = tid; i < tile_elements; i += threads)
{
    // Convert shared-memory index to global image coordinates.
    // Load valid pixels and handle out-of-image coordinates.
}

__syncthreads();
```

Requirements:

- Every required shared-memory location must be initialized.
- Avoid unnecessary duplicate loads within a block.
- Ensure global-memory loading is coalescing-friendly.
- All threads must participate in required block barriers.
- Do not return from boundary threads before a required `__syncthreads()`.

### 4.4 Sobel Computation

After synchronization, calculate one Sobel output pixel per thread using neighboring values from shared memory.

Preserve all existing Sobel arithmetic, magnitude, thresholding, and output formats.

Write magnitude and edge outputs to global memory.

### 4.5 Tile Geometry Sweep

Benchmark:

```text
8 x 8
16 x 8
16 x 16
32 x 4
32 x 8
32 x 16
```

Use equivalent G0 block geometries for direct comparison.

Record:

- Output tile dimensions.
- Shared-memory tile dimensions.
- Shared-memory bytes per block.
- Thread count.
- Kernel latency.
- Combined grayscale and Sobel latency.

### 4.6 Theoretical Data-Reuse Analysis

For a standard Sobel implementation using eight nonzero neighboring taps, the naive input-reference count per complete output tile is:

```text
Naive input references = 8 * Bx * By

Tiled input loads = (Bx + 2) * (By + 2)

Ideal input-reference reduction =
    Naive input references / Tiled input loads
```

These values describe algorithmic memory references, not measured DRAM transactions.

Account for hardware caching and image boundaries when interpreting performance.

### 4.7 G1 Deliverables

- Shared-memory tiled Sobel kernel.
- Cooperative halo-loading implementation.
- Configurable block geometry.
- Correctness validation.
- G0 versus G1 performance comparison.

## 5. G2 — Thread Coarsening

### 5.1 Objective

Investigate the effect of assigning multiple output pixels to each CUDA thread.

Thread coarsening reduces the number of logical CUDA threads while increasing work per thread.

Potential architectural benefits include:

- Increased instruction-level parallelism.
- Reduced indexing overhead.
- Register-level data reuse.
- Reduced thread-management overhead.

Potential disadvantages include:

- Increased register pressure.
- Reduced occupancy.
- Reduced available thread-level parallelism.
- Less efficient memory accesses.

### 5.2 Experimental Isolation

Use global-memory image buffers as in G0.

Do not introduce shared-memory tiling during G2.

Keep grayscale and Sobel as separate CUDA kernels.

Implement independently selectable coarsened grayscale and Sobel kernels.

### 5.3 Coarsening Factors

Support:

```text
C = 1, 2, 4, 8
```

C represents output pixels assigned to each logical CUDA thread.

C = 1 provides the non-coarsened reference.

### 5.4 Coalescing-Friendly Mapping

Implement a mapping where adjacent threads access adjacent pixels during each coarsening iteration.

For horizontal coarsening:

```cpp
const int base_x =
    blockIdx.x * blockDim.x * COARSE_FACTOR
    + threadIdx.x;

const int y =
    blockIdx.y * blockDim.y + threadIdx.y;

#pragma unroll
for (int k = 0; k < COARSE_FACTOR; k++)
{
    const int x = base_x + k * blockDim.x;

    if (x < width && y < height)
    {
        // Calculate output pixel at (x, y).
    }
}
```

Calculate grid width using the effective output width:

```text
Effective block output width = Bx * C

Grid width = ceil(width / (Bx * C))

Grid height = ceil(height / By)
```

Use compile-time coarsening factors where practical to enable compiler optimization and loop unrolling.

### 5.5 Register-Reuse Variant

Investigate an optional contiguous-output mapping:

```cpp
const int base_x =
    (blockIdx.x * blockDim.x + threadIdx.x)
    * COARSE_FACTOR;

#pragma unroll
for (int k = 0; k < COARSE_FACTOR; k++)
{
    const int x = base_x + k;

    // Calculate output pixel at (x, y).
}
```

Adjacent output pixels have overlapping Sobel neighborhoods.

Investigate whether neighboring grayscale values can be retained in registers rather than reloaded.

Compare this mapping against the coalescing-friendly mapping.

Do not assume that contiguous per-thread output assignment automatically improves memory performance.

If time is limited, prioritize the coalescing-friendly implementation and treat explicit register reuse as optional.

### 5.6 Benchmark Matrix

Use two representative thread-block geometries:

```text
16 x 8
32 x 4
```

Sweep coarsening factors:

```text
1, 2, 4, 8
```

Measure:

- Grayscale latency.
- Sobel latency.
- Combined latency.
- Total launched logical threads.
- Registers per thread.
- Achieved occupancy, if profiling is available.

Use the same output requirements and timing scopes as G0.

### 5.7 G2 Deliverables

- Coarsened grayscale kernel.
- Coarsened Sobel kernel.
- Configurable coarsening factors.
- Correctness validation.
- Coarsening-factor performance sweep.
- G0 versus G2 comparison.

## 6. G3 — Shared-Memory Tiling and Thread Coarsening

### 6.1 Objective

Combine the spatial data reuse of G1 with the increased per-thread work of G2.

Investigate whether shared-memory tiling and thread coarsening provide complementary performance improvements.

### 6.2 Experimental Isolation

Use separate grayscale and Sobel kernels.

For the primary experiment, retain the G0 grayscale kernel.

Compare only changes to the Sobel stage so that G0, G1, G2 Sobel-only, and G3 form a controlled comparison.

An additional configuration may combine G3 Sobel with the fastest validated G2 grayscale kernel.

### 6.3 Coarsened Output Tile

For horizontal coarsening:

```text
Threads per block = Bx * By

Output tile width = Bx * C

Output tile height = By

Shared tile width = Bx * C + 2

Shared tile height = By + 2
```

Example:

```text
Thread block:     16 x 8
Coarsening:       4 pixels/thread
Threads/block:    128
Output tile:      64 x 8
Output pixels:    512
Shared tile:      66 x 10
Shared pixels:    660
```

### 6.4 Cooperative Shared-Memory Loading

All threads cooperatively load the expanded input tile.

Use the same general cooperative loading mechanism as G1.

Ensure all halo pixels are loaded.

Synchronize all threads before Sobel computation.

Example organization:

```cpp
for (int i = tid; i < tile_elements; i += threads)
{
    // Load grayscale tile and halo.
}

__syncthreads();

#pragma unroll
for (int k = 0; k < COARSE_FACTOR; k++)
{
    // Calculate one output using shared-memory neighbors.
}
```

Ensure boundary handling is safe for partial coarsened tiles.

### 6.5 Resource Analysis

Record:

- Shared-memory bytes per block.
- Registers per thread.
- Output pixels per block.
- Logical threads per frame.
- Grid dimensions.
- Achieved occupancy, if available.
- Shared-memory bank conflicts, if available.

Evaluate whether increasing the tile size improves data reuse or introduces additional synchronization and resource limitations.

### 6.6 Benchmark Matrix

Avoid an unnecessarily large configuration sweep.

Use:

```text
Block geometries:
    16 x 8
    32 x 4

Coarsening factors:
    1
    2
    4
```

Optionally include C = 8 if G2 results indicate that it is beneficial.

C = 1 should reproduce the corresponding G1 execution organization.

### 6.7 G3 Deliverables

- Shared-memory tiled and coarsened Sobel kernel.
- Expanded cooperative tile loader.
- Configurable coarsening factor.
- Correctness validation.
- G1 versus G2 versus G3 comparison.

## 7. G4 — Grayscale and Sobel Kernel Fusion

### 7.1 Objective

Investigate whether combining grayscale conversion and Sobel filtering into one CUDA kernel reduces execution latency and intermediate memory traffic.

The existing two-kernel pipeline is:

```text
RGB888 global memory
    |
Grayscale kernel
    |
Grayscale global memory
    |
Sobel kernel
    |
Magnitude and edge global memory
```

The fused implementation should compute grayscale values within the fused kernel and consume those values directly for Sobel filtering.

Implement two fused variants.

### 7.2 G4A — Naive Fused Kernel

Assign one output pixel to each CUDA thread.

Each thread should:

1. Determine its output pixel coordinates.
2. Load the neighboring RGB888 pixels required for Sobel.
3. Convert those RGB pixels to grayscale.
4. Calculate Sobel gradients.
5. Calculate magnitude and threshold outputs.
6. Write required output values.

This implementation removes the separate grayscale kernel launch but introduces redundant grayscale calculations between neighboring threads.

Its purpose is to demonstrate that kernel fusion alone does not necessarily improve performance.

Implement this variant as a simple architectural control experiment.

### 7.3 G4B — Shared-Memory Fused Kernel

Use a shared-memory grayscale tile with halo pixels.

Each thread cooperatively converts RGB888 input pixels to grayscale while loading the shared-memory tile.

The processing sequence is:

```text
Global-memory RGB888 input
    |
Cooperative RGB-to-grayscale conversion
    |
Shared-memory grayscale tile with halo
    |
Block-level synchronization
    |
Sobel computation
    |
Global-memory outputs
```

Example organization:

```cpp
for (int i = tid; i < tile_elements; i += threads)
{
    // Calculate global image coordinates.
    // Load RGB888 pixel.
    // Convert RGB to grayscale using reference arithmetic.
    // Store grayscale value in shared memory.
}

__syncthreads();

// Calculate Sobel using shared-memory grayscale values.
```

Neighboring blocks may independently convert overlapping halo pixels.

Do not introduce global synchronization between blocks.

### 7.4 Output Equivalence

The existing CPU and GPU processors produce grayscale, Sobel magnitude, and thresholded edge outputs.

Preserve all required outputs for the primary benchmark.

If grayscale output is required, write each grayscale output pixel exactly once using deterministic output ownership.

Do not allow neighboring blocks to write duplicate halo outputs.

A separate fused-output-only configuration may omit the global grayscale output if the application only requires Sobel magnitude and edges.

Label that configuration explicitly as having different output requirements.

Do not compare an output-only fused kernel against an implementation producing additional outputs without explaining the difference.

### 7.5 Intermediate Memory-Traffic Analysis

For a 640 x 480 grayscale image:

```text
Grayscale buffer size = 307200 bytes
```

A conventional separate-kernel implementation writes the complete intermediate grayscale image to global memory.

The Sobel kernel subsequently reads grayscale neighborhoods from global memory.

The fused tiled implementation can consume grayscale values directly from shared memory.

If full grayscale output remains required, the global grayscale output write is still necessary, but the Sobel kernel no longer needs to read the intermediate global-memory grayscale buffer.

If grayscale output is not required, both the intermediate global write and subsequent grayscale reads can be eliminated.

Do not equate theoretical global-memory reference reductions with measured DRAM traffic reductions.

### 7.6 Benchmark Matrix

Use:

```text
G4A: Naive fused
G4B: Shared-memory fused
```

Test representative block dimensions:

```text
16 x 8
16 x 16
32 x 4
32 x 8
```

Do not introduce thread coarsening into the primary G4 experiment.

Optionally implement a fused and coarsened configuration only after the required G4 variants are complete.

### 7.7 G4 Timing

A fused kernel has no independent grayscale-kernel or Sobel-kernel execution boundaries.

Report combined kernel latency only.

Do not fabricate individual grayscale or Sobel stage timings.

Record:

- Combined CUDA event latency.
- GPU-resident synchronized host latency.
- Host-to-host latency.
- Kernel launch count.
- Required input and output bytes.

### 7.8 G4 Deliverables

- Naive fused grayscale and Sobel kernel.
- Shared-memory fused grayscale and Sobel kernel.
- Output-equivalent correctness validation.
- Separate versus fused kernel comparison.

## 8. Benchmark Integration

Extend the existing CUDA benchmark executable.

Suggested modes:

```text
basic
basic_sweep
tiled
tiled_sweep
coarsened
coarsened_sweep
tiled_coarsened
tiled_coarsened_sweep
fused_naive
fused_tiled
fused_sweep
all
```

Adapt names to existing conventions.

Preserve the existing command-line structure:

```text
benchmark_gpu_cuda image trials mode warmups
```

Suggested execution:

```bash
./build/processor-cuda/benchmark_gpu_cuda \
    src/img/original/JWST_first_image_640x480_rgb888.raw \
    1000 tiled_sweep 10
```

Do not create separate unrelated benchmark executables unless required by the existing build architecture.

Reuse common CUDA allocation, transfer, timing, and correctness utilities.

## 9. Measurement Methodology

Measure the following timing scopes independently.

### GPU Kernel Execution

Use CUDA events around the required kernel sequence.

Exclude CPU-GPU copies and memory allocation.

### GPU-Resident Host Wall-Clock

Measure host submission and completion synchronization with input data already resident in GPU memory.

### Host-to-Host Processing

Include:

- Host-to-device RGB input transfer.
- Required GPU kernels.
- Device-to-host transfers of all required outputs.
- Completion synchronization.

### Timing Validation

Verify that all required work completes before stopping synchronized host-side timing.

Where practical, collect paired CUDA event and host wall-clock measurements for the same execution as a diagnostic experiment.

Keep instrumentation overhead separate from normal benchmark measurements.

Record warmup counts and GPU operating conditions.

Do not interpret independently measured stage medians as additive components of combined median latency.

## 10. Benchmark Configuration

Use the standard image:

```text
src/img/original/JWST_first_image_640x480_rgb888.raw
```

Standard workload:

```text
Width:      640
Height:     480
Pixels:     307200
Format:     RGB888
Trials:     1000
Warmups:    10 initially
```

Evaluate whether additional warmup iterations are needed for reproducible GPU timing.

If necessary, standardize on 100 warmups for all final CUDA configurations, including G0.

Perform three independent benchmark runs for final selected configurations.

Preserve independent result files.

## 11. Correctness Verification

Use the existing serial CPU implementation as the functional reference.

Report:

```text
mismatches gray=0 sobel=0 edges=0
```

Validate every supported implementation and benchmark configuration.

Test:

- Standard JWST image.
- Width not divisible by block width.
- Height not divisible by block height.
- Width not divisible by coarsened output width.
- Partial shared-memory tiles.
- Small valid images.
- Uniform black and white images.
- High-contrast edges.
- Random RGB888 images.

Check CUDA API and kernel execution errors.

Use Compute Sanitizer where available.

Do not include verification or sanitizer instrumentation in performance measurements.

## 12. Performance Metrics

Preserve existing metrics:

```text
Mean latency
Median latency
Mean-based FPS
Median-based FPS
```

Calculate GPU optimization speedup:

```text
Optimization speedup =
    G0 median latency / Optimized GPU median latency
```

Calculate controlled scalar-relative speedup:

```text
Scalar-relative speedup =
    Controlled scalar CPU median latency /
    GPU median latency
```

Calculate optimized CPU-relative speedup:

```text
Optimized CPU-relative speedup =
    OpenMP + NEON median latency /
    GPU median latency
```

Compare equivalent timing scopes and output requirements.

Report kernel-only comparisons and host-to-host comparisons separately.

## 13. CSV Reporting

Extend the existing CSV schema.

Suggested additional metadata:

```csv
implementation,variant,stage,timing_scope,block_x,block_y,threads_per_block,grid_x,grid_y,coarsening_factor,output_tile_x,output_tile_y,shared_bytes_per_block,kernel_launches,output_mode,trials,warmups,mean_ms,median_ms,mean_based_fps,median_based_fps,g0_speedup,scalar_speedup,optimized_cpu_speedup
```

Preserve existing CSV compatibility where practical.

Only emit meaningful stage and timing-scope combinations.

Record separate rows for output-equivalent and output-only variants.

Do not overwrite previous datasets.

## 14. GPU Profiling

Profile representative configurations rather than every parameter combination.

Select:

- G0 best validated basic configuration.
- G1 best shared-memory configuration.
- G2 best coarsening configuration.
- G3 best combined configuration.
- G4 best fused configuration.

Use Nsight Compute where available to collect:

- Kernel duration.
- Achieved occupancy.
- Registers per thread.
- Register spilling.
- SM utilization.
- DRAM throughput.
- L1 and L2 cache behavior.
- Global-memory transactions.
- Shared-memory bank conflicts.
- Warp stall reasons.

Use compiler resource reports, such as NVCC ptxas verbose output, if hardware profiling is unavailable.

Provide Nsight Systems commands for launch and synchronization analysis where supported.

Do not make successful profiler execution a prerequisite for ordinary benchmark correctness or performance measurements.

## 15. Final Experimental Sequence

### Phase A — Baseline

- Validate G0 timing and correctness.
- Establish stable benchmark operating conditions.
- Select representative G0 block dimensions.

### Phase B — Individual Optimizations

- Implement and benchmark G1.
- Implement and benchmark G2.
- Identify the effect of tiling and coarsening independently.

### Phase C — Combined Optimization

- Implement and benchmark G3.
- Compare against G0, G1, and G2.
- Investigate whether the individual optimizations provide complementary benefits.

### Phase D — Kernel Fusion

- Implement G4A and G4B.
- Compare naive fusion against shared-memory fusion.
- Compare against equivalent separate-kernel implementations.

### Phase E — Final Validation

- Select the fastest validated configuration from each implementation.
- Execute three independent benchmark runs.
- Collect correctness results.
- Collect representative profiling metrics where available.
- Produce a consolidated architecture comparison.

## 16. Final Comparison Requirements

Produce a summary containing:

| Implementation | Optimization |
|---|---|
| G0 | Basic SIMT |
| G1 | Shared-memory tiling |
| G2 | Thread coarsening |
| G3 | Tiling and coarsening |
| G4A | Naive kernel fusion |
| G4B | Shared-memory kernel fusion |

For each implementation, report:

- Selected block dimensions.
- Selected coarsening factor.
- Median kernel latency.
- GPU-resident host latency.
- Host-to-host latency.
- Median-based FPS.
- Speedup relative to G0.
- Speedup relative to controlled scalar CPU.
- Speedup relative to optimized OpenMP + NEON.
- Correctness mismatch counts.

Do not assume that each optimization must outperform the previous implementation.

A correctly measured performance regression is a valid architectural result.

## 17. Build Configuration

Extend the existing CUDA build configuration.

Use the same CUDA architecture, compiler options, and numerical settings as G0.

For Jetson Orin Nano, target `sm_87` where supported.

Do not enable fast-math options that change numerical behavior.

Preserve CPU-only build support.

Avoid unnecessary external dependencies.

## 18. Documentation

Update CUDA documentation with:

- Architectural motivation for G1 through G4.
- Shared-memory and halo-loading organization.
- Thread-coarsening mappings.
- Combined tiling and coarsening organization.
- Kernel-fusion dataflow.
- Synchronization requirements.
- Memory-traffic analysis.
- Resource and occupancy tradeoffs.
- Build instructions.
- Benchmark commands.
- Correctness methodology.
- Performance comparison.
- Known limitations.

## 19. Final Deliverables

Provide:

1. G1 shared-memory tiled Sobel.
2. G2 thread-coarsened grayscale and Sobel.
3. G3 tiled and coarsened Sobel.
4. G4A naive fused grayscale and Sobel.
5. G4B shared-memory fused grayscale and Sobel.
6. Integrated CUDA benchmark modes.
7. Configurable block dimensions and coarsening factors.
8. Bit-exact correctness verification.
9. Extended CSV reporting.
10. Updated build configuration.
11. Updated documentation.
12. Reproducible benchmark commands.
13. Representative profiling commands.
14. Consolidated G0-G4 performance summary.
15. Summary of modified files and remaining limitations.

The implementation scope ends at G4.

Do not introduce unified memory, mapped memory, CUDA Graphs, asynchronous multistream processing, or neural networks.

If Jetson hardware is unavailable, report the extent of local build and correctness validation without fabricating target-hardware performance results.
