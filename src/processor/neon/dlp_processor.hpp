/**
 * @file dlp_processor.hpp
 * @brief Shared row traversal for scalar and data-parallel image processors.
 */
#ifndef DLP_PROCESSOR_HPP
#define DLP_PROCESSOR_HPP

#include <algorithm>

#include "dlp_rows.hpp"

namespace processor {

/**
 * @brief Convert one row of an RGB888 image.
 * @param kernel Grayscale row kernel.
 * @param rgb Beginning of the packed RGB image.
 * @param gray Beginning of the separate grayscale image.
 * @param row Zero-based row index.
 * @param columns Image width.
 */
inline void grayscale_dlp_row(GrayscaleRow kernel, const std::uint8_t* rgb,
                              std::uint8_t* gray, int row, int columns) {
    const auto offset = static_cast<std::size_t>(row) * columns;
    kernel(rgb + offset * rgb_bytes_per_pixel, gray + offset, columns);
}

/**
 * @brief Write a Sobel output row, including the zero border.
 * @param kernel Sobel interior kernel.
 * @param gray Beginning of the input grayscale image.
 * @param sobel Beginning of the separate scaled magnitude image.
 * @param edges Beginning of the separate edge image.
 * @param row Zero-based row index.
 * @param columns Image width.
 * @param rows Image height.
 */
inline void sobel_dlp_row(SobelInterior kernel, const std::uint8_t* gray,
                          std::uint8_t* sobel, std::uint8_t* edges,
                          int row, int columns, int rows) {
    const auto offset = static_cast<std::size_t>(row) * columns;
    sobel += offset;
    edges += offset;
    // Small images and boundary rows have no complete Sobel neighborhoods.
    if (row == 0 || row == rows - 1 || columns < 3) {
        std::fill_n(sobel, columns, 0);
        std::fill_n(edges, columns, 0);
        return;
    }
    sobel[0] = sobel[columns - 1] = 0;
    edges[0] = edges[columns - 1] = 0;

    // The interior kernel reads the rows directly from the shared grayscale plane.
    const auto* middle = gray + offset;
    kernel(middle - columns, middle, middle + columns, sobel, edges, columns);
}

/**
 * @brief Convert an RGB888 image using one CPU thread.
 * @param kernels Pair of row kernels for the selected experiment.
 * @param rgb Input RGB image.
 * @param gray Separate grayscale output image.
 * @param columns Positive image width.
 * @param rows Positive image height.
 */
inline void grayscale_dlp(const DlpRows& kernels, const std::uint8_t* rgb,
                          std::uint8_t* gray, int columns = width, int rows = height) {
    for (int row = 0; row < rows; ++row) {
        grayscale_dlp_row(kernels.grayscale, rgb, gray, row, columns);
    }
}

/**
 * @brief Compute scaled Sobel magnitudes and thresholded edges using one CPU thread.
 * @param kernels Pair of row kernels for the selected experiment.
 * @param gray Input grayscale image.
 * @param sobel Separate magnitude output image.
 * @param edges Separate edge output image.
 * @param columns Positive image width.
 * @param rows Positive image height.
 */
inline void sobel_dlp(const DlpRows& kernels, const std::uint8_t* gray,
                      std::uint8_t* sobel, std::uint8_t* edges,
                      int columns = width, int rows = height) {
    for (int row = 0; row < rows; ++row) {
        sobel_dlp_row(kernels.sobel, gray, sobel, edges, row, columns, rows);
    }
}

} // namespace processor

#endif
