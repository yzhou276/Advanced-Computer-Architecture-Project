# Fixed-point grayscale and Sobel processor

```text
src/processor/
├── include/       Shared fixed-point rules, RGB888 input, and CPU interfaces
├── src/
│   ├── cpu/       Serial and std::thread implementations
│   └── main.cpp   Serial raw-frame command
├── benchmarks/    CPU timing and per-mode pixel comparisons
└── tests/         Standalone CPU correctness checks
```

The OpenMP backend and its interface live in `openMP/`.
The controlled scalar and ARM NEON experiments live in `neon/`.
The fixed-point rules and raw-frame input utilities live in `include/`.

## Build and run the serial reference

Use a C++17 compiler. Run the commands from the repository root on Jetson or Linux.

```sh
g++ -std=c++17 -O2 -Wall -Wextra -pedantic -Isrc/processor/include \
    src/processor/src/main.cpp src/processor/src/cpu/sobel_cpu.cpp -o sobel_cpu
./sobel_cpu src/img/original/annapolis_dock_640x480_rgb888.raw cpu_output
```

The input is one headerless 640 × 480 frame with three consecutive unsigned
8-bit bytes per pixel in R, G, B order. Rows are packed left to right, top to
bottom. The input must be exactly 921,600 bytes. The tool creates the output
directory, whose parent must already exist. Each output is a headerless,
row-major 640 × 480 frame with one unsigned byte per pixel (307,200 bytes).

| File | Pixel value |
| --- | --- |
| `gray.raw` | `(77R + 150G + 29B) >> 8` |
| `sobel.raw` | `(|Gx| + |Gy|) >> 4` |
| `edges.raw` | 255 if `|Gx| + |Gy| > 200`, otherwise 0 |

The equations follow the [MATLAB reference](../matlab/sobel_test_using_python_compressed_image.m).
The grayscale products and sum fit in unsigned 16 bits (maximum sum 65,280).
The shift truncates the fractional part. Grayscale output contains one copy of
each value, corresponding to any channel of MATLAB's replicated RGB grayscale.

The Sobel kernels are applied to grayscale neighborhoods in image row order.

```text
     Gx           Gy
  -1  0  1     1  2  1
  -2  0  2     0  0  0
  -1  0  1    -1 -2 -1
```

Each gradient is in −1,020 to 1,020 and fits in the reference's signed 11 bits.
The L1 magnitude is at most 2,040 and fits in unsigned 12 bits. C++ uses wider
integer intermediates and truncates four low magnitude bits for the scaled
output. The threshold uses the unscaled magnitude. All intermediates fit
without wraparound or saturation. Both Sobel outputs set the outer one-pixel
border to zero.

## CPU thread scaling

Build the benchmark from the repository root.

```sh
g++ -std=c++17 -O2 -Wall -Wextra -pedantic -pthread -Isrc/processor/include \
    src/processor/benchmarks/benchmark_cpu.cpp src/processor/src/cpu/sobel_cpu.cpp \
    src/processor/src/cpu/sobel_cpu_threaded.cpp -o benchmark_cpu
./benchmark_cpu src/img/original/annapolis_dock_640x480_rgb888.raw 300
```

The benchmark runs the original serial implementation and then 1, 2, 3, 4,
and 6 workers. Each stage assigns contiguous, non-overlapping output rows to
workers. Grayscale joins every worker before Sobel starts. Sobel reads the
neighboring grayscale rows in place. The benchmark aligns each output plane
to 64 bytes, so the 640-byte row stride keeps worker boundaries on 64-byte
cache-line boundaries.

Each mode uses 10 warmup frames. The benchmark reports exact mismatch counts
for grayscale, scaled Sobel, and thresholded edges on stderr and fails on any
mismatch. CSV on stdout reports mean and median latency, reciprocal FPS,
median-based speedup (serial median divided by threaded median), and parallel
efficiency (speedup divided by worker count). Combined latency is measured
from the start of grayscale to the end of Sobel within each frame. All
timings use `std::chrono::steady_clock` and include worker creation and joins.
The trials reuse preallocated buffers and exclude file I/O, pixel comparisons,
and camera capture.

On Linux, select a single mode (`serial`, `1`, `2`, `3`, `4`, or `6`) to
profile it with `perf stat` where the PMU events are available and permitted.

