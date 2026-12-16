/**
 * @file test_cpu.cpp
 * @brief Compare CPU threading and optional data-parallel processing with serial.
 */
#include <algorithm>
#include <array>
#include <exception>
#include <iostream>
#include <string>
#include <string_view>
#include <vector>

#ifdef PROCESSOR_DLP
#include <random>
#include "dlp_processor.hpp"
#endif

#ifdef PROCESSOR_DLP_OPENMP
#include "dlp_openmp.hpp"
#endif

#include "raw_input.hpp"
#include "sobel_cpu.hpp"
#include "sobel_cpu_threaded.hpp"

#ifdef _OPENMP
#include <omp.h>
#include "sobel_openmp.hpp"
#endif

namespace {

using Plane = std::vector<std::uint8_t>;
// Match the worker counts supported by the manual-thread backend.
constexpr std::array<std::size_t, 5> worker_counts{1, 2, 3, 4, 6};

// Report exact byte comparisons for each output plane.
bool compare_outputs(const std::array<Plane, 3>& expected,
                     const std::array<Plane, 3>& actual, std::string_view name,
                     std::string_view mode, int workers) {
    constexpr std::array stages{"gray", "sobel", "edges"};
    bool passed = true;
    for (std::size_t stage = 0; stage < stages.size(); ++stage) {
        std::size_t mismatches = 0;
        int max_difference = 0;
        for (std::size_t pixel = 0; pixel < expected[stage].size(); ++pixel) {
            const int difference = expected[stage][pixel] - actual[stage][pixel];
            mismatches += difference != 0;
            max_difference = std::max(max_difference, std::max(difference, -difference));
        }
        std::cout << name << ", " << mode << ", " << workers << " workers, " << stages[stage]
                  << ": mismatches=" << mismatches << ", max difference=" << max_difference << '\n';
        passed &= mismatches == 0;
    }
    return passed;
}

#ifdef _OPENMP
// Check every schedule and team size against the same reference planes.
bool compare_openmp(const Plane& rgb, const std::array<Plane, 3>& expected,
                    std::string_view name, int columns, int rows) {
    using Schedule = processor::OpenMpSchedule;
    constexpr std::array schedules{Schedule::static_rows, Schedule::dynamic_rows,
                                   Schedule::guided_rows};
    constexpr std::array separate_labels{"static separate", "dynamic separate", "guided separate"};
    constexpr std::array shared_labels{"static shared", "dynamic shared", "guided shared"};
    std::array<Plane, 3> actual;
    bool passed = true;
    for (std::size_t i = 0; i < schedules.size(); ++i) {
        for (int threads = 1; threads <= 6; ++threads) {
            const processor::OpenMpConfig config{threads, schedules[i], columns, rows};
            for (auto& plane : actual) {
                plane.assign(expected[0].size(), 0xA5);
            }
            const int gray_team = processor::grayscale_openmp(rgb.data(), actual[0].data(), config);
            const int sobel_team = processor::sobel_openmp(actual[0].data(), actual[1].data(),
                                                          actual[2].data(), config);
            passed &= compare_outputs(expected, actual, name, separate_labels[i], threads);
            for (auto& plane : actual) {
                std::fill(plane.begin(), plane.end(), 0xA5);
            }
            const int shared_team = processor::pipeline_openmp(rgb.data(), actual[0].data(),
                                                              actual[1].data(), actual[2].data(),
                                                              config);
            passed &= compare_outputs(expected, actual, name, shared_labels[i], threads);
            if (gray_team != threads || sobel_team != threads || shared_team != threads) {
                std::cerr << "Requested " << threads << " OpenMP threads, got "
                          << gray_team << ", " << sobel_team << ", " << shared_team << '\n';
                passed = false;
            }
        }
    }
    return passed;
}

#endif

#ifdef PROCESSOR_DLP
// Exercise both stages independently against the serial grayscale and Sobel planes.
bool compare_dlp(const Plane& rgb, const std::array<Plane, 3>& expected,
                 std::string_view name, int columns, int rows) {
    struct Variant {
        const processor::DlpRows& kernels;
        const char* label;
    };
    const Variant variants[]{
        {processor::scalar_rows, "scalar"},
        {processor::auto_vectorized_rows, "auto_vectorized"},
        {processor::omp_simd_rows, "omp_simd"},
#ifdef PROCESSOR_NEON
        {processor::neon_rows, "neon"},
#endif
    };
    std::array<Plane, 3> actual;
    bool passed = true;
    for (const auto& variant : variants) {
        for (auto& plane : actual) {
            plane.assign(expected[0].size(), 0xA5);
        }
        processor::grayscale_dlp(variant.kernels, rgb.data(), actual[0].data(), columns, rows);
        processor::sobel_dlp(variant.kernels, expected[0].data(), actual[1].data(),
                             actual[2].data(), columns, rows);
        passed &= compare_outputs(expected, actual, name, variant.label, 1);
    }
#ifdef PROCESSOR_DLP_OPENMP
    // Verify all team sizes, including uneven row splits and teams larger than the image.
    for (const Variant variant : {Variant{processor::scalar_rows, "openmp_scalar"},
                                  Variant{processor::neon_rows, "openmp_neon"}}) {
        for (int threads = 1; threads <= 6; ++threads) {
            const processor::OpenMpConfig config{threads, processor::OpenMpSchedule::static_rows,
                                                 columns, rows};
            for (auto& plane : actual) {
                std::fill(plane.begin(), plane.end(), 0xA5);
            }
            const int gray_team = processor::grayscale_dlp_openmp(
                variant.kernels, rgb.data(), actual[0].data(), config);
            const int sobel_team = processor::sobel_dlp_openmp(
                variant.kernels, expected[0].data(), actual[1].data(), actual[2].data(), config);
            passed &= compare_outputs(expected, actual, name,
                                      std::string(variant.label) + " separate", threads);
            for (auto& plane : actual) {
                std::fill(plane.begin(), plane.end(), 0xA5);
            }
            const int shared_team = processor::pipeline_dlp_openmp(
                variant.kernels, rgb.data(), actual[0].data(), actual[1].data(),
                actual[2].data(), config);
            passed &= compare_outputs(expected, actual, name,
                                      std::string(variant.label) + " shared", threads);
            if (gray_team != threads || sobel_team != threads || shared_team != threads) {
                std::cerr << variant.label << " requested " << threads << " threads, got "
                          << gray_team << ", " << sobel_team << ", " << shared_team << '\n';
                passed = false;
            }
        }
    }
#endif
    return passed;
}
#endif

#if defined(_OPENMP) || defined(PROCESSOR_DLP)
// Embed a small image in the fixed-size serial frame and extract its valid interior.
bool compare_small_frame(int columns, int rows, std::string_view name) {
    const auto pixels = static_cast<std::size_t>(columns) * rows;
    Plane rgb(pixels * processor::rgb_bytes_per_pixel);
    Plane padded(processor::rgb_frame_bytes);
#ifdef PROCESSOR_DLP
    std::mt19937 generator(712);
#endif
    for (int row = 0; row < rows; ++row) {
        for (int col = 0; col < columns; ++col) {
            const auto source = (row * columns + col) * processor::rgb_bytes_per_pixel;
            const auto target = (row * processor::width + col) * processor::rgb_bytes_per_pixel;
#ifdef PROCESSOR_DLP
            for (std::size_t channel = 0; channel < processor::rgb_bytes_per_pixel; ++channel) {
                rgb[source + channel] = padded[target + channel] =
                    static_cast<std::uint8_t>(generator() & 255u);
            }
#else
            rgb[source] = padded[target] = row < rows / 2 ? 0 : 255;
            rgb[source + 1] = padded[target + 1] = col < columns / 2 ? 0 : 255;
#endif
        }
    }

    std::array<Plane, 3> serial;
    std::array<Plane, 3> expected;
    for (auto& plane : serial) {
        plane.resize(processor::pixel_count);
    }
    for (auto& plane : expected) {
        plane.resize(pixels);
    }
    processor::grayscale_cpu(padded.data(), serial[0].data());
    processor::sobel_cpu(serial[0].data(), serial[1].data(), serial[2].data());
    for (int row = 0; row < rows; ++row) {
        for (int col = 0; col < columns; ++col) {
            const auto source = row * processor::width + col;
            const auto target = row * columns + col;
            expected[0][target] = serial[0][source];
            if (row > 0 && row < rows - 1 && col > 0 && col < columns - 1) {
                expected[1][target] = serial[1][source];
                expected[2][target] = serial[2][source];
            }
        }
    }
    bool passed = true;
#ifdef _OPENMP
    passed &= compare_openmp(rgb, expected, name, columns, rows);
#endif
#ifdef PROCESSOR_DLP
    passed &= compare_dlp(rgb, expected, name, columns, rows);
#endif
    return passed;
}
#endif

// Correctness checks: use separate buffers for each implementation and stage.
/**
 * @brief Check all output pixels for every supported worker count.
 * @param rgb Packed RGB888 input frame.
 * @param name Input label for diagnostic output.
 * @return True if every output matches the serial reference.
 */
bool compare_frame(const Plane& rgb, std::string_view name) {
    std::array<Plane, 3> serial;
    std::array<Plane, 3> threaded;
    for (std::size_t stage = 0; stage < serial.size(); ++stage) {
        serial[stage].resize(processor::pixel_count);
        threaded[stage].resize(processor::pixel_count);
    }
    processor::grayscale_cpu(rgb.data(), serial[0].data());
    processor::sobel_cpu(serial[0].data(), serial[1].data(), serial[2].data());

    bool passed = true;
    for (const auto workers : worker_counts) {
        // Prefill with nonzero bytes so missing border writes fail the comparison.
        for (auto& output : threaded) {
            std::fill(output.begin(), output.end(), 0xFF);
        }
        processor::grayscale_threaded(rgb.data(), threaded[0].data(), workers);
        processor::sobel_threaded(threaded[0].data(), threaded[1].data(),
                                  threaded[2].data(), workers);
        passed &= compare_outputs(serial, threaded, name, "std::thread", workers);
    }
#ifdef _OPENMP
    passed &= compare_openmp(rgb, serial, name, processor::width, processor::height);
#endif
#ifdef PROCESSOR_DLP
    passed &= compare_dlp(rgb, serial, name, processor::width, processor::height);
#endif
    return passed;
}

} // namespace

