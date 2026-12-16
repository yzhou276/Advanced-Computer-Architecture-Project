/**
 * @file dlp_rows.hpp
 * @brief Row kernels for controlled scalar and AArch64 data-parallel experiments.
 */
#ifndef DLP_ROWS_HPP
#define DLP_ROWS_HPP

#include "fixed_point.hpp"

namespace processor {

/**
 * @brief Convert one row of packed RGB888 pixels.
 * @param rgb Beginning of the RGB row.
 * @param gray Beginning of the separate grayscale output row.
 * @param columns Number of pixels in the row.
 */
using GrayscaleRow = void (*)(const std::uint8_t* rgb, std::uint8_t* gray, int columns);

/**
 * @brief Compute the interior of a Sobel row from a valid three-row neighborhood.
 * @param top Beginning of the top grayscale row.
 * @param middle Beginning of the middle grayscale row.
 * @param bottom Beginning of the bottom grayscale row.
 * @param sobel Beginning of the separate magnitude output row.
 * @param edges Beginning of the separate edge output row.
 * @param columns Number of pixels in each row, at least three.
 */
using SobelInterior = void (*)(const std::uint8_t* top, const std::uint8_t* middle,
                               const std::uint8_t* bottom, std::uint8_t* sobel,
                               std::uint8_t* edges, int columns);

/** @brief Pair the grayscale and Sobel row kernels for one experiment. */
struct DlpRows {
    GrayscaleRow grayscale;
    SobelInterior sobel;
};

// Each experiment selects a kernel pair without changing the row traversal.
extern const DlpRows scalar_rows;
extern const DlpRows auto_vectorized_rows;
extern const DlpRows omp_simd_rows;
extern const DlpRows neon_rows;

} // namespace processor

#endif
