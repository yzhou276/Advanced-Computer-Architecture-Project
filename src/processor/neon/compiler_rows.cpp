/**
 * @file compiler_rows.cpp
 * @brief Identical pixel loops built with controlled scalar or compiler SIMD flags.
 */
#include "dlp_rows.hpp"

namespace processor {
namespace {

// Scalar, auto-vectorized, and OpenMP SIMD objects share these row bodies.
// Their separate build flags isolate the effect of vectorization.
void grayscale_row(const std::uint8_t* __restrict__ rgb, std::uint8_t* __restrict__ gray,
                   int columns) {
#ifdef PROCESSOR_OMP_SIMD
    #pragma omp simd
#endif
    for (int col = 0; col < columns; ++col) {
        gray[col] = grayscale_pixel(rgb + static_cast<std::size_t>(col) * rgb_bytes_per_pixel);
    }
}

void sobel_interior(const std::uint8_t* top, const std::uint8_t* middle,
                    const std::uint8_t* bottom, std::uint8_t* __restrict__ sobel,
                    std::uint8_t* __restrict__ edges, int columns) {
#ifdef PROCESSOR_OMP_SIMD
    #pragma omp simd
#endif
    for (int col = 1; col < columns - 1; ++col) {
        const auto left = col - 1;
        const auto magnitude = sobel_magnitude(top + left, middle + left, bottom + left);
        sobel[col] = scale_sobel(magnitude);
        edges[col] = threshold_sobel(magnitude);
    }
}

} // namespace

// The build gives each isolated object a distinct exported kernel pair.
extern const DlpRows PROCESSOR_ROW_VARIANT{grayscale_row, sobel_interior};

} // namespace processor
