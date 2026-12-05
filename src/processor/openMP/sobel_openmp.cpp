/**
 * @file sobel_openmp.cpp
 * @brief Row-parallel fixed-point RGB888 grayscale and Sobel.
 */
#include "sobel_openmp.hpp"

#include <algorithm>
#include <limits>
#include <stdexcept>
#include <omp.h>

namespace processor {
namespace {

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
        omp_get_schedule(&previous_, &previous_chunk_);
        omp_set_schedule(schedule, chunk);
    }

    /** @brief Restore the caller's OpenMP schedule. */
    ~ScopedSchedule() { omp_set_schedule(previous_, previous_chunk_); }

private:
    omp_sched_t previous_;
    int previous_chunk_;
};

// Shared row bodies keep the standalone and combined paths numerically identical.
void grayscale_row(const std::uint8_t* rgb, std::uint8_t* gray,
                   std::size_t row, std::size_t columns) {
    const auto end = (row + 1) * columns;
    for (auto pixel = row * columns; pixel < end; ++pixel) {
        gray[pixel] = grayscale_pixel(rgb + pixel * rgb_bytes_per_pixel);
    }
}

void sobel_row(const std::uint8_t* gray, std::uint8_t* sobel, std::uint8_t* edges,
               int row, const OpenMpConfig& config) {
    const auto columns = static_cast<std::size_t>(config.columns);
    const auto offset = static_cast<std::size_t>(row) * columns;
    auto* magnitudes = sobel + offset;
    auto* thresholded = edges + offset;

    // Border-only rows and narrow images have no valid 3 x 3 neighborhoods.
    if (row == 0 || row == config.rows - 1 || columns < 3) {
        std::fill_n(magnitudes, columns, 0);
        std::fill_n(thresholded, columns, 0);
        return;
    }
    magnitudes[0] = magnitudes[columns - 1] = 0;
    thresholded[0] = thresholded[columns - 1] = 0;

    const auto* middle = gray + offset;
    for (std::size_t left = 0; left < columns - 2; ++left) {
        const auto* window = middle + left;
        const auto magnitude = sobel_magnitude(window - columns, window, window + columns);
        magnitudes[left + 1] = scale_sobel(magnitude);
        thresholded[left + 1] = threshold_sobel(magnitude);
    }
}

} // namespace

// Standalone stages capture the team size on the worker that owns row zero.
int grayscale_openmp(const std::uint8_t* rgb, std::uint8_t* gray,
                     const OpenMpConfig& config) {
    const ScopedSchedule schedule(config);
    int actual_threads = 0;
    #pragma omp parallel for num_threads(config.threads) schedule(runtime)
    for (int row = 0; row < config.rows; ++row) {
        if (row == 0) {
            actual_threads = omp_get_num_threads();
        }
        grayscale_row(rgb, gray, row, config.columns);
    }
    return actual_threads;
}

int sobel_openmp(const std::uint8_t* gray, std::uint8_t* sobel, std::uint8_t* edges,
                 const OpenMpConfig& config) {
    const ScopedSchedule schedule(config);
    int actual_threads = 0;
    #pragma omp parallel for num_threads(config.threads) schedule(runtime)
    for (int row = 0; row < config.rows; ++row) {
        if (row == 0) {
            actual_threads = omp_get_num_threads();
        }
        sobel_row(gray, sobel, edges, row, config);
    }
    return actual_threads;
}

// Combined processing needs one team and the implicit barrier after grayscale.
int pipeline_openmp(const std::uint8_t* rgb, std::uint8_t* gray, std::uint8_t* sobel,
                    std::uint8_t* edges, const OpenMpConfig& config) {
    const ScopedSchedule schedule(config);
    int actual_threads = 0;
    #pragma omp parallel num_threads(config.threads)
    {
        #pragma omp for schedule(runtime)
        for (int row = 0; row < config.rows; ++row) {
            if (row == 0) {
                actual_threads = omp_get_num_threads();
            }
            grayscale_row(rgb, gray, row, config.columns);
        }

        #pragma omp for schedule(runtime) nowait
        for (int row = 0; row < config.rows; ++row) {
            sobel_row(gray, sobel, edges, row, config);
        }
    }
    return actual_threads;
}

} // namespace processor
