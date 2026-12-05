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
