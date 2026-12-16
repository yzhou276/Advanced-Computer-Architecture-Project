/**
 * @file sobel_openmp.hpp
 * @brief OpenMP grayscale and Sobel stages with configurable row scheduling.
 */
#ifndef SOBEL_OPENMP_HPP
#define SOBEL_OPENMP_HPP

#include "fixed_point.hpp"

namespace processor {

// Team configuration applies to the standalone stages and the shared region.

/** @brief Supported OpenMP row distribution policies. */
enum class OpenMpSchedule { static_rows, dynamic_rows, guided_rows };

/** @brief Frame geometry and requested OpenMP team configuration. */
struct OpenMpConfig {
    int threads = 1;
    OpenMpSchedule schedule = OpenMpSchedule::static_rows;
    int columns = static_cast<int>(width);
    int rows = static_cast<int>(height);
};

/**
 * @brief Convert a packed RGB888 image to grayscale in one parallel region.
 * @param rgb Input buffer of three bytes per pixel in RGB order.
 * @param gray Separate grayscale output buffer with one byte per pixel.
 * @param config Positive frame dimensions, row schedule, and 1-6 requested threads.
 * @return Actual OpenMP team size.
 */
int grayscale_openmp(const std::uint8_t* rgb, std::uint8_t* gray,
                     const OpenMpConfig& config = {});

/**
 * @brief Compute scaled Sobel magnitudes and thresholded edges with zero borders.
 * @param gray Input grayscale buffer with one byte per pixel.
 * @param sobel Separate scaled magnitude output buffer with one byte per pixel.
 * @param edges Separate thresholded output buffer with one byte per pixel.
 * @param config Positive frame dimensions, row schedule, and 1-6 requested threads.
 * @return Actual OpenMP team size.
 */
int sobel_openmp(const std::uint8_t* gray, std::uint8_t* sobel, std::uint8_t* edges,
                 const OpenMpConfig& config = {});

/**
 * @brief Run both stages in one region with a barrier before Sobel reads grayscale.
 * @param rgb Packed RGB888 input buffer.
 * @param gray Separate grayscale output buffer with one byte per pixel.
 * @param sobel Separate scaled magnitude output buffer with one byte per pixel.
 * @param edges Separate thresholded output buffer with one byte per pixel.
 * @param config Positive frame dimensions, row schedule, and 1-6 requested threads.
 * @return Actual OpenMP team size.
 */
int pipeline_openmp(const std::uint8_t* rgb, std::uint8_t* gray, std::uint8_t* sobel,
                    std::uint8_t* edges, const OpenMpConfig& config = {});

} // namespace processor

#endif
