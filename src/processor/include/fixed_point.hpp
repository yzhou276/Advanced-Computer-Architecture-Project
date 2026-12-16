/**
 * @file fixed_point.hpp
 * @brief Shared fixed-point rules for RGB888 grayscale and Sobel processing.
 */
#ifndef FIXED_POINT_HPP
#define FIXED_POINT_HPP

#include <cstddef>
#include <cstdint>

namespace processor {

#if defined(__CUDACC__)
#define PROCESSOR_HOST_DEVICE __host__ __device__
#else
#define PROCESSOR_HOST_DEVICE
#endif

// Frame layout: all CPU implementations consume the same packed RGB888 geometry.
constexpr std::size_t width = 640;
constexpr std::size_t height = 480;
constexpr std::size_t pixel_count = width * height;
constexpr std::size_t rgb_bytes_per_pixel = 3;
constexpr std::size_t rgb_frame_bytes = pixel_count * rgb_bytes_per_pixel;

// Keep scalar and vector kernels on the same fixed-point coefficients and shifts.
constexpr std::uint8_t grayscale_red = 77;
constexpr std::uint8_t grayscale_green = 150;
constexpr std::uint8_t grayscale_blue = 29;
constexpr int grayscale_shift = 8;
constexpr int sobel_shift = 4;
constexpr std::uint16_t sobel_threshold = 200;

// Grayscale conversion
/**
 * @brief Compute floor((77R + 150G + 29B) / 256) from unsigned RGB888.
 * @param rgb Pointer to three consecutive bytes in R, G, B order.
 * @return Unsigned 8-bit grayscale.
 */
PROCESSOR_HOST_DEVICE inline std::uint8_t grayscale_pixel(const std::uint8_t* rgb) {
    // The largest sum is 65280, so its upper byte is the truncated result.
    const std::uint32_t sum = std::uint32_t{grayscale_red} * rgb[0]
        + std::uint32_t{grayscale_green} * rgb[1] + std::uint32_t{grayscale_blue} * rgb[2];
    return static_cast<std::uint8_t>(sum >> grayscale_shift);
}

// Sobel magnitude, output scaling, and thresholding
/**
 * @brief Compute the unscaled L1 Sobel magnitude of a complete 3 x 3 window.
 * @param top Pointer to the leftmost pixel in the top row of the window.
 * @param middle Pointer to the leftmost pixel in the middle row.
 * @param bottom Pointer to the leftmost pixel in the bottom row.
 * @return Unsigned magnitude in the MATLAB reference's 12-bit range.
 */
PROCESSOR_HOST_DEVICE inline std::uint16_t sobel_magnitude(const std::uint8_t* top,
                                                         const std::uint8_t* middle,
                                                         const std::uint8_t* bottom) {
    // Each gradient is in [-1020, 1020] and fits in the reference's signed 11 bits.
    const std::int32_t gx = -top[0] + top[2] - 2 * middle[0] + 2 * middle[2]
        - bottom[0] + bottom[2];
    const std::int32_t gy = top[0] + 2 * top[1] + top[2]
        - bottom[0] - 2 * bottom[1] - bottom[2];
    return static_cast<std::uint16_t>((gx < 0 ? -gx : gx) + (gy < 0 ? -gy : gy));
}

/**
 * @brief Truncate the low four bits of the unsigned 12-bit magnitude.
 * @param magnitude Unscaled Sobel magnitude.
 * @return The upper eight bits of the magnitude.
 */
PROCESSOR_HOST_DEVICE inline std::uint8_t scale_sobel(std::uint16_t magnitude) {
    return static_cast<std::uint8_t>(magnitude >> sobel_shift);
}

/**
 * @brief Apply the MATLAB edge threshold to the unscaled magnitude.
 * @param magnitude Unscaled Sobel magnitude.
 * @return 255 above 200, otherwise zero.
 */
PROCESSOR_HOST_DEVICE inline std::uint8_t threshold_sobel(std::uint16_t magnitude) {
    return magnitude > sobel_threshold ? 255 : 0;
}

#undef PROCESSOR_HOST_DEVICE

} // namespace processor

#endif
