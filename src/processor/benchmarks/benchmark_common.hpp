/**
 * @file benchmark_common.hpp
 * @brief Shared sampling, exact comparison, argument parsing, and CSV metrics.
 */
#ifndef BENCHMARK_COMMON_HPP
#define BENCHMARK_COMMON_HPP

#include <algorithm>
#include <array>
#include <charconv>
#include <chrono>
#include <cstddef>
#include <iostream>
#include <numeric>
#include <stdexcept>
#include <string>
#include <string_view>
#include <vector>

namespace processor::benchmark {

using Clock = std::chrono::steady_clock;
using Milliseconds = std::chrono::duration<double, std::milli>;

/**
 * @brief Hold mean and median latency in milliseconds per frame.
 */
struct Latency {
    double mean;
    double median;
};

using TimingSummary = std::array<Latency, 3>;

// Validation: compare every output byte outside the measured trials.
template <typename Plane>
std::size_t mismatch_count(const Plane& expected, const Plane& actual) {
    std::size_t mismatches = 0;
    for (std::size_t i = 0; i < expected.size(); ++i) {
        mismatches += expected[i] != actual[i];
    }
    return mismatches;
}

/**
 * @brief Collect and summarize warmup and measured passes across independent metrics.
 * @param run Callable returning N elapsed times in milliseconds.
 * @param trials Number of measured samples, which must be positive.
 * @param warmups Number of discarded samples before measurement.
 * @return Mean and median latency per metric.
 */
// Measurement: reuse buffers and reserve samples before the timed frames.
template <std::size_t N = 3, typename Process>
std::array<Latency, N> measure(const Process& run, std::size_t trials,
                               std::size_t warmups) {
    std::array<std::vector<double>, N> samples;
    for (auto& stage : samples) {
        stage.reserve(trials);
    }
    for (std::size_t i = 0; i < warmups; ++i) {
        run();
    }
    for (std::size_t i = 0; i < trials; ++i) {
        const auto elapsed = run();
        for (std::size_t stage = 0; stage < samples.size(); ++stage) {
            samples[stage].push_back(elapsed[stage]);
        }
    }

    std::array<Latency, N> summary{};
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

/**
 * @brief Write the common CSV columns through serial-relative efficiency.
 * @param mode Implementation name.
 * @param stage Metric name.
 * @param latency Mean and median latency to report.
 * @param baseline Optional latency of the serial reference for this stage.
 * @param efficiency_threads Thread count for efficiency, or zero to omit it.
 */
inline void print_metrics(std::string_view mode, std::string_view stage, const Latency& latency,
                          const Latency* baseline, double efficiency_threads) {
    const auto [mean, median] = latency;
    std::cout << mode << ',' << stage << ',' << mean << ',' << median << ','
              << 1000.0 / mean << ',' << 1000.0 / median << ',';

    // Leave speedup and efficiency fields empty when no baseline is available.
    if (baseline != nullptr) {
        const auto speedup = baseline->median / median;
        std::cout << speedup << ',';
        if (efficiency_threads > 0) {
            std::cout << 100.0 * speedup / efficiency_threads;
        }
    } else {
        std::cout << ',';
    }
}

// Argument parsing: require a positive integer with no trailing characters.
inline std::size_t parse_count(std::string_view text, bool allow_zero = false) {
    std::size_t value = 0;
    const auto end = text.data() + text.size();
    const auto result = std::from_chars(text.data(), end, value);
    if (result.ec != std::errc{} || result.ptr != end || (!allow_zero && value == 0)) {
        throw std::invalid_argument("Invalid benchmark count: " + std::string(text));
    }
    return value;
}

} // namespace processor::benchmark

#endif
