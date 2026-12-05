/**
 * @file fixed_point.hpp
 * @brief Shared fixed-point rules for RGB888 grayscale and Sobel processing.
 */
#ifndef FIXED_POINT_HPP
#define FIXED_POINT_HPP

#include <cstddef>
#include <cstdint>

namespace processor {

// Frame layout: all CPU implementations consume the same packed RGB888 geometry.
constexpr std::size_t width = 640;
constexpr std::size_t height = 480;
constexpr std::size_t pixel_count = width * height;
constexpr std::size_t rgb_bytes_per_pixel = 3;
constexpr std::size_t rgb_frame_bytes = pixel_count * rgb_bytes_per_pixel;

// Grayscale conversion
/**
 * @brief Compute floor((77R + 150G + 29B) / 256) from unsigned RGB888.
 * @param rgb Pointer to three consecutive bytes in R, G, B order.
 * @return Unsigned 8-bit grayscale.
 */
inline std::uint8_t grayscale_pixel(const std::uint8_t* rgb) {
    // The largest sum is 65280, so its upper byte is the truncated result.
    const std::uint32_t sum = 77u * rgb[0] + 150u * rgb[1] + 29u * rgb[2];
    return static_cast<std::uint8_t>(sum >> 8);
}

// Sobel magnitude, output scaling, and thresholding
/**
 * @brief Compute the unscaled L1 Sobel magnitude of a complete 3 x 3 window.
 * @param top Pointer to the leftmost pixel in the top row of the window.
 * @param middle Pointer to the leftmost pixel in the middle row.
 * @param bottom Pointer to the leftmost pixel in the bottom row.
 * @return Unsigned magnitude in the MATLAB reference's 12-bit range.
 */
inline std::uint16_t sobel_magnitude(const std::uint8_t* top,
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
inline std::uint8_t scale_sobel(std::uint16_t magnitude) {
    return static_cast<std::uint8_t>(magnitude >> 4);
}

/**
 * @brief Apply the MATLAB edge threshold to the unscaled magnitude.
 * @param magnitude Unscaled Sobel magnitude.
 * @return 255 above 200, otherwise zero.
 */
inline std::uint8_t threshold_sobel(std::uint16_t magnitude) {
    return magnitude > 200 ? 255 : 0;
}

} // namespace processor

#endif
