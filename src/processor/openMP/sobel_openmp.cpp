/**
 * @file sobel_openmp.cpp
 * @brief Row-parallel fixed-point RGB888 grayscale and Sobel.
 */
#include "sobel_openmp.hpp"

#include <algorithm>

#include "openmp_rows.hpp"

namespace processor {
namespace {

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

// Use the shared row traversal with the original processing loops.
int grayscale_openmp(const std::uint8_t* rgb, std::uint8_t* gray,
                     const OpenMpConfig& config) {
    return detail::run_openmp_rows(config, [&](int row) {
        grayscale_row(rgb, gray, row, config.columns);
    });
}

int sobel_openmp(const std::uint8_t* gray, std::uint8_t* sobel, std::uint8_t* edges,
                 const OpenMpConfig& config) {
    return detail::run_openmp_rows(config, [&](int row) {
        sobel_row(gray, sobel, edges, row, config);
    });
}

int pipeline_openmp(const std::uint8_t* rgb, std::uint8_t* gray, std::uint8_t* sobel,
                    std::uint8_t* edges, const OpenMpConfig& config) {
    return detail::run_openmp_pipeline(config, [&](int row) {
        grayscale_row(rgb, gray, row, config.columns);
    }, [&](int row) {
        sobel_row(gray, sobel, edges, row, config);
    });
}

} // namespace processor
