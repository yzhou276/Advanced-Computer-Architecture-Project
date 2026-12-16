/**
 * @file openmp_rows.hpp
 * @brief Internal OpenMP row scheduling shared by CPU experiments.
 */
#ifndef OPENMP_ROWS_HPP
#define OPENMP_ROWS_HPP

#include <limits>
#include <stdexcept>
#include <omp.h>

#include "sobel_openmp.hpp"

namespace processor::detail {

// Configure runtime scheduling for the calling task and restore its previous setting.
/** @brief Scope the OpenMP schedule used by the processing loops. */
class ScopedSchedule {
public:
    /**
     * @brief Validate the configuration and set the requested runtime schedule.
     * @param config Frame geometry, thread count, and schedule.
     */
    explicit ScopedSchedule(const OpenMpConfig& config) {
        if (config.threads < 1 || config.threads > 6 || config.columns < 1
            || config.rows < 1 || static_cast<std::size_t>(config.rows)
                > std::numeric_limits<std::size_t>::max() / rgb_bytes_per_pixel
                    / static_cast<std::size_t>(config.columns)) {
            throw std::invalid_argument("Expected valid image dimensions and 1-6 threads");
        }

        omp_sched_t schedule;
        int chunk = 1;
        switch (config.schedule) {
        case OpenMpSchedule::static_rows:
            schedule = omp_sched_static;
            chunk = 0;
            break;
        case OpenMpSchedule::dynamic_rows:
            schedule = omp_sched_dynamic;
            break;
        case OpenMpSchedule::guided_rows:
            schedule = omp_sched_guided;
            break;
        default:
            throw std::invalid_argument("Unknown OpenMP schedule");
        }

        // The runtime schedule is scoped to this call and restored on exit.
        omp_get_schedule(&previous_, &previous_chunk_);
        omp_set_schedule(schedule, chunk);
    }

    /** @brief Restore the caller's OpenMP schedule. */
    ~ScopedSchedule() { omp_set_schedule(previous_, previous_chunk_); }

private:
    omp_sched_t previous_;
    int previous_chunk_;
};

// Capture the team size on the worker that owns row zero.
/**
 * @brief Apply a row function in one OpenMP worksharing region.
 * @param config Frame geometry and team configuration.
 * @param work Callable taking a zero-based row index.
 * @return Actual OpenMP team size.
 */
template <typename Work>
int run_openmp_rows(const OpenMpConfig& config, const Work& work) {
    const ScopedSchedule schedule(config);
    int actual_threads = 0;
    #pragma omp parallel for num_threads(config.threads) schedule(runtime)
    for (int row = 0; row < config.rows; ++row) {
        if (row == 0) {
            actual_threads = omp_get_num_threads();
        }
        work(row);
    }
    return actual_threads;
}

/**
 * @brief Apply two row functions in one region with an interstage barrier.
 * @param config Frame geometry and team configuration.
 * @param grayscale Callable taking a grayscale output row index.
 * @param sobel Callable taking a Sobel output row index.
 * @return Actual OpenMP team size.
 */
template <typename Grayscale, typename Sobel>
int run_openmp_pipeline(const OpenMpConfig& config, const Grayscale& grayscale,
                        const Sobel& sobel) {
    const ScopedSchedule schedule(config);
    int actual_threads = 0;
    #pragma omp parallel num_threads(config.threads)
    {
        #pragma omp for schedule(runtime)
        for (int row = 0; row < config.rows; ++row) {
            if (row == 0) {
                actual_threads = omp_get_num_threads();
            }
            grayscale(row);
        }

        // The preceding loop's barrier makes all grayscale rows visible.
        #pragma omp for schedule(runtime) nowait
        for (int row = 0; row < config.rows; ++row) {
            sobel(row);
        }
    }
    return actual_threads;
}

} // namespace processor::detail

#endif
