/**
 * @file sobel_cpu_threaded.hpp
 * @brief Static row-parallel fixed-point processing for a 640 x 480 frame.
 */
#ifndef SOBEL_CPU_THREADED_HPP
#define SOBEL_CPU_THREADED_HPP

#include <cstddef>
#include <cstdint>

namespace processor {

// Both calls complete their assigned rows before returning to the caller.

/**
 * @brief Convert a packed RGB888 frame, joining workers before returning.
 * @param rgb Input buffer of 921600 bytes.
 * @param gray Separate output buffer of 307200 bytes.
 * @param threads Worker count (1, 2, 3, 4, or 6).
 * @throws std::invalid_argument If threads is unsupported.
 */
void grayscale_threaded(const std::uint8_t* rgb, std::uint8_t* gray, std::size_t threads);

/**
 * @brief Produce scaled Sobel and thresholded edge frames, joining before returning.
 * @param gray Complete grayscale input buffer of 307200 bytes.
 * @param sobel Separate output buffer of 307200 bytes.
 * @param edges Separate output buffer of 307200 bytes.
 * @param threads Worker count (1, 2, 3, 4, or 6).
 * @throws std::invalid_argument If threads is unsupported.
 */
void sobel_threaded(const std::uint8_t* gray, std::uint8_t* sobel,
                    std::uint8_t* edges, std::size_t threads);

} // namespace processor

#endif