```sh
perf stat -e cache-misses,cycles,instructions -- \
    ./benchmark_cpu src/img/original/annapolis_dock_640x480_rgb888.raw 2000 3
```

Hardware counters cover the whole process, including setup, warmup, and the
threaded mode's one-time serial comparison. A single threaded mode leaves
speedup and efficiency blank. Run all modes to compute those values against
the measured serial baseline on the same machine.

## OpenMP benchmark

Build with the same optimization flags and enable OpenMP. Run from the
repository root on Jetson or Linux.

```sh
g++ -std=c++17 -O2 -Wall -Wextra -pedantic -pthread -fopenmp \
    -Isrc/processor/include -Isrc/processor/openMP \
    src/processor/benchmarks/benchmark_cpu.cpp src/processor/src/cpu/sobel_cpu.cpp \
    src/processor/src/cpu/sobel_cpu_threaded.cpp src/processor/openMP/sobel_openmp.cpp \
    -o benchmark_cpu_openmp
./benchmark_cpu_openmp src/img/original/annapolis_dock_640x480_rgb888.raw \
    300 openmp 10 > openmp_results.csv
```

The `openmp` mode measures serial, the existing std::thread configurations,
and OpenMP with 1 through 6 requested threads, all three schedules, and both
region variants. Static is the API default and uses contiguous row blocks.
Dynamic uses one-row chunks and guided uses a one-row minimum. The shared
region has a barrier after grayscale so every Sobel row can read its halo.
The benchmark disables dynamic adjustment of team size. The CSV records the
requested and actual team sizes for each stage and uses the actual size for
parallel efficiency. The final argument sets the warmup count and accepts
zero. Trials must be positive.

Standalone grayscale and Sobel rows measure calls that each enter and
leave their own parallel region. For the separate variant, combined latency
spans those two calls. For the shared variant, combined latency comes from
a separately timed call that enters one region and includes the grayscale
barrier. Its standalone stage rows still measure the individual stage APIs.
All timings use host wall-clock time and include the OpenMP schedule setup,
team entry and exit, and synchronization. Each run reuses allocated buffers
and excludes file I/O, correctness checks, console output, and camera
capture. The benchmark checks all three output planes against serial before
timing each configuration.

Keep the build command and the benchmark's stderr with the CSV. On Jetson,
record the CPU and power settings with `lscpu`, `nvpmodel -q`, and
`jetson_clocks --show`. Record any affinity settings such as
`OMP_PROC_BIND` and `OMP_PLACES` when comparing runs.

## CPU correctness tests

The test compares grayscale, scaled Sobel, and thresholded edges byte for
byte for all supported worker counts. It checks synthetic constant and edge
frames and accepts optional raw frames. Each check reports the mismatch count
and maximum absolute pixel difference.

```sh
g++ -std=c++17 -O2 -Wall -Wextra -pedantic -pthread -Isrc/processor/include \
    src/processor/tests/test_cpu.cpp src/processor/src/cpu/sobel_cpu.cpp \
    src/processor/src/cpu/sobel_cpu_threaded.cpp -o test_cpu
./test_cpu src/img/original/annapolis_dock_640x480_rgb888.raw \
    src/img/original/JWST_first_image_640x480_rgb888.raw
```

To include OpenMP, build and run the same test with the backend linked.
The OpenMP checks cover every thread count, schedule, and region variant,
including uneven row division and images with no valid Sobel neighborhoods.

```sh
g++ -std=c++17 -O2 -Wall -Wextra -pedantic -pthread -fopenmp \
    -Isrc/processor/include -Isrc/processor/openMP \
    src/processor/tests/test_cpu.cpp src/processor/src/cpu/sobel_cpu.cpp \
    src/processor/src/cpu/sobel_cpu_threaded.cpp src/processor/openMP/sobel_openmp.cpp \
    -o test_cpu_openmp
./test_cpu_openmp src/img/original/annapolis_dock_640x480_rgb888.raw \
    src/img/original/JWST_first_image_640x480_rgb888.raw
```

## ARM NEON on Jetson Orin Nano

Build from the repository root with GNU Make and AArch64 GCC. The default target
flags tune for the Cortex-A78AE. If the Jetson's GCC rejects that CPU name, use
`TARGET_FLAGS=-march=armv8-a` with a fresh build directory for all variants in
the comparison. On other architectures the default build produces the existing
CPU executables, and the explicit `neon` target requires an AArch64 compiler.

