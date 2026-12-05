/**
 * @file benchmark_cpu.cpp
 * @brief Validate and benchmark serial and std::thread CPU processing.
 */
#include <algorithm>
#include <array>
#include <charconv>
#include <chrono>
#include <iomanip>
#include <iostream>
#include <memory>
#include <numeric>
#include <stdexcept>
#include <string>
#include <string_view>
#include <vector>

#include "raw_input.hpp"
#include "sobel_cpu.hpp"
#include "sobel_cpu_threaded.hpp"

namespace {

// Benchmark configuration and output buffers
using Clock = std::chrono::steady_clock;
using Plane = std::array<std::uint8_t, processor::pixel_count>;
constexpr std::array<std::size_t, 5> worker_counts{1, 2, 3, 4, 6};
constexpr std::size_t warmup_frames = 10;

/**
 * @brief Keep each output buffer aligned so 640-byte rows start on cache-line boundaries.
 */
struct Outputs {
    alignas(64) Plane gray;
    alignas(64) Plane sobel;
    alignas(64) Plane edges;
};

/**
 * @brief Hold mean and median wall-clock latency in milliseconds per frame.
 */
struct Latency {
    double mean;
    double median;
};

// Processing: a count of zero selects the original serial implementation.
std::array<double, 3> process(const std::uint8_t* rgb, Outputs& output,
                              std::size_t workers) {
    const auto start = Clock::now();
    if (workers == 0) {
        processor::grayscale_cpu(rgb, output.gray.data());
    } else {
        processor::grayscale_threaded(rgb, output.gray.data(), workers);
    }
    const auto gray_done = Clock::now();
    if (workers == 0) {
        processor::sobel_cpu(output.gray.data(), output.sobel.data(), output.edges.data());
    } else {
        processor::sobel_threaded(output.gray.data(), output.sobel.data(),
                                  output.edges.data(), workers);
    }
    const auto end = Clock::now();
    using Milliseconds = std::chrono::duration<double, std::milli>;
    return {Milliseconds(gray_done - start).count(), Milliseconds(end - gray_done).count(),
            Milliseconds(end - start).count()};
}

// Validation: compare every output byte outside the measured trials.
std::size_t mismatch_count(const Plane& expected, const Plane& actual) {
    std::size_t mismatches = 0;
    for (std::size_t i = 0; i < expected.size(); ++i) {
        mismatches += expected[i] != actual[i];
    }
    return mismatches;
}

// Measurement: reuse buffers and reserve samples before the timed frames.
std::array<Latency, 3> measure(const std::uint8_t* rgb, Outputs& output,
                               std::size_t workers, std::size_t trials) {
    std::array<std::vector<double>, 3> samples;
    for (auto& stage : samples) {
        stage.reserve(trials);
    }
    for (std::size_t i = 0; i < warmup_frames; ++i) {
        process(rgb, output, workers);
    }
    for (std::size_t i = 0; i < trials; ++i) {
        const auto elapsed = process(rgb, output, workers);
        for (std::size_t stage = 0; stage < samples.size(); ++stage) {
            samples[stage].push_back(elapsed[stage]);
        }
    }

    std::array<Latency, 3> summary{};
    const auto middle = trials / 2;
    for (std::size_t stage = 0; stage < samples.size(); ++stage) {
        auto& times = samples[stage];
        std::sort(times.begin(), times.end());
        const auto mean = std::accumulate(times.begin(), times.end(), 0.0)
            / static_cast<double>(trials);
        const auto median = (times[(trials - 1) / 2] + times[middle]) / 2.0;
        summary[stage] = {mean, median};
    }
    return summary;
}

// CSV reporting: omit relative metrics when no timed baseline is available.
void print_summary(std::string_view mode, std::size_t workers,
                   const std::array<Latency, 3>& summary,
                   const std::array<Latency, 3>* baseline) {
    constexpr std::array<const char*, 3> stages{"grayscale", "sobel", "combined"};
    for (std::size_t i = 0; i < stages.size(); ++i) {
        const auto [mean, median] = summary[i];
        std::cout << mode << ',' << stages[i] << ',' << mean << ',' << median << ','
                  << 1000.0 / mean << ',' << 1000.0 / median << ',';
        if (baseline != nullptr) {
            const auto speedup = (*baseline)[i].median / median;
            std::cout << speedup << ',' << 100.0 * speedup / static_cast<double>(workers);
        } else {
            std::cout << ',';
        }
        std::cout << '\n';
    }
}

// Argument parsing: require a positive integer with no trailing characters.
std::size_t parse_positive(std::string_view text) {
    std::size_t value = 0;
    const auto end = text.data() + text.size();
    const auto result = std::from_chars(text.data(), end, value);
    if (result.ec != std::errc{} || result.ptr != end || value == 0) {
        throw std::invalid_argument("Expected a positive integer: " + std::string(text));
    }
    return value;
}

} // namespace

/**
 * @brief Benchmark a single raw input and verify all selected threaded modes.
 * @param argc Number of command-line arguments.
 * @param argv Executable, raw input path, optional trials, and optional mode.
 * @return Zero on success or nonzero on errors or pixel mismatches.
 */
int main(int argc, char* argv[]) {
    if (argc < 2 || argc > 4) {
        std::cerr << "Usage: " << argv[0]
                  << " <input.rgb888.raw> [trials=100] [all|serial|1|2|3|4|6]\n";
        return 2;
    }
    try {
        const auto trials = argc >= 3 ? parse_positive(argv[2]) : 100;
        const std::string_view mode = argc == 4 ? argv[3] : "all";
        const auto selected = mode == "all" || mode == "serial" ? 0 : parse_positive(mode);
        if (selected != 0
            && std::find(worker_counts.begin(), worker_counts.end(), selected)
                == worker_counts.end()) {
            throw std::invalid_argument("Expected mode all, serial, 1, 2, 3, 4, or 6");
        }

        const auto rgb = processor::read_rgb(argv[1]);
        auto reference = std::make_unique<Outputs>();
        auto output = std::make_unique<Outputs>();
        process(rgb.data(), *reference, 0);

        std::cerr << "640 x 480 RGB888, " << argv[1] << ", " << trials
                  << " trials and " << warmup_frames << " warmups per mode\n";
        std::cout << std::fixed << std::setprecision(4)
                  << "mode,stage,mean_ms,median_ms,mean_based_fps,median_based_fps,"
                     "median_speedup,median_efficiency_pct\n";

        std::array<Latency, 3> baseline{};
        if (selected == 0) {
            baseline = measure(rgb.data(), *reference, 0, trials);
            print_summary("serial", 1, baseline, &baseline);
        }
        for (const auto workers : worker_counts) {
            if (mode != "all" && workers != selected) {
                continue;
            }
            process(rgb.data(), *output, workers);
            const auto gray = mismatch_count(reference->gray, output->gray);
            const auto sobel = mismatch_count(reference->sobel, output->sobel);
            const auto edges = mismatch_count(reference->edges, output->edges);
            std::cerr << workers << " workers: mismatches gray=" << gray
                      << " sobel=" << sobel << " edges=" << edges << '\n';
            if (gray || sobel || edges) {
                return 1;
            }
            const auto summary = measure(rgb.data(), *output, workers, trials);
            print_summary(std::to_string(workers), workers, summary,
                          mode == "all" ? &baseline : nullptr);
        }
    } catch (const std::exception& error) {
        std::cerr << "Error: " << error.what() << '\n';
        return 1;
    }
    return 0;
}
