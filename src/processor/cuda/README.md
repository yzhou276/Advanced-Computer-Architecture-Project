# Run the CUDA Sobel benchmarks on Jetson

All modes use the same executable. They take a 640×480 packed RGB888
frame and produce grayscale, scaled Sobel magnitude, and thresholded edges.
Run the commands below from the directory containing `src/`.

## Build and set up

```bash
make -f src/processor/cuda/basic/Makefile -j6
gpu=./build/processor-cuda/benchmark_gpu_cuda
image=src/img/original/JWST_first_image_640x480_rgb888.raw
mkdir -p results/cuda/independent
out=results/cuda/independent
```

The Makefile defaults to `sm_87` for Jetson Orin Nano. The command format is
`benchmark_gpu_cuda IMAGE [TRIALS] [MODE] [WARMUPS] [BLOCK] [FACTOR]`.
Defaults are 1,000 timed trials, `basic` mode, 10 warmups, a 16×16 block,
and factor 1. Enter block dimensions as `XxY`, for example `32x4`.
The factor is the number of horizontal output pixels assigned to a thread
in the coarsened stage.

## Benchmark one mode at a time

Run any line independently. These examples hold the block shape, image,
trial count, and warmups constant. G2 and G3 use factor 4.

```bash
# G0 — Separate grayscale and Sobel kernels using global memory.
"$gpu" "$image" 1000 basic 100 32x4 > "$out/g0.csv" 2> "$out/g0.log"

# G1 — G0 grayscale and shared-memory tiled Sobel.
"$gpu" "$image" 1000 tiled 100 32x4 > "$out/g1.csv" 2> "$out/g1.log"

# G2 — Coarsened grayscale and Sobel using global memory.
"$gpu" "$image" 1000 coarsened 100 32x4 4 > "$out/g2.csv" 2> "$out/g2.log"

# G2 Sobel-only control — G0 grayscale and coarsened Sobel.
"$gpu" "$image" 1000 coarsened_sobel 100 32x4 4 > "$out/g2_sobel.csv" 2> "$out/g2_sobel.log"

# G3 — G0 grayscale and shared-memory tiled, coarsened Sobel.
"$gpu" "$image" 1000 tiled_coarsened 100 32x4 4 > "$out/g3.csv" 2> "$out/g3.log"

# G4A — One fused kernel that converts each thread's RGB neighborhood.
"$gpu" "$image" 1000 fused_naive 100 32x4 > "$out/g4a.csv" 2> "$out/g4a.log"

# G4B — One fused kernel that shares the grayscale tile and halo.
"$gpu" "$image" 1000 fused_tiled 100 32x4 > "$out/g4b.csv" 2> "$out/g4b.log"
```

G2 accepts factors 1, 2, 4, and 8. G3 accepts 1, 2, and 4.
Omit the factor for G0, G1, and G4. Use fresh output filenames for repeats
because the shell's `>` redirection replaces existing files.

## Check correctness independently

Prefix any mode with `check_` to compare the fixture and synthetic images
against the serial reference without running timing trials. In these commands,
`1` and `0` are positional placeholders for trials and warmups.

```bash
"$gpu" "$image" 1 check_basic 0 32x4
"$gpu" "$image" 1 check_tiled 0 32x4
"$gpu" "$image" 1 check_coarsened 0 32x4 4
"$gpu" "$image" 1 check_coarsened_sobel 0 32x4 4
"$gpu" "$image" 1 check_tiled_coarsened 0 32x4 4
"$gpu" "$image" 1 check_fused_naive 0 32x4
"$gpu" "$image" 1 check_fused_tiled 0 32x4
```

A passing run exits with status 0 and reports zero mismatches for each
output checked. Omitting the block runs that variant's predefined sweep.
To time the predefined configurations, append `_sweep` to the benchmark
mode and omit the block and factor. For example:

```bash
"$gpu" "$image" 1000 tiled_coarsened_sweep 100 > "$out/g3_sweep.csv" 2> "$out/g3_sweep.log"
```

## Run all modes in one sweep

From the same shell where you set `gpu`, `image`, and `out`, run:

```bash
# Verify every configuration against the serial reference.
"$gpu" "$image" 1 check_all 0 2> "$out/all_correctness.log"

# Benchmark the full G0–G4 matrix after correctness passes.
"$gpu" "$image" 1000 all 100 > "$out/all.csv" 2> "$out/all.log"
```

`all` runs the predefined block and factor sweeps for G0, G1, both G2 modes,
G3, and both G4 modes. It writes one CSV with the CPU references and matched
G0 speedups. This command uses 1,000 timed trials and 100 warmups per
configuration and timing scope. Omit the block and factor arguments when
using `all` or `check_all`.

## Read the results

Each optimized benchmark measures a fresh same-block G0 reference and
includes CPU reference rows. To find the requested implementation, filter
the CSV's `mode` column, for example `cuda_tiled_coarsened` for G3.
`g0_speedup` compares medians for the same stage, timing scope, and block shape.

For pipeline comparisons, use the `combined` rows and compare matching
`timing_scope` values. `kernel` uses CUDA events with the input already on
the GPU. `gpu_resident_host_wall` includes host submission and synchronization.
`host_to_host` also includes RGB upload and the download of all three outputs.
Fused modes report combined compute timings because they run one kernel.

See the [processor README](../README.md) for profiling and timing methodology
and the [implementation plan](IMPLEMENTATION_PLAN.md) for the experiment matrix.