```sh
make -f src/processor/neon/Makefile -j6 neon assembly
./build/processor-neon/test_cpu_neon \
    src/img/original/JWST_first_image_640x480_rgb888.raw \
    src/img/original/annapolis_dock_640x480_rgb888.raw

OMP_PROC_BIND=false \
    ./build/processor-neon/benchmark_cpu_neon \
    src/img/original/JWST_first_image_640x480_rgb888.raw \
    1000 dlp 10 > neon_dlp_1000.csv
```

`dlp` compares the existing serial and manual threading paths, controlled
scalar, compiler auto-vectorization, `omp simd`, explicit NEON, and three
static OpenMP sweeps with 1 through 6 requested threads. The sweeps use the
existing OpenMP loops, controlled scalar row kernels, or explicit NEON row
kernels. To select a smaller experiment, replace `dlp` with `scalar`,
`auto_vectorized`, `omp_simd`, `neon`, `openmp_scalar`, or `openmp_neon`.
Each selection measures existing serial and controlled scalar as baselines.
The original `all`, `serial`, numeric worker counts, and `openmp` retain their
existing CSV formats and mode selection. For trial-count sensitivity, repeat
with `100`, `500`, `1000`, `2000`, and `5000` trials and distinct output filenames.
Record the GCC version, build command, power mode, CPU clocks, and affinity
alongside the CSV. Leave OpenMP binding disabled for the full sweep so the
manual workers can inherit the process's CPU affinity without an OpenMP
binding narrowing it.

### Row kernels and assembly

Each NEON grayscale iteration loads 48 interleaved bytes with `vld3q_u8`,
deinterleaves 16 pixels and computes two eight-lane unsigned 16-bit sums.
The maximum sum is 65,280. A shift by eight truncates before storing 16
grayscale bytes. The row finishes with the common scalar kernel if fewer
than 16 pixels remain.

Sobel advances eight output pixels at a time. Overlapping eight-byte loads
from the top, middle, and bottom rows supply each lane's 3 × 3 window. The
positive side sums fit in signed 16 bits and the gradient differences span
−1,020 to +1,020. The sum of absolute gradients is bounded by 2,040. The kernel
shifts the magnitude by four and compares the unscaled magnitude strictly
against 200. Each vector has a valid right-hand neighbor, remaining interior
pixels go through the shared scalar math, and the traversal zeros the entire
one-pixel border. Images narrower or shorter than three pixels have zero Sobel
outputs. OpenMP assigns complete output rows and its shared pipeline waits at
the grayscale barrier before reading neighboring rows.

The three compiler-driven variants build the same row source in separate
objects at `-O3`. Controlled scalar disables GCC loop and SLP vectorization,
auto-vectorization enables `-ftree-vectorize`, and the directive build also
enables `-fopenmp-simd` and marks the inner loops. The directive mode uses one
CPU thread. The manual NEON object disables compiler vectorization so its
scalar tails stay scalar and the packed operations come from the intrinsics.
Historical CPU kernels keep `-O2`. The OpenMP row wrappers for the DLP
experiments use `-O3 -fopenmp` with either the controlled scalar or NEON
object linked separately.

`make assembly` with the same Makefile writes disassembly to
`build/processor-neon/*.asm`. GCC emits `*.vec.txt` reports for the existing
serial, auto-vectorized, and directive builds. AArch64 GCC 13.3 reported no
vectorized loops for the existing serial implementation at `-O2`, with
diagnostics about alias checks and Sobel access patterns. It reported 16-byte
and 8-byte vector paths for both row loops in the auto-vectorized and
directive builds. Their reports also contain failed intermediate attempts,
including a multiple-data-reference diagnostic during RGB load analysis.
The controlled scalar row disassembly contained no packed vector operations.
Representative instructions from the manual NEON object were:

```asm
ld3     {v4.16b-v6.16b}, [x4], #48
umull   v0.8h, v4.8b, v20.8b
umlal2  v1.8h, v5.16b, v16.16b
uaddl   v3.8h, v1.8b, v2.8b
abs     v0.8h, v0.8h
cmhi    v1.8h, v0.8h, v17.8h
shrn    v0.8b, v0.8h, #4
```

