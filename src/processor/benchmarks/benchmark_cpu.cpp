/**
 * @file benchmark_cpu.cpp
 * @brief Validate and benchmark serial, std::thread, and optional OpenMP processing.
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

#ifdef _OPENMP
#include <omp.h>
#include "sobel_openmp.hpp"
#endif

namespace {

// Benchmark configuration and output buffers
using Clock = std::chrono::steady_clock;
using Plane = std::array<std::uint8_t, processor::pixel_count>;
constexpr std::array<std::size_t, 5> worker_counts{1, 2, 3, 4, 6};
constexpr std::size_t default_warmups = 10;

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
template <typename Process>
std::array<Latency, 3> measure(const Process& run, std::size_t trials,
                               std::size_t warmups) {
    std::array<std::vector<double>, 3> samples;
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
                   const std::array<Latency, 3>* baseline,
                   const std::array<int, 3>* actual_threads = nullptr) {
    constexpr std::array<const char*, 3> stages{"grayscale", "sobel", "combined"};
    for (std::size_t i = 0; i < stages.size(); ++i) {
        const auto [mean, median] = summary[i];
        std::cout << mode << ',' << stages[i] << ',' << mean << ',' << median << ','
                  << 1000.0 / mean << ',' << 1000.0 / median << ',';
        if (baseline != nullptr) {
            const auto speedup = (*baseline)[i].median / median;
            const double actual = actual_threads ? (*actual_threads)[i] : workers;
            std::cout << speedup << ',' << 100.0 * speedup / actual;
        } else {
            std::cout << ',';
        }
        if (actual_threads) {
            std::cout << ',' << workers << ',' << (*actual_threads)[i];
        }
        std::cout << '\n';
    }
}

#ifdef _OPENMP
// OpenMP: time the standalone stages and, for the shared variant, its own full call.
std::array<double, 3> process_openmp(const std::uint8_t* rgb, Outputs& output,
                                     const processor::OpenMpConfig& config,
                                     bool shared_region, std::array<int, 3>& teams) {
    const auto start = Clock::now();
    const auto gray_team = processor::grayscale_openmp(rgb, output.gray.data(), config);
    const auto gray_done = Clock::now();
    const auto sobel_team = processor::sobel_openmp(output.gray.data(), output.sobel.data(),
                                                   output.edges.data(), config);
    const auto end = Clock::now();
    using Milliseconds = std::chrono::duration<double, std::milli>;
    double combined = Milliseconds(end - start).count();
    int combined_team = std::max(gray_team, sobel_team);
    if (shared_region) {
        const auto combined_start = Clock::now();
        combined_team = processor::pipeline_openmp(rgb, output.gray.data(), output.sobel.data(),
                                                    output.edges.data(), config);
        combined = Milliseconds(Clock::now() - combined_start).count();
    } else if (gray_team != sobel_team) {
        throw std::runtime_error("OpenMP team size differed between separate regions");
    }
    teams = {gray_team, sobel_team, combined_team};
    return {Milliseconds(gray_done - start).count(), Milliseconds(end - gray_done).count(),
            combined};
}

// Validate each region variant before collecting timing samples.
void benchmark_openmp(const std::uint8_t* rgb, const Outputs& reference, Outputs& output,
                      const std::array<Latency, 3>& baseline, std::size_t trials,
                      std::size_t warmups) {
    using Schedule = processor::OpenMpSchedule;
    constexpr std::array schedules{Schedule::static_rows, Schedule::dynamic_rows,
                                   Schedule::guided_rows};
    constexpr std::array names{"static", "dynamic", "guided"};
    for (std::size_t i = 0; i < schedules.size(); ++i) {
        for (int threads = 1; threads <= 6; ++threads) {
            const processor::OpenMpConfig config{threads, schedules[i]};
            for (const bool shared_region : {false, true}) {
                const auto label = std::string("openmp-") + names[i]
                    + (shared_region ? "-shared" : "-separate");
                // Poison outputs so stale values cannot hide missing writes.
                output.gray.fill(0xFF);
                output.sobel.fill(0xFF);
                output.edges.fill(0xFF);
                if (shared_region) {
                    processor::pipeline_openmp(rgb, output.gray.data(), output.sobel.data(),
                                               output.edges.data(), config);
                } else {
                    processor::grayscale_openmp(rgb, output.gray.data(), config);
                    processor::sobel_openmp(output.gray.data(), output.sobel.data(),
                                            output.edges.data(), config);
                }
                const auto gray = mismatch_count(reference.gray, output.gray);
                const auto sobel = mismatch_count(reference.sobel, output.sobel);
                const auto edges = mismatch_count(reference.edges, output.edges);
                std::cerr << label << ", " << threads << " requested, mismatches gray="
                          << gray << " sobel=" << sobel << " edges=" << edges << '\n';
                if (gray || sobel || edges) {
                    throw std::runtime_error("OpenMP output differs from serial");
                }

                std::array<int, 3> expected_teams{};
                process_openmp(rgb, output, config, shared_region, expected_teams);
                const auto summary = measure([&] {
                    std::array<int, 3> teams{};
                    const auto elapsed = process_openmp(rgb, output, config, shared_region, teams);
                    if (teams != expected_teams) {
                        throw std::runtime_error("OpenMP team size changed between frames");
                    }
                    return elapsed;
                }, trials, warmups);
                print_summary(label, threads, summary, &baseline, &expected_teams);
            }
        }
    }
}
#endif

// Argument parsing: require a positive integer with no trailing characters.
std::size_t parse_count(std::string_view text, bool allow_zero = false) {
    std::size_t value = 0;
    const auto end = text.data() + text.size();
    const auto result = std::from_chars(text.data(), end, value);
    if (result.ec != std::errc{} || result.ptr != end || (!allow_zero && value == 0)) {
        throw std::invalid_argument("Invalid benchmark count: " + std::string(text));
    }
    return value;
}

} // namespace

/**
 * @brief Benchmark a single raw input and verify all selected threaded modes.
 * @param argc Number of command-line arguments.
 * @param argv Executable, raw input path, optional trials, mode, and warmups.
 * @return Zero on success or nonzero on errors or pixel mismatches.
 */