// Entry point: exercise constant planes, sharp edges, and optional raw fixtures.
/**
 * @brief Run fixed-size CPU correctness comparisons.
 * @param argc Number of command-line arguments.
 * @param argv Executable name followed by optional RGB888 fixture paths.
 * @return Zero if every comparison passes, otherwise one.
 */
int main(int argc, char* argv[]) {
    try {
#ifdef _OPENMP
        omp_set_dynamic(0);
#endif
        Plane rgb(processor::rgb_frame_bytes);
        bool passed = compare_frame(rgb, "black");
        std::fill(rgb.begin(), rgb.end(), 255);
        passed &= compare_frame(rgb, "white");
        std::fill(rgb.begin(), rgb.end(), 127);
        passed &= compare_frame(rgb, "constant gray");

        // The horizontal transition coincides with a worker boundary for even counts.
        const auto halfway = processor::rgb_frame_bytes / 2;
        std::fill_n(rgb.begin(), halfway, 0);
        std::fill(rgb.begin() + halfway, rgb.end(), 255);
        passed &= compare_frame(rgb, "horizontal edge");

        const auto row_bytes = processor::width * processor::rgb_bytes_per_pixel;
        for (std::size_t row = 0; row < processor::height; ++row) {
            const auto start = rgb.begin() + row * row_bytes;
            std::fill_n(start, row_bytes / 2, 0);
            std::fill_n(start + row_bytes / 2, row_bytes / 2, 255);
        }
        passed &= compare_frame(rgb, "vertical edge");

#if defined(_OPENMP) || defined(PROCESSOR_DLP)
        passed &= compare_small_frame(7, 11, "7 x 11");
        passed &= compare_small_frame(3, 3, "3 x 3");
        passed &= compare_small_frame(1, 1, "1 x 1");
        passed &= compare_small_frame(2, 7, "2 x 7");
        passed &= compare_small_frame(7, 2, "7 x 2");
#endif
#ifdef PROCESSOR_DLP
        // An equal-channel horizontal step of 49, 50, or 51 gives |Gy| 196, 200, or 204.
        std::fill(rgb.begin(), rgb.end(), 0);
        for (std::size_t row = processor::height / 2; row < processor::height; ++row) {
            for (std::size_t col = 0; col < processor::width; ++col) {
                const auto pixel = (row * processor::width + col) * processor::rgb_bytes_per_pixel;
                const auto level = static_cast<std::uint8_t>(49 + col / 220);
                std::fill_n(rgb.begin() + pixel, processor::rgb_bytes_per_pixel, level);
            }
        }
        passed &= compare_frame(rgb, "threshold at 200");
        // Bracket the first Sobel and grayscale vectors and include multi-vector tails.
        for (const int columns : {9, 10, 11, 15, 16, 17, 18, 31, 32, 33}) {
            passed &= compare_small_frame(columns, 11, std::to_string(columns) + " x 11 random");
        }
#endif
        for (int i = 1; i < argc; ++i) {
            passed &= compare_frame(processor::read_rgb(argv[i]), argv[i]);
        }
        return passed ? 0 : 1;
    } catch (const std::exception& error) {
        std::cerr << "Error: " << error.what() << '\n';
        return 1;
    }
}
