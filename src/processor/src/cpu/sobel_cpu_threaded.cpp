/**
 * @file sobel_cpu_threaded.cpp
 * @brief Implement static row partitioning using one std::thread per partition.
 */
#include "sobel_cpu_threaded.hpp"

#include <algorithm>
#include <array>
#include <stdexcept>
#include <thread>

#include "fixed_point.hpp"

namespace processor {
namespace {

// Worker management: divide the frame into contiguous, disjoint row ranges.
template <typename Work>
void run_row_workers(std::size_t threads, const Work& work) {
    if (threads < 1 || (threads > 4 && threads != 6)) {
        throw std::invalid_argument("Expected 1, 2, 3, 4, or 6 workers");
    }

    std::array<std::thread, 6> workers;
    std::size_t started = 0;

    try {
        for (; started < threads; ++started) {
            workers[started] = std::thread(work, height * started / threads,
                                           height * (started + 1) / threads);
        }
    } catch (...) {
        // A failed launch must still join workers that already access the buffers.
        for (std::size_t i = 0; i < started; ++i) {
            workers[i].join();
        }
        throw;
    }
    for (std::size_t i = 0; i < started; ++i) {
        workers[i].join();
    }
}

} // namespace

// Grayscale: flatten each range to stream through RGB and grayscale buffers.
void grayscale_threaded(const std::uint8_t* rgb, std::uint8_t* gray, std::size_t threads) {
    run_row_workers(threads, [=](std::size_t first, std::size_t last) {
        for (std::size_t pixel = first * width; pixel < last * width; ++pixel) {
            gray[pixel] = grayscale_pixel(rgb + pixel * rgb_bytes_per_pixel);
        }
    });
}

// Sobel: each worker owns its border writes and reads the input halo in place.
void sobel_threaded(const std::uint8_t* gray, std::uint8_t* sobel,
                    std::uint8_t* edges, std::size_t threads) {
    run_row_workers(threads, [=](std::size_t first, std::size_t last) {
        for (std::size_t row = first; row < last; ++row) {
            auto* sobel_row = sobel + row * width;
            auto* edge_row = edges + row * width;
            if (row == 0 || row == height - 1) {
                std::fill_n(sobel_row, width, 0);
                std::fill_n(edge_row, width, 0);
                continue;
            }
            sobel_row[0] = sobel_row[width - 1] = 0;
            edge_row[0] = edge_row[width - 1] = 0;

            const auto* middle = gray + row * width;
            const auto* top = middle - width;
            const auto* bottom = middle + width;
            for (std::size_t col = 1; col < width - 1; ++col) {
                const auto offset = col - 1;
                const auto magnitude = sobel_magnitude(top + offset, middle + offset,
                                                       bottom + offset);
                sobel_row[col] = scale_sobel(magnitude);
                edge_row[col] = threshold_sobel(magnitude);
            }
        }
    });
}

} // namespace processor