Instruction selection and compiler diagnostics can vary by GCC release.

### Timing and CSV

The benchmark uses the fixed 640 × 480 RGB888 frame and preallocated buffers.
It measures mean and median wall-clock latency and derives FPS from
processing time. Standalone OpenMP stage timings include team entry and exit.
The combined OpenMP timing measures one shared region, including the
interstage barrier. The serial, manual-thread, and single-thread SIMD combined
measurements span their grayscale and Sobel calls. File I/O, allocations,
console output, pixel comparisons, and camera capture are outside the samples.

The DLP CSV preserves the existing leading metric columns and appends
requested and actual team sizes, vectorization mode, schedule, region, trial
and warmup counts, kernel compiler flags, and these median-based metrics:

| Field | Calculation |
| --- | --- |
| `median_speedup` | Existing serial latency divided by mode latency |
| `scalar_relative_speedup` | Controlled scalar latency divided by mode latency |
| `normalized_scaling_speedup` | The same threaded implementation at one thread divided by its latency at N threads |
| `scaling_efficiency_pct` | 100 × normalized scaling speedup divided by actual team size |

Thread efficiency fields are blank for single-thread-only variants.
`scalar_relative_speedup` measures single-core DLP for the single-thread SIMD
rows and combined TLP plus DLP for OpenMP + NEON. The `compiler_flags` field
describes the default kernel build flags. Retain the build command if passing
custom `CPPFLAGS` or `CXXFLAGS`.

Correctness and instruction checks can run under AArch64 emulation. Use the
physical Jetson for timing and CPU-counter comparisons. The benchmark stays
at 640 × 480, while the correctness suite also exercises minimum dimensions,
SIMD tails, uneven row divisions, and values around the edge threshold.
The AArch64 suite passed under UBSan, and a separate guard-page check covered
widths 1 through 65 and heights 1 through 13 with buffers at either page
boundary. The local QEMU setup faulted even on a minimal ASan probe, so
AddressSanitizer validation remains pending.

## Basic CUDA on Jetson Orin Nano

Build from the repository root with CUDA's `nvcc` and a supported C++17 GCC.
The Makefile targets Orin's `sm_87` by default. The existing CPU builds run
independently of CUDA.

```sh
nvcc --version
make -f src/processor/cuda/basic/Makefile -j6
image=src/img/original/JWST_first_image_640x480_rgb888.raw
gpu=./build/processor-cuda/benchmark_gpu_cuda
"$gpu" "$image" 1 check 0

"$gpu" "$image" 1000 basic 10 > cuda_basic_1000.csv 2> cuda_basic_1000.log
"$gpu" "$image" 1000 basic_sweep 10 > cuda_sweep_1000.csv 2> cuda_sweep_1000.log
"$gpu" "$image" 1000 basic 10 32x8 > cuda_32x8_1000.csv 2> cuda_32x8_1000.log
```

The arguments are input, timed trials (default 1,000), mode (default
`basic`), warmups (default 10), and an optional block as `XxY`.
`basic` defaults to 16×16. `basic_sweep` tests 8×8, 16×8, 16×16, 32×4,
32×8, and 32×16, using the same shape for both kernels in each pass.
`check` runs the supplied fixture and synthetic black, white, edge,
threshold, and seeded random inputs across the sweep. Its trial and
warmup arguments are positional placeholders. Specify a block in
`check` to test just that shape. The fixture loader expects a 640×480
RGB888 frame. The CUDA processor itself accepts other positive dimensions
within allocation and device grid limits.

Record the input, GPU diagnostics from stderr, `nvpmodel -q`,
`jetson_clocks --show`, CPU affinity, and build command. Repeat the
sweep into distinct files to check run-to-run variation. The build uses
`-O3 -lineinfo -arch=sm_87` for CUDA. AArch64 CPU references default to
`-mcpu=cortex-a78ae`; if GCC rejects that name, set
`CPU_TARGET_FLAGS=-march=armv8-a` with a fresh build directory.

### Execution and timing

Each CUDA thread writes one pixel of grayscale or one pixel of both
Sobel output planes. A 2D grid covers the image with ceiling division
and bounds checks. The x index varies fastest in a block, so neighboring
x threads access consecutive output locations and nearby input bytes.
At 640×480, a 16×16 block gives a 40×30 grid with 1,200 blocks,
307,200 logical threads, and 9,600 logical warps at 32 threads per warp.
Logical grid size describes the launch. The GPU schedules the work on
its streaming multiprocessors.

