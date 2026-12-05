/**
 * @file test_cpu.cpp
 * @brief Compare threaded grayscale and Sobel with the serial reference.
 */
#include <algorithm>
#include <array>
#include <exception>
#include <iostream>
#include <string_view>
#include <vector>

#include "raw_input.hpp"
#include "sobel_cpu.hpp"
#include "sobel_cpu_threaded.hpp"

namespace {

using Plane = std::vector<std::uint8_t>;
constexpr std::array<std::size_t, 5> worker_counts{1, 2, 3, 4, 6};

// Correctness checks: use separate buffers for each implementation and stage.
/**
 * @brief Check all output pixels for every supported worker count.
 * @param rgb Packed RGB888 input frame.
 * @param name Input label for diagnostic output.
 * @return True if every output matches the serial reference.
 */
bool compare_frame(const Plane& rgb, std::string_view name) {
    constexpr std::array<const char*, 3> stages{"gray", "sobel", "edges"};
    std::array<Plane, 3> serial;
    std::array<Plane, 3> threaded;
    for (std::size_t stage = 0; stage < stages.size(); ++stage) {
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
        for (std::size_t stage = 0; stage < stages.size(); ++stage) {
            std::size_t mismatches = 0;
            int max_difference = 0;
            for (std::size_t pixel = 0; pixel < processor::pixel_count; ++pixel) {
                const int expected = serial[stage][pixel];
                const int actual = threaded[stage][pixel];
                mismatches += expected != actual;
                max_difference = std::max(max_difference,
                                          std::max(expected, actual) - std::min(expected, actual));
            }
            std::cout << name << ", " << workers << " workers, " << stages[stage]
                      << ": mismatches=" << mismatches
                      << ", max difference=" << max_difference << '\n';
            passed &= mismatches == 0;
        }
    }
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

        for (int i = 1; i < argc; ++i) {
            passed &= compare_frame(processor::read_rgb(argv[i]), argv[i]);
        }
        return passed ? 0 : 1;
    } catch (const std::exception& error) {
        std::cerr << "Error: " << error.what() << '\n';
        return 1;
    }
}
