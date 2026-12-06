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

#ifdef PROCESSOR_NEON
#include "dlp_openmp.hpp"
#include "dlp_processor.hpp"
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

using TimingSummary = std::array<Latency, 3>;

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

// CSV reporting: share the historical metric columns with the SIMD experiments.
constexpr std::array<const char*, 3> stages{"grayscale", "sobel", "combined"};

void print_metrics(std::string_view mode, std::size_t i, const Latency& latency,
                   const TimingSummary* baseline, double efficiency_threads) {
    const auto [mean, median] = latency;
    std::cout << mode << ',' << stages[i] << ',' << mean << ',' << median << ','
              << 1000.0 / mean << ',' << 1000.0 / median << ',';
    if (baseline != nullptr) {
        const auto speedup = (*baseline)[i].median / median;
        std::cout << speedup << ',';
        if (efficiency_threads > 0) {
            std::cout << 100.0 * speedup / efficiency_threads;
        }
    } else {
        std::cout << ',';
    }
}

void print_summary(std::string_view mode, std::size_t workers,
                   const TimingSummary& summary, const TimingSummary* baseline,
                   const std::array<int, 3>* actual_threads = nullptr) {
    for (std::size_t i = 0; i < stages.size(); ++i) {
        const double actual = actual_threads ? (*actual_threads)[i] : workers;
        print_metrics(mode, i, summary[i], baseline, actual);
        if (actual_threads) {
            std::cout << ',' << workers << ',' << (*actual_threads)[i];
        }
        std::cout << '\n';
    }
}

#ifdef _OPENMP
// OpenMP: time the standalone stages and, for the shared variant, its own full call.
template <typename Gray, typename Sobel, typename Pipeline>
std::array<double, 3> time_openmp(const Gray& grayscale, const Sobel& sobel,
                                 const Pipeline& pipeline, bool shared_region,
                                 std::array<int, 3>& teams) {
    const auto start = Clock::now();
    const auto gray_team = grayscale();
    const auto gray_done = Clock::now();
    const auto sobel_team = sobel();
    const auto end = Clock::now();
    using Milliseconds = std::chrono::duration<double, std::milli>;
    double combined = Milliseconds(end - start).count();
    int combined_team = std::max(gray_team, sobel_team);
    if (shared_region) {
        const auto combined_start = Clock::now();
        combined_team = pipeline();
        combined = Milliseconds(Clock::now() - combined_start).count();
    } else if (gray_team != sobel_team) {
        throw std::runtime_error("OpenMP team size differed between separate regions");
    }
    teams = {gray_team, sobel_team, combined_team};
    return {Milliseconds(gray_done - start).count(), Milliseconds(end - gray_done).count(),
            combined};
}