int main(int argc, char* argv[]) {
    if (argc < 2 || argc > 5) {
        std::cerr << "Usage: " << argv[0]
                  << " <input.rgb888.raw> [trials=100] [all|serial|1|2|3|4|6"
#ifdef _OPENMP
                     "|openmp"
#endif
                     "] [warmups=10]\n";
        return 2;
    }
    try {
        const auto trials = argc >= 3 ? parse_count(argv[2]) : 100;
        const std::string_view mode = argc >= 4 ? argv[3] : "all";
        const auto warmups = argc == 5 ? parse_count(argv[4], true) : default_warmups;
        const bool openmp = mode == "openmp";
#ifndef _OPENMP
        if (openmp) {
            throw std::invalid_argument("Rebuild with OpenMP support to use openmp mode");
        }
#endif
        const auto selected = mode == "all" || mode == "serial" || openmp
            ? 0 : parse_count(mode);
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
                  << " trials and " << warmups << " warmups per mode\n";
        std::cout << std::fixed << std::setprecision(4)
                  << "mode,stage,mean_ms,median_ms,mean_based_fps,median_based_fps,"
                     "median_speedup,median_efficiency_pct";
        if (openmp) {
            std::cout << ",requested_threads,actual_threads";
        }
        std::cout << '\n';

        std::array<Latency, 3> baseline{};
        if (selected == 0) {
            baseline = measure([&] { return process(rgb.data(), *reference, 0); },
                               trials, warmups);
            constexpr std::array serial_team{1, 1, 1};
            print_summary("serial", 1, baseline, &baseline, openmp ? &serial_team : nullptr);
        }
#ifdef _OPENMP
        if (openmp) {
            omp_set_dynamic(0);
            std::cerr << "OpenMP " << _OPENMP << ", compiler " << __VERSION__ << '\n';
            benchmark_openmp(rgb.data(), *reference, *output, baseline, trials, warmups);
        }
#endif
        for (const auto workers : worker_counts) {
            if (mode != "all" && !openmp && workers != selected) {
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
            const auto summary = measure([&] { return process(rgb.data(), *output, workers); },
                                         trials, warmups);
            const auto team = static_cast<int>(workers);
            const std::array worker_team{team, team, team};
            print_summary(openmp ? "std-thread" : std::to_string(workers), workers, summary,
                          mode == "all" || openmp ? &baseline : nullptr,
                          openmp ? &worker_team : nullptr);
        }
    } catch (const std::exception& error) {
        std::cerr << "Error: " << error.what() << '\n';
        return 1;
    }
    return 0;
}
