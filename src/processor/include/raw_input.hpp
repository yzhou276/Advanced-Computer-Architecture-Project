/**
 * @file raw_input.hpp
 * @brief Read and validate one packed RGB888 input frame.
 */
#ifndef RAW_INPUT_HPP
#define RAW_INPUT_HPP

#include <filesystem>
#include <fstream>
#include <stdexcept>
#include <vector>

#include "fixed_point.hpp"

namespace processor {

/**
 * @brief Read a headerless 640 x 480 frame and reject trailing or missing bytes.
 * @param path File containing packed, row-major RGB888 pixels.
 * @return The input bytes in file order.
 * @throws std::runtime_error If the file cannot be read or has the wrong size.
 */
inline std::vector<std::uint8_t> read_rgb(const std::filesystem::path& path) {
    std::ifstream input(path, std::ios::binary);
    if (!input) {
        throw std::runtime_error("Cannot open input " + path.string());
    }

    std::vector<std::uint8_t> rgb(rgb_frame_bytes);
    const auto bytes = static_cast<std::streamsize>(rgb.size());
    input.read(reinterpret_cast<char*>(rgb.data()), bytes);
    // A valid raw input contains exactly one frame, without headers or padding.
    if (input.gcount() != bytes || input.peek() != std::char_traits<char>::eof()) {
        throw std::runtime_error("Expected exactly 921600 RGB888 bytes in " + path.string());
    }
    if (input.bad()) {
        throw std::runtime_error("Cannot read input " + path.string());
    }
    return rgb;
}

} // namespace processor

#endif
