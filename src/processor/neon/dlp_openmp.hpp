/**
 * @file dlp_openmp.hpp
 * @brief OpenMP processing using selectable scalar or NEON row kernels.
 */
#ifndef DLP_OPENMP_HPP
#define DLP_OPENMP_HPP

#include "dlp_rows.hpp"
#include "sobel_openmp.hpp"

namespace processor {

// OpenMP distributes rows while the selected DLP kernel processes pixels within a row.

/**
 * @brief Convert RGB888 to grayscale in one OpenMP region.
 * @param kernels Row kernels for the selected experiment.
 * @param rgb Input packed RGB image.
 * @param gray Separate grayscale output image.
 * @param config Frame geometry, scheduling policy, and requested team size.
 * @return Actual OpenMP team size.
 */
int grayscale_dlp_openmp(const DlpRows& kernels, const std::uint8_t* rgb,
                         std::uint8_t* gray, const OpenMpConfig& config);

/**
 * @brief Compute scaled magnitudes and thresholded edges in one OpenMP region.
 * @param kernels Row kernels for the selected experiment.
 * @param gray Input grayscale image.
 * @param sobel Separate magnitude output image.
 * @param edges Separate edge output image.
 * @param config Frame geometry, scheduling policy, and requested team size.
 * @return Actual OpenMP team size.
 */
int sobel_dlp_openmp(const DlpRows& kernels, const std::uint8_t* gray, std::uint8_t* sobel,
                     std::uint8_t* edges, const OpenMpConfig& config);

/**
 * @brief Run grayscale and Sobel in one OpenMP team with an interstage barrier.
 * @param kernels Row kernels for the selected experiment.
 * @param rgb Input packed RGB image.
 * @param gray Separate grayscale output image.
 * @param sobel Separate magnitude output image.
 * @param edges Separate edge output image.
 * @param config Frame geometry, scheduling policy, and requested team size.
 * @return Actual OpenMP team size.
 */
int pipeline_dlp_openmp(const DlpRows& kernels, const std::uint8_t* rgb, std::uint8_t* gray,
                        std::uint8_t* sobel, std::uint8_t* edges, const OpenMpConfig& config);

} // namespace processor

#endif
