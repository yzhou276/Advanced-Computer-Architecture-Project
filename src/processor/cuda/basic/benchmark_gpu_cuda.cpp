/**
 * @file benchmark_gpu_cuda.cpp
 * @brief Verify the basic CUDA processor and benchmark distinct timing boundaries.
 */
#include <array>
#include <cstdint>
#include <exception>
#include <iomanip>
#include <iostream>
#include <limits>
#include <random>
#include <string>
#include <string_view>
#include <vector>

#include "benchmark_common.hpp"
#include "dlp_processor.hpp"
#include "raw_input.hpp"
#include "sobel_cpu.hpp"
#include "sobel_cuda.hpp"

#ifdef PROCESSOR_CUDA_NEON
#include <omp.h>
#include "dlp_openmp.hpp"
#endif

namespace {

using namespace processor;
using namespace processor::benchmark;
using Bytes = std::vector<std::uint8_t>;
constexpr std::array block_sweep{CudaBlock{8, 8}, CudaBlock{16, 8}, CudaBlock{16, 16},
                                 CudaBlock{32, 4}, CudaBlock{32, 8}, CudaBlock{32, 16}};
constexpr std::array stage_names{"grayscale", "sobel", "combined"};
constexpr std::array kernel_stages{CudaStage::grayscale, CudaStage::sobel, CudaStage::combined};
constexpr std::size_t combined = 2;

/** @brief Host output planes with preallocated storage for one frame. */
struct Outputs {
    explicit Outputs(std::size_t pixels) : gray(pixels), sobel(pixels), edges(pixels) {}
    Bytes gray;
    Bytes sobel;
    Bytes edges;
};

/** @brief CPU measurements used for comparisons at the same processing boundary. */
struct References {
    TimingSummary serial{};
    TimingSummary scalar{};
    TimingSummary optimized{};
    int optimized_threads = 0;
};

/** @brief Report trial counts and the CPU references alongside each CUDA result. */
struct Report {
    std::size_t trials;
    std::size_t warmups;
    References cpu;
};

// Correctness uses the fixed-size serial processor even for cropped test frames.
Outputs reference_for(const std::uint8_t* rgb, int columns, int rows) {
    Outputs full(pixel_count);
    if (columns == static_cast<int>(width) && rows == static_cast<int>(height)) {
        grayscale_cpu(rgb, full.gray.data());
        sobel_cpu(full.gray.data(), full.sobel.data(), full.edges.data());
        return full;
    }

    // Test crops fit inside the serial frame. Preserve the cropped image's own border.
    Bytes padded(rgb_frame_bytes);
    for (int row = 0; row < rows; ++row) {
        const auto count = columns * rgb_bytes_per_pixel;
        std::copy_n(rgb + row * count, count, padded.data() + row * width * rgb_bytes_per_pixel);
    }
    grayscale_cpu(padded.data(), full.gray.data());
    sobel_cpu(full.gray.data(), full.sobel.data(), full.edges.data());
    Outputs cropped(static_cast<std::size_t>(columns) * rows);
    for (int row = 0; row < rows; ++row) {
        for (int col = 0; col < columns; ++col) {
            const auto source = row * width + col;
            const auto output = row * columns + col;
            cropped.gray[output] = full.gray[source];
            if (row > 0 && row < rows - 1 && col > 0 && col < columns - 1) {
                cropped.sobel[output] = full.sobel[source];
                cropped.edges[output] = full.edges[source];
            }
        }
    }
    return cropped;
}

void check_outputs(const Outputs& expected, const Outputs& actual, std::string_view label) {
    const auto gray = mismatch_count(expected.gray, actual.gray);
    const auto sobel = mismatch_count(expected.sobel, actual.sobel);
    const auto edges = mismatch_count(expected.edges, actual.edges);
    std::cerr << label << ": mismatches gray=" << gray << " sobel=" << sobel
              << " edges=" << edges << '\n';
    if (gray || sobel || edges) {
        throw std::runtime_error("Output differs from serial reference");
    }
}

void verify_cuda(CudaProcessor& gpu, const std::uint8_t* rgb, const Outputs& expected,
                 Outputs& actual, std::string_view label) {
    const auto block = gpu.geometry().block;
    const auto context = std::string(label) + " block " + std::to_string(block.x)
        + "x" + std::to_string(block.y);

    gpu.upload_rgb(rgb);
    gpu.launch(CudaStage::combined);
    gpu.download(actual.gray.data(), actual.sobel.data(), actual.edges.data());
    gpu.synchronize();
    check_outputs(expected, actual, context + " combined");

    // Seed grayscale with different bytes before launching grayscale on its own.
    for (std::size_t i = 0; i < actual.gray.size(); ++i) {
        actual.gray[i] = static_cast<std::uint8_t>(255 - expected.gray[i]);
    }
    gpu.upload_gray(actual.gray.data());
    gpu.launch(CudaStage::grayscale);
    gpu.download_gray(actual.gray.data());
    gpu.synchronize();
    const auto gray = mismatch_count(expected.gray, actual.gray);
    std::cerr << context << " standalone grayscale: mismatches gray=" << gray << '\n';
    if (gray) {
        throw std::runtime_error("Grayscale differs from serial reference");
    }

    // Use the CPU grayscale input to isolate standalone Sobel from CUDA grayscale.
    // First produce a separate result so stale output is less likely to pass.
    std::fill(actual.gray.begin(), actual.gray.end(), 0);
    gpu.upload_gray(actual.gray.data());
    gpu.launch(CudaStage::sobel);
    gpu.upload_gray(expected.gray.data());
    gpu.launch(CudaStage::sobel);
    gpu.download(actual.gray.data(), actual.sobel.data(), actual.edges.data());
    gpu.synchronize();
    check_outputs(expected, actual, context + " standalone Sobel");
}

void check_synthetic(const std::vector<CudaBlock>& blocks) {
    // Odd image dimensions cover partially filled blocks in both axes.
    for (const auto& size : {std::array{1, 1}, std::array{1, 7}, std::array{7, 1},
                            std::array{2, 7}, std::array{3, 3}, std::array{37, 29}}) {
        const auto [columns, rows] = size;
        const auto pixels = static_cast<std::size_t>(columns) * rows;
        Bytes input(pixels * rgb_bytes_per_pixel);
        Outputs actual(pixels);
        std::mt19937 random(712);
        const auto check = [&](std::string_view pattern) {
            const auto expected = reference_for(input.data(), columns, rows);
            const auto name = std::string(pattern) + " " + std::to_string(columns)
                + "x" + std::to_string(rows);
            for (auto block : blocks) {
                CudaProcessor gpu(columns, rows, block);
                verify_cuda(gpu, input.data(), expected, actual, name);
            }
        };
        check("black");
        std::fill(input.begin(), input.end(), 255);
        check("white");
        const auto step = [&](int axis, std::uint8_t level) {
            for (int row = 0; row < rows; ++row) {
                for (int col = 0; col < columns; ++col) {
                    const bool high = axis == 0 ? row >= rows / 2 : col >= columns / 2;
                    std::fill_n(input.data() + (row * columns + col) * rgb_bytes_per_pixel,
                                rgb_bytes_per_pixel, high ? level : 0);
                }
            }
        };
        step(0, 255);
        check("horizontal edge");
        step(1, 255);
        check("vertical edge");
        step(0, 50);
        check("threshold at 200");
        for (auto& byte : input) {
            byte = static_cast<std::uint8_t>(random() & 255u);
        }
        check("random RGB888");
    }
}

// CPU and GPU wall measurements use the same steady clock and output contracts.
template <typename Work>
double wall_ms(const Work& work) {
    const auto start = Clock::now();
    work();
    return Milliseconds(Clock::now() - start).count();
}

template <typename Gray, typename Sobel>
TimingSummary measure_cpu(const Gray& gray, const Sobel& sobel, const Report& report) {
    return measure([&] {
        const auto start = Clock::now();
        gray();
        const auto midpoint = Clock::now();
        sobel();
        const auto stop = Clock::now();
        return std::array{Milliseconds(midpoint - start).count(),
                          Milliseconds(stop - midpoint).count(),
                          Milliseconds(stop - start).count()};
    }, report.trials, report.warmups);
}

void measure_references(const std::uint8_t* rgb, const Outputs& expected, Outputs& output,
                        Report& report) {
    report.cpu.serial = measure_cpu(
        [&] { grayscale_cpu(rgb, output.gray.data()); },
        [&] { sobel_cpu(output.gray.data(), output.sobel.data(), output.edges.data()); }, report);
    const auto gray_scalar = [&] { grayscale_dlp(scalar_rows, rgb, output.gray.data()); };
    const auto sobel_scalar = [&] {
        sobel_dlp(scalar_rows, output.gray.data(), output.sobel.data(), output.edges.data());
    };
    gray_scalar();
    sobel_scalar();
    check_outputs(expected, output, "controlled scalar");
    report.cpu.scalar = measure_cpu(gray_scalar, sobel_scalar, report);

#ifdef PROCESSOR_CUDA_NEON
    const OpenMpConfig config{6};
    omp_set_dynamic(0);
    const auto gray = [&] {
        return grayscale_dlp_openmp(neon_rows, rgb, output.gray.data(), config);
    };
    const auto sobel = [&] {
        return sobel_dlp_openmp(neon_rows, output.gray.data(), output.sobel.data(),
                                output.edges.data(), config);
    };
    const auto pipeline = [&] {
        return pipeline_dlp_openmp(neon_rows, rgb, output.gray.data(), output.sobel.data(),
                                   output.edges.data(), config);
    };
    report.cpu.optimized_threads = pipeline();
    check_outputs(expected, output, "OpenMP + NEON");
    report.cpu.optimized = measure([&] {
        int gray_team = 0;
        int sobel_team = 0;
        int pipeline_team = 0;
        const auto g = wall_ms([&] { gray_team = gray(); });
        const auto s = wall_ms([&] { sobel_team = sobel(); });
        const auto p = wall_ms([&] { pipeline_team = pipeline(); });
        if (gray_team != report.cpu.optimized_threads || sobel_team != gray_team
            || pipeline_team != gray_team) {
            throw std::runtime_error("OpenMP + NEON reference team size changed");
        }
        return std::array{g, s, p};
    }, report.trials, report.warmups);
#endif
}

// Keep the existing metric prefix. GPU rows never report CPU parallel efficiency.
void row(const Report& report, std::string_view mode, std::string_view stage,
         std::string_view scope, const Latency& latency, int reference_stage,
         const CudaGeometry* launch = nullptr, std::size_t bytes = 0, int cpu_threads = 0) {
    print_metrics(mode, stage, latency,
                  reference_stage < 0 ? nullptr : &report.cpu.serial[reference_stage], 0);
    std::cout << ',' << scope << ',' << report.trials << ',' << report.warmups << ',';
    if (launch) {
        const auto threads = launch->block.x * launch->block.y;
        const auto blocks = static_cast<std::uint64_t>(launch->grid_x) * launch->grid_y;
        std::cout << launch->block.x << ',' << launch->block.y << ',' << threads << ','
                  << launch->grid_x << ',' << launch->grid_y << ',' << blocks << ','
                  << blocks * threads << ',' << (threads + launch->warp_size - 1) / launch->warp_size
                  << ',' << CUDA_TARGET_ARCH;
    } else {
        std::cout << ",,,,,,,,";
    }
    std::cout << ',' << width << ',' << height << ',' << bytes << ',';
    if (cpu_threads > 0) {
        std::cout << cpu_threads;
    }
    std::cout << ',';
    if (reference_stage >= 0) {
        std::cout << report.cpu.scalar[reference_stage].median / latency.median << ',';
        if (report.cpu.optimized_threads > 0) {
            std::cout << report.cpu.optimized[reference_stage].median / latency.median;
        }
    } else {
        std::cout << ',';
    }
    std::cout << ',' << 1000.0 * pixel_count / latency.median << '\n';
}

void print_cpu_references(const Report& report) {
    std::cout << std::fixed << std::setprecision(6)
              << "mode,stage,mean_ms,median_ms,mean_based_fps,median_based_fps,"
                 "median_speedup,median_efficiency_pct,timing_scope,trials,warmups,"
                 "block_x,block_y,threads_per_block,grid_x,grid_y,blocks_per_grid,"
                 "launched_threads_per_grid,logical_warps_per_block,cuda_target,width,height,"
                 "copy_bytes,cpu_threads,scalar_relative_speedup,optimized_cpu_speedup,"
                 "median_pixels_per_second\n";
    for (std::size_t i = 0; i < stage_names.size(); ++i) {
        row(report, "serial", stage_names[i], "cpu", report.cpu.serial[i], i, nullptr, 0, 1);
        row(report, "scalar", stage_names[i], "cpu", report.cpu.scalar[i], i, nullptr, 0, 1);
        if (report.cpu.optimized_threads) {
            row(report, "openmp_neon", stage_names[i], "cpu", report.cpu.optimized[i], i,
                nullptr, 0, report.cpu.optimized_threads);
        }
    }
}

void benchmark_cuda(CudaProcessor& gpu, const std::uint8_t* rgb, Outputs& output,
                    const Report& report) {
    const auto geometry = gpu.geometry();
    const auto pass = [&](std::string_view stage, std::string_view scope, int reference_stage,
                          std::size_t bytes, const auto& run) {
        const auto summary = measure<1>([&] { return std::array{run()}; },
                                        report.trials, report.warmups);
        row(report, "cuda_basic", stage, scope, summary[0], reference_stage, &geometry, bytes);
    };
    const auto download = [&] {
        gpu.download(output.gray.data(), output.sobel.data(), output.edges.data());
    };

    // Populate inputs outside the independent CUDA-event measurement passes.
    gpu.upload_rgb(rgb);
    gpu.launch(CudaStage::grayscale);
    gpu.synchronize();
    for (std::size_t stage = 0; stage < kernel_stages.size(); ++stage) {
        pass(stage_names[stage], "kernel", static_cast<int>(stage), 0,
             [&] { return gpu.measure_kernel(kernel_stages[stage]); });
    }
    const auto synchronized = [&](const auto& operation) {
        return wall_ms([&] {
            operation();
            gpu.synchronize();
        });
    };
    pass("combined", "gpu_resident_host_wall", combined, 0,
         [&] { return synchronized([&] { gpu.launch(CudaStage::combined); }); });
    pass("h2d", "transfer", -1, rgb_frame_bytes,
         [&] { return synchronized([&] { gpu.upload_rgb(rgb); }); });
    pass("d2h", "transfer", -1, 3 * pixel_count,
         [&] { return synchronized(download); });
    pass("combined", "host_to_host", combined, rgb_frame_bytes + 3 * pixel_count, [&] {
        return synchronized([&] {
            gpu.upload_rgb(rgb);
            gpu.launch(CudaStage::combined);
            download();
        });
    });
}

CudaBlock parse_block(std::string_view text) {
    const auto split = text.find('x');
    if (split == std::string_view::npos) {
        throw std::invalid_argument("Expected block dimensions as XxY");
    }
    const auto x = parse_count(text.substr(0, split));
    const auto y = parse_count(text.substr(split + 1));
    if (x > std::numeric_limits<unsigned>::max() || y > std::numeric_limits<unsigned>::max()) {
        throw std::invalid_argument("Block dimensions exceed integer range");
    }
    return {static_cast<unsigned>(x), static_cast<unsigned>(y)};
}

} // namespace

