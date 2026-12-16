/**
 * @file sobel_cpu.cpp
 * @brief Single-threaded RGB888 grayscale and Sobel stages.
 */
#include "sobel_cpu.hpp"

#include <algorithm>

#include "fixed_point.hpp"

namespace processor {

// Grayscale: walk the packed RGB input and byte output in row-major order.
void grayscale_cpu(const std::uint8_t* rgb, std::uint8_t* gray) {
    for (std::size_t pixel = 0; pixel < pixel_count; ++pixel) {
        gray[pixel] = grayscale_pixel(rgb + pixel * rgb_bytes_per_pixel);
    }
}

// Sobel: clear the border and visit only complete neighborhoods.
void sobel_cpu(const std::uint8_t* gray, std::uint8_t* sobel, std::uint8_t* edges) {
    std::fill_n(sobel, pixel_count, 0);
    std::fill_n(edges, pixel_count, 0);

    // Visit only pixels with a complete 3 x 3 input window.
    for (std::size_t row = 1; row < height - 1; ++row) {
        for (std::size_t col = 1; col < width - 1; ++col) {
            const std::size_t center = row * width + col;
            const auto* middle_left = gray + center - 1;
            const auto magnitude = sobel_magnitude(
                middle_left - width, middle_left, middle_left + width);
            sobel[center] = scale_sobel(magnitude);
            edges[center] = threshold_sobel(magnitude);
        }
    }
}

} // namespace processor
