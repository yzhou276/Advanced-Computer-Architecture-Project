/**
 * @file sobel_cpu.hpp
 * @brief Sequential fixed-point processing for a 640 x 480 frame.
 */
#ifndef SOBEL_CPU_HPP
#define SOBEL_CPU_HPP

#include <cstdint>

namespace processor {

// The serial interface processes the fixed frame geometry in fixed_point.hpp.

/**
 * @brief Convert one packed RGB888 frame to an 8-bit grayscale frame.
 * @param rgb Input buffer of 921600 bytes in row-major RGB order.
 * @param gray Separate output buffer of 307200 bytes in row-major order.
 */
void grayscale_cpu(const std::uint8_t* rgb, std::uint8_t* gray);

/**
 * @brief Generate scaled Sobel magnitudes and thresholded edges with zero borders.
 * @param gray Input grayscale buffer of 307200 bytes in row-major order.
 * @param sobel Separate 307200-byte output buffer for scaled magnitudes.
 * @param edges Separate 307200-byte output buffer for thresholded edges.
 */
void sobel_cpu(const std::uint8_t* gray, std::uint8_t* sobel, std::uint8_t* edges);

} // namespace processor

#endif