RGB888, the intermediate grayscale plane, and both Sobel outputs use
preallocated global-memory buffers. The kernels call the same integer
helpers as the CPU reference. Each interior Sobel thread reads its
3×3 neighborhood from global memory and each border thread writes zeros.
Both kernels run in the same default stream, which orders grayscale
before Sobel. The combined pass keeps grayscale on the GPU between launches.

| CSV timing scope | Measurement boundary |
| --- | --- |
| `kernel` | CUDA events around grayscale, Sobel, or the ordered two-kernel sequence with inputs already on the GPU |
| `gpu_resident_host_wall` | Host wall-clock time from submitting both kernels through stream synchronization |
| `transfer`, `h2d` | Host wall-clock time for explicit RGB upload and synchronization, 921,600 bytes |
| `transfer`, `d2h` | Host wall-clock time for downloading grayscale, scaled magnitude, and edges and synchronizing, 921,600 bytes |
| `host_to_host` | Host wall-clock time for RGB upload, both kernels, all three downloads, and synchronization, 1,843,200 copied bytes |

All copies use ordinary pageable host memory. The Jetson's shared
physical DRAM still incurs the logical CUDA copy costs measured here.
Events, allocations, file I/O, validation, and camera capture are outside
the timed passes. The combined event pass uses one event pair around both
launches. Host-wall and event timings use different clocks and boundaries.

CSV goes to stdout and diagnostics to stderr. In addition to the common
latency and FPS fields, the CSV records timing scope, block and per-grid
geometry, copy bytes, median pixel throughput, and speedups against
contemporaneous serial and controlled scalar runs. On AArch64 the
benchmark also measures the existing six-thread OpenMP + NEON processor
and records its actual team size. On other hosts the optimized CPU
speedup column is blank. Use the `host_to_host` row for end-to-end
processor comparisons. Kernel-only and resident host-wall speeds
describe GPU-resident workloads. Transfer rows have no CPU-relative
speedup, and GPU rows have no CPU parallel efficiency.

### Correctness and profiling

Run with the same fixture and block configuration when comparing tooling
output. For performance, use the ordinary benchmark commands above.

```sh
compute-sanitizer --tool memcheck --error-exitcode 1 \
    "$gpu" "$image" 1 check 0 17x9

nsys profile --trace=cuda,osrt -o cuda_basic_timeline \
    "$gpu" "$image" 3 basic 1

ncu --list-sections
ncu --query-metrics
ncu --kernel-name-base function \
    --kernel-name 'regex:(grayscale_basic_kernel|sobel_basic_kernel)' \
    --launch-count 4 --section LaunchStats --section Occupancy \
    -o cuda_basic_kernels "$gpu" "$image" 3 basic 1
```

