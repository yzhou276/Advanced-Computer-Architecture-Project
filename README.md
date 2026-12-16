# Fixed-Point Grayscale and Sobel Benchmark

This project compares a 640 × 480 RGB888 grayscale and Sobel pipeline on the
NVIDIA Jetson Orin Nano and the ZedBoard FPGA. The Jetson experiments cover
serial C++, `std::thread`, OpenMP, ARM NEON, and CUDA. The ZedBoard RTL processes
a video stream through grayscale conversion, line buffering, and Sobel edge
detection.

## Repository layout

| Path | Contents |
| --- | --- |
| [`src/processor/`](src/processor/) | C++17 serial reference, CPU and CUDA benchmarks, shared arithmetic, and byte-for-byte correctness tests |
| [`src/processor/openMP/`](src/processor/openMP/) | Row scheduling and shared or separate OpenMP regions |
| [`src/processor/neon/`](src/processor/neon/) | Scalar control, compiler vectorization, OpenMP SIMD, ARM NEON intrinsics, and OpenMP plus NEON |
| [`src/processor/cuda/`](src/processor/cuda/) | CUDA baseline and variants for shared tiling, thread coarsening, and kernel fusion |
| [`src/fpga/`](src/fpga/) | Verilog and VHDL for OV7670 capture, Zynq and AXI VDMA integration, video selection, the Sobel datapath, and VGA output |
| [`src/infra/python/`](src/infra/python/) | RGB888 conversion and viewing, PNG validation, raw output visualization, and repeated CPU benchmark runs |
| [`src/matlab/`](src/matlab/) | Fixed-point grayscale and Sobel reference with `fi` arithmetic |
| [`src/img/`](src/img/) | JWST and Annapolis Dock images, including ready-to-run RGB888 fixtures |
| [`results/`](results/) | Recorded Jetson timing CSVs and logs for manual threading, OpenMP, NEON, and CUDA, plus sample JWST CPU outputs |
| [`reports/`](reports/) | Project proposals, status reports, and final project materials |

## Pixel format and arithmetic

The software benchmarks read one headerless RGB888 frame in row-major R, G, B
order (921,600 bytes). Grayscale is `(77R + 150G + 29B) >> 8`. The shared C++
implementation uses a 32-bit unsigned sum and truncates the low eight bits.
The Sobel gradients use signed arithmetic and the kernels below.

```text
Gx           Gy
-1  0  1      1  2  1
-2  0  2      0  0  0
-1  0  1     -1 -2 -1
```

Each gradient is within ±1,020. The unscaled magnitude is `abs(Gx) + abs(Gy)`.
The software writes three 307,200-byte planes. `gray.raw` stores grayscale,
`sobel.raw` stores `magnitude >> 4`, and `edges.raw` stores 255 above a magnitude
of 200 and zero otherwise. Both Sobel planes zero the outer one-pixel border.
The [shared C++ header](src/processor/include/fixed_point.hpp) defines these rules.

The RTL grayscale converters use the same weights and truncation. The FPGA Sobel
detector compares the full-width magnitude against a programmable threshold.
Matching FPGA and software frames additionally requires validating threshold
configuration, stream alignment, and border behavior. The checked-in hardware
sources depend on the Vivado block design and generated IP for a board build.

## Build and run

Run these commands from the repository root on Linux or Jetson. The portable
reference requires a C++17 compiler. The `legacy` target below also requires
GNU Make and OpenMP support.

```sh
g++ -std=c++17 -O2 -Wall -Wextra -pedantic -Isrc/processor/include \
    src/processor/src/main.cpp src/processor/src/cpu/sobel_cpu.cpp -o sobel_cpu

image=src/img/original/JWST_first_image_640x480_rgb888.raw
./sobel_cpu "$image" cpu_output

make -f src/processor/neon/Makefile legacy
./build/processor-neon/test_cpu "$image"
./build/processor-neon/benchmark_cpu "$image" 1000 all
```

- See the [processor guide](src/processor/README.md) for OpenMP schedules,
  AArch64 NEON builds and compiler flags, correctness tests, and profiling.
- Use the [CUDA guide](src/processor/cuda/README.md) on Jetson for the `sm_87`
  build, validation modes, and block and coarsening sweeps.
- Run `python src/infra/python/run_jetson_benchmarks.py --help` for repeated
  manual-thread runs. The converter and RGB viewer use Tkinter and Pillow.
  The PNG validator and output viewer use Pillow.
- For the [MATLAB model](src/matlab/sobel_test_using_python_compressed_image.m),
  set `inputRawFile` to a fixture or supply the expected
  `rgb888_640_480_raw.raw` in the working directory. The script uses Fixed-Point
  Designer and displays the scaled Sobel and binary edge images.

## Reading benchmark results

The CPU and CUDA tools run warmups and repeated trials on preloaded images.
Compare medians for the same input, stage, and timing scope. CPU grayscale,
Sobel, and combined times use a steady host clock. CUDA event times measure
device execution. Host-wall measurements distinguish execution with resident
GPU buffers, host-to-device and device-to-host transfers, and the full
host-to-host path. Fused CUDA variants report combined execution. FPS derived
from the median is a processing rate. The timed runs exclude camera capture,
file I/O, and display.

The FPGA's steady-state initiation interval is one pixel per clock under
continuous valid input without backpressure. At 640 × 480, the ideal active-pixel
frame periods are 3.072 ms at 100 MHz and 1.536 ms at 200 MHz. These analytical
periods exclude pipeline fill, blanking, and buffering. Board throughput and
first-pixel latency require separate measurement.