/**
 * @brief Validate and benchmark the baseline CUDA processor.
 * @param argc Number of command-line arguments.
 * @param argv Executable, RGB888 fixture, optional trials, mode, warmups and block.
 * @return Zero on success, or nonzero on invalid input, CUDA errors, or mismatches.
 */
int main(int argc, char* argv[]) {
    if (argc < 2 || argc > 6) {
        std::cerr << "Usage: " << argv[0]
                  << " <input.rgb888.raw> [trials=1000] [basic|basic_sweep|check]"
                     " [warmups=10] [block=16x16]\n";
        return 2;
    }
    try {
        Report report{argc >= 3 ? parse_count(argv[2]) : 1000,
                      argc >= 5 ? parse_count(argv[4], true) : 10, {}};
        const std::string_view mode = argc >= 4 ? argv[3] : "basic";
        if (mode != "basic" && mode != "basic_sweep" && mode != "check") {
            throw std::invalid_argument("Expected basic, basic_sweep, or check");
        }
        if (mode == "basic_sweep" && argc == 6) {
            throw std::invalid_argument("Select a custom block in basic or check mode");
        }
        std::vector<CudaBlock> blocks;
        if (mode == "basic_sweep" || (mode == "check" && argc != 6)) {
            blocks.assign(block_sweep.begin(), block_sweep.end());
        } else {
            blocks.push_back(argc == 6 ? parse_block(argv[5]) : CudaBlock{});
        }
        const auto rgb = read_rgb(argv[1]);
        const auto expected = reference_for(rgb.data(), width, height);
        Outputs output(pixel_count);
        CudaProcessor::report_device(std::cerr);
        std::cerr << "640 x 480 RGB888, " << argv[1] << ", CUDA target " << CUDA_TARGET_ARCH
                  << ", host compiler " << __VERSION__ << ", " << report.trials
                  << " trials and " << report.warmups << " warmups per timing scope\n";

        for (std::size_t i = 0; i < blocks.size(); ++i) {
            CudaProcessor gpu(width, height, blocks[i]);
            verify_cuda(gpu, rgb.data(), expected, output, argv[1]);
            if (mode != "check") {
                if (i == 0) {
                    measure_references(rgb.data(), expected, output, report);
                    print_cpu_references(report);
                }
                benchmark_cuda(gpu, rgb.data(), output, report);
            }
        }
        if (mode == "check") {
            check_synthetic(blocks);
        }
    } catch (const std::exception& error) {
        std::cerr << "Error: " << error.what() << '\n';
        return 1;
    }
    return 0;
}
