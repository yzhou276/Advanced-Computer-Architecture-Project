/**
 * @file main.cpp
 * @brief Read one raw RGB888 frame and write the CPU reference outputs.
 */
#include <filesystem>
#include <fstream>
#include <iostream>
#include <stdexcept>
#include <vector>

#include "raw_input.hpp"
#include "sobel_cpu.hpp"

namespace {

using Frame = std::vector<std::uint8_t>;

// Raw output: surface errors from either writing or closing the stream.
void write_raw(const std::filesystem::path& path, const Frame& frame) {
    std::ofstream output(path, std::ios::binary);
    output.write(reinterpret_cast<const char*>(frame.data()),
                 static_cast<std::streamsize>(frame.size()));
    output.close();
    if (!output) {
        throw std::runtime_error("Cannot write output " + path.string());
    }
}

} // namespace

// Entry point: process a single frame and save the three output planes.
/**
 * @brief Run the sequential pipeline on a single packed RGB888 frame.
 * @param argc Number of command-line arguments.
 * @param argv Executable name, input raw file, and new output directory.
 * @return Zero on success or a nonzero status on error.
 */
int main(int argc, char* argv[]) {
    if (argc != 3) {
        std::cerr << "Usage: " << argv[0] << " <input.rgb888.raw> <new-output-directory>\n";
        return 2;
    }

    try {
        const auto rgb = processor::read_rgb(argv[1]);
        Frame gray(processor::pixel_count);
        Frame sobel(processor::pixel_count);
        Frame edges(processor::pixel_count);

        // Sobel reads neighboring rows, so finish the grayscale plane first.
        processor::grayscale_cpu(rgb.data(), gray.data());
        processor::sobel_cpu(gray.data(), sobel.data(), edges.data());

        // Use a new directory so an existing frame or input cannot be overwritten.
        const std::filesystem::path output_directory(argv[2]);
        if (!std::filesystem::create_directory(output_directory)) {
            throw std::runtime_error("Output directory already exists: "
                                     + output_directory.string());
        }
        write_raw(output_directory / "gray.raw", gray);
        write_raw(output_directory / "sobel.raw", sobel);
        write_raw(output_directory / "edges.raw", edges);
    } catch (const std::exception& error) {
        std::cerr << "Error: " << error.what() << '\n';
        return 1;
    }
    return 0;
}