std::array<double, 3> process_openmp(const std::uint8_t* rgb, Outputs& output,
                                     const processor::OpenMpConfig& config,
                                     bool shared_region, std::array<int, 3>& teams) {
    return time_openmp(
        [&] { return processor::grayscale_openmp(rgb, output.gray.data(), config); },
        [&] { return processor::sobel_openmp(output.gray.data(), output.sobel.data(),
                                             output.edges.data(), config); },
        [&] { return processor::pipeline_openmp(rgb, output.gray.data(), output.sobel.data(),
                                                output.edges.data(), config); },
        shared_region, teams);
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

#ifdef PROCESSOR_NEON
/** @brief Describe the row implementation and compiler treatment recorded in the CSV. */
struct DlpVariant {
    std::string_view mode;
    const processor::DlpRows* kernels;
    std::string_view vectorization;
    std::string_view flags;
};

constexpr DlpVariant controlled{"scalar", &processor::scalar_rows, "disabled",
                                "-O3 -fno-tree-loop-vectorize -fno-tree-slp-vectorize"};
constexpr DlpVariant automatic{"auto_vectorized", &processor::auto_vectorized_rows, "compiler",
                               "-O3 -ftree-vectorize"};
constexpr DlpVariant directives{"omp_simd", &processor::omp_simd_rows, "omp-simd",
                                "-O3 -ftree-vectorize -fopenmp-simd"};
constexpr DlpVariant intrinsics{"neon", &processor::neon_rows, "neon",
                                controlled.flags};
constexpr DlpVariant existing_serial{"serial", nullptr, "existing", "-O2"};
constexpr DlpVariant existing_threaded{"std-thread", nullptr, "existing", "-O2 -pthread"};
constexpr DlpVariant existing_openmp{"openmp", nullptr, "existing", "-O2"};
constexpr DlpVariant scalar_openmp{"openmp_scalar", controlled.kernels, controlled.vectorization,
                                   controlled.flags};
constexpr DlpVariant neon_openmp{"openmp_neon", intrinsics.kernels, intrinsics.vectorization,
                                 intrinsics.flags};

bool is_dlp_mode(std::string_view mode) {
    return mode == "dlp" || mode == controlled.mode || mode == automatic.mode
        || mode == directives.mode || mode == intrinsics.mode
        || mode == scalar_openmp.mode || mode == neon_openmp.mode;
}

// Preserve the historical CSV prefix and add experiment and normalization fields.
void print_dlp_summary(const DlpVariant& variant, int threads, const std::array<int, 3>& teams,
                       std::string_view schedule, std::string_view region,
                       const TimingSummary& summary, const TimingSummary& serial,
                       const TimingSummary& scalar, const TimingSummary* one_thread,
                       std::size_t trials, std::size_t warmups) {
    for (std::size_t i = 0; i < stages.size(); ++i) {
        const double median = summary[i].median;
        print_metrics(variant.mode, i, summary[i], &serial, one_thread ? teams[i] : 0);
        std::cout << ',' << threads << ',' << teams[i] << ',' << variant.vectorization
                  << ',' << schedule << ',' << (i == 2 ? region : "standalone")
                  << ',' << trials << ',' << warmups << ",\"-std=c++17 "
                  << PROCESSOR_TARGET_FLAGS << ' ' << variant.flags;
        if (schedule == "static") {
            std::cout << " -fopenmp";
        }
        std::cout << "\"," << scalar[i].median / median << ',';
        if (one_thread) {
            const auto scaling = (*one_thread)[i].median / median;
            std::cout << scaling << ',' << 100.0 * scaling / teams[i];
        } else {
            std::cout << ',';
        }
        std::cout << '\n';
    }
}

void check_dlp_outputs(const Outputs& reference, const Outputs& output,
                       std::string_view label, int threads) {
    const auto gray = mismatch_count(reference.gray, output.gray);
    const auto sobel = mismatch_count(reference.sobel, output.sobel);
    const auto edges = mismatch_count(reference.edges, output.edges);
    std::cerr << label << ", " << threads << " requested, mismatches gray=" << gray
              << " sobel=" << sobel << " edges=" << edges << '\n';
    if (gray || sobel || edges) {
        throw std::runtime_error("Experiment output differs from serial");
    }
}

void poison_outputs(Outputs& output) {
    output.gray.fill(0xA5);
    output.sobel.fill(0xA5);
    output.edges.fill(0xA5);
}

std::array<double, 3> process_dlp(const processor::DlpRows& kernels,
                                  const std::uint8_t* rgb, Outputs& output) {
    using Milliseconds = std::chrono::duration<double, std::milli>;
    const auto start = Clock::now();
    processor::grayscale_dlp(kernels, rgb, output.gray.data());
    const auto gray_done = Clock::now();
    processor::sobel_dlp(kernels, output.gray.data(), output.sobel.data(), output.edges.data());
    const auto end = Clock::now();
    return {Milliseconds(gray_done - start).count(), Milliseconds(end - gray_done).count(),
            Milliseconds(end - start).count()};
}

void benchmark_dlp(std::string_view mode, const std::uint8_t* rgb, const Outputs& reference,
                   Outputs& output, std::size_t trials, std::size_t warmups) {
    constexpr std::array serial_team{1, 1, 1};
    const bool sweep = mode == "dlp";
    const auto serial = measure([&] { return process(rgb, output, 0); }, trials, warmups);
    const auto measure_serial_dlp = [&](const DlpVariant& variant) {
        poison_outputs(output);
        process_dlp(*variant.kernels, rgb, output);
        check_dlp_outputs(reference, output, variant.mode, 1);
        return measure([&] { return process_dlp(*variant.kernels, rgb, output); },
                       trials, warmups);
    };
    const auto scalar = measure_serial_dlp(controlled);
    print_dlp_summary(existing_serial, 1, serial_team, "none", "serial",
                      serial, serial, scalar, nullptr, trials, warmups);
    print_dlp_summary(controlled, 1, serial_team, "none", "serial",
                      scalar, serial, scalar, nullptr, trials, warmups);
    for (const auto& variant : {automatic, directives, intrinsics}) {
        if (sweep || mode == variant.mode) {
            const auto summary = measure_serial_dlp(variant);
            print_dlp_summary(variant, 1, serial_team, "none", "serial",
                              summary, serial, scalar, nullptr, trials, warmups);
        }
    }

    // The DLP sweep includes the unchanged manual worker counts for comparison.
    if (sweep) {
        TimingSummary one_thread{};
        for (const auto workers : worker_counts) {
            const auto threads = static_cast<int>(workers);
            poison_outputs(output);
            process(rgb, output, workers);
            check_dlp_outputs(reference, output, existing_threaded.mode, threads);
            const auto summary = measure([&] { return process(rgb, output, workers); },
                                         trials, warmups);
            if (threads == 1) {
                one_thread = summary;
            }
            const std::array teams{threads, threads, threads};
            print_dlp_summary(existing_threaded, threads, teams, "row-blocks", "separate",
                              summary, serial, scalar, &one_thread, trials, warmups);
        }
    }

    // Use the same timing boundaries and static scheduling for all OpenMP variants.
    for (const auto& variant : {existing_openmp, scalar_openmp, neon_openmp}) {
        if (!sweep && mode != variant.mode) {
            continue;
        }
        TimingSummary one_thread{};
        for (int threads = 1; threads <= 6; ++threads) {
            const processor::OpenMpConfig config{threads};
            const auto run = [&](bool shared, std::array<int, 3>& teams) {
                if (!variant.kernels) {
                    return process_openmp(rgb, output, config, shared, teams);
                }
                const auto& kernels = *variant.kernels;
                return time_openmp(
                    [&] { return processor::grayscale_dlp_openmp(kernels, rgb, output.gray.data(),
                                                                 config); },
                    [&] { return processor::sobel_dlp_openmp(kernels, output.gray.data(),
                                                             output.sobel.data(),
                                                             output.edges.data(), config); },
                    [&] { return processor::pipeline_dlp_openmp(kernels, rgb, output.gray.data(),
                                                                output.sobel.data(),
                                                                output.edges.data(), config); },
                    shared, teams);
            };
            std::array<int, 3> teams{};
            poison_outputs(output);
            run(false, teams);
            check_dlp_outputs(reference, output, variant.mode, threads);
            poison_outputs(output);
            if (variant.kernels) {
                processor::pipeline_dlp_openmp(*variant.kernels, rgb, output.gray.data(),
                                                output.sobel.data(), output.edges.data(), config);
            } else {
                processor::pipeline_openmp(rgb, output.gray.data(), output.sobel.data(),
                                           output.edges.data(), config);
            }
            check_dlp_outputs(reference, output, variant.mode, threads);
            run(true, teams);
            const auto summary = measure([&] {
                std::array<int, 3> actual{};
                const auto elapsed = run(true, actual);
                if (teams != actual) {
                    throw std::runtime_error("OpenMP team size changed between frames");
                }
                return elapsed;
            }, trials, warmups);
            if (threads == 1) {
                one_thread = summary;
            }
            print_dlp_summary(variant, threads, teams, "static", "shared",
                              summary, serial, scalar, &one_thread, trials, warmups);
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
#ifdef PROCESSOR_NEON
                     "|dlp|scalar|auto_vectorized|omp_simd|neon|openmp_scalar|openmp_neon"
#endif
                     "] [warmups=10]\n";
        return 2;
    }
    try {
        const auto trials = argc >= 3 ? parse_count(argv[2]) : 100;
        const std::string_view mode = argc >= 4 ? argv[3] : "all";
        const auto warmups = argc == 5 ? parse_count(argv[4], true) : default_warmups;
        const bool openmp = mode == "openmp";
        const bool dlp =
#ifdef PROCESSOR_NEON
            is_dlp_mode(mode);
#else
            false;
#endif
#ifndef _OPENMP
        if (openmp) {
            throw std::invalid_argument("Rebuild with OpenMP support to use openmp mode");
        }
#endif
        const auto selected = mode == "all" || mode == "serial" || openmp || dlp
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
        if (openmp || dlp) {
            std::cout << ",requested_threads,actual_threads";
        }
#ifdef PROCESSOR_NEON
        if (dlp) {
            std::cout << ",vectorization,schedule,region,trials,warmups,compiler_flags,"
                         "scalar_relative_speedup,normalized_scaling_speedup,scaling_efficiency_pct";
        }
#endif
        std::cout << '\n';

#ifdef PROCESSOR_NEON
        if (dlp) {
            omp_set_dynamic(0);
            std::cerr << "OpenMP " << _OPENMP << ", compiler " << __VERSION__ << '\n';
            benchmark_dlp(mode, rgb.data(), *reference, *output, trials, warmups);
            return 0;
        }
#endif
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