Use the Systems timeline to examine launch, copy, and synchronization
boundaries. Use the available Compute sections for occupancy, registers,
warp stalls, and memory/cache behavior. Tool versions, GPU counter
permissions, and available sections vary by JetPack installation.
See the [Nsight Systems guide](https://docs.nvidia.com/nsight-systems/UserGuide/index.html)
and [Nsight Compute CLI guide](https://docs.nvidia.com/nsight-compute/NsightComputeCli/).

Local GPU tests exercised both fixtures and odd image and block dimensions
on an RTX 3080. The local WSL GPU debugger blocked Compute Sanitizer
initialization. Run the sanitizer check, correctness tests, and timing and
profiling sweeps on Jetson.

## CUDA optimization experiments (G0–G4)

The same `benchmark_gpu_cuda` executable supports the full pipeline matrix.
Every configuration returns grayscale, scaled Sobel magnitude, and thresholded
edges, including the two fused variants.

| Stage | Mode | Grayscale and Sobel organization |
| --- | --- | --- |
| G0 | `basic` | Separate global-memory kernels |
| G1 | `tiled` | G0 grayscale, then shared-memory Sobel with a one-pixel halo |
| G2 | `coarsened`, `coarsened_sobel` | Global-memory Sobel with 1, 2, 4, or 8 horizontal outputs per thread. The Sobel-only mode retains G0 grayscale |
| G3 | `tiled_coarsened` | G0 grayscale, then shared-memory Sobel with 1, 2, or 4 horizontal outputs per thread |
| G4A | `fused_naive` | One launch. Each thread converts its own pixel and the eight RGB neighbors it needs |
| G4B | `fused_tiled` | One launch. Threads cooperatively convert an RGB tile plus halo into shared grayscale, then compute Sobel |

For coarsening factor C, output lane k uses `threadIdx.x + k * blockDim.x`,
so adjacent threads still access adjacent pixels in each iteration. In G1,
G3, and G4B all threads participate in loading and reach the block barrier
before output bounds checks. A tile producing `Bx*C` by `By` outputs uses
`(Bx*C + 2)*(By + 2)` shared bytes. For a complete tile the nominal Sobel
input-reference ratio is `8*Bx*C*By / shared_bytes`. Hardware caching,
bank conflicts, and partial tiles affect actual transactions. G4B writes
grayscale once per owned pixel and consumes neighboring grayscale directly
from shared memory. Halo loaders never write neighboring outputs.

From the directory containing `src/`, build and validate on Jetson:

```sh
make -f src/processor/cuda/basic/Makefile -j6
gpu=./build/processor-cuda/benchmark_gpu_cuda
image=src/img/original/JWST_first_image_640x480_rgb888.raw
"$gpu" "$image" 1 check_all 0 2> cuda_g0_g4_correctness.log
compute-sanitizer --tool memcheck --error-exitcode 1 "$gpu" "$image" 1 check_all 0
compute-sanitizer --tool synccheck --error-exitcode 1 "$gpu" "$image" 1 check_all 0
```

`check_all` tests the full matrix on the fixture and synthetic frames,
including zero borders, partial tiles, odd dimensions, and an exact threshold
case. For a single variant use, for example, `check_tiled_coarsened 0 17x9 4`
after the fixture and trial-count arguments.

Use `all` for the full timing matrix or a named mode with an optional
`XxY` block and factor. Append `_sweep` to a mode to benchmark its matrix.
`fused_sweep` includes both fused variants. G0 and G1 use the six basic
block shapes. G2 and G3 use 16×8 and 32×4. G4 uses 16×8, 16×16, 32×4,
and 32×8. Optimized runs also measure same-block G0 references.

```sh
"$gpu" "$image" 1000 tiled_coarsened 100 32x4 4 > cuda_g3_32x4_c4.csv
for run in 1 2 3; do
    OMP_PROC_BIND=false "$gpu" "$image" 1000 all 100 \
        > "cuda_g0_g4_run${run}.csv" 2> "cuda_g0_g4_run${run}.log" || break
done
```

Use the same power mode, clock settings, and input for all repetitions.
The CSV preserves its existing prefix and adds coarsening, output-tile
geometry, shared bytes, kernel count, output contract, and matched G0
speedup. For a combined two-kernel row, the main grid describes Sobel and
`grayscale_grid_x` gives the grayscale grid width at the same grid height.
Transfer rows have zero launches and retain the pipeline geometry as
configuration metadata. Fused modes have only combined compute timings.
Compare host-to-host for CPU-resident inputs and outputs, and compare kernel
rows separately for GPU-resident workloads. Each G0 speedup compares the
same timing scope and block shape within its run.

After the sweep, profile the selected block and factor for each variant.
The examples use G3 with 32×4 and factor 4:

```sh
nsys profile --trace=cuda,osrt -o cuda_g3_timeline \
    "$gpu" "$image" 3 tiled_coarsened 1 32x4 4
ncu --kernel-name-base function --kernel-name 'regex:sobel_tiled_kernel' \
    --launch-count 4 --section LaunchStats --section Occupancy \
    -o cuda_g3_kernels "$gpu" "$image" 3 tiled_coarsened 1 32x4 4
make -f src/processor/cuda/basic/Makefile BUILD=build/processor-cuda-resources \
    NVCC_FLAGS=-Xptxas=-v
```

For the presentation, select configurations by the median of the three
host-to-host medians and report the range across runs. Include matched
kernel and GPU-resident host timings, FPS, CPU and G0 speedups, and the
correctness counts for the selected runs. Occupancy and measured traffic
require profiling. The compiler resource report gives registers and
spills, and tile geometry gives the dynamic shared allocation.
