/**
 * @file dlp_openmp.cpp
 * @brief Run scalar or NEON row kernels with the shared OpenMP scheduler.
 */
#include "dlp_openmp.hpp"

#include "dlp_processor.hpp"
#include "openmp_rows.hpp"

namespace processor {

// Both standalone and paired traversals use the same row kernels.
// The paired traversal waits for all grayscale writes before any Sobel halo read.
int grayscale_dlp_openmp(const DlpRows& kernels, const std::uint8_t* rgb,
                         std::uint8_t* gray, const OpenMpConfig& config) {
    return detail::run_openmp_rows(config, [&](int row) {
        grayscale_dlp_row(kernels.grayscale, rgb, gray, row, config.columns);
    });
}

int sobel_dlp_openmp(const DlpRows& kernels, const std::uint8_t* gray, std::uint8_t* sobel,
                     std::uint8_t* edges, const OpenMpConfig& config) {
    return detail::run_openmp_rows(config, [&](int row) {
        sobel_dlp_row(kernels.sobel, gray, sobel, edges, row, config.columns, config.rows);
    });
}

int pipeline_dlp_openmp(const DlpRows& kernels, const std::uint8_t* rgb, std::uint8_t* gray,
                        std::uint8_t* sobel, std::uint8_t* edges, const OpenMpConfig& config) {
    return detail::run_openmp_pipeline(config, [&](int row) {
        grayscale_dlp_row(kernels.grayscale, rgb, gray, row, config.columns);
    }, [&](int row) {
        sobel_dlp_row(kernels.sobel, gray, sobel, edges, row, config.columns, config.rows);
    });
}

} // namespace processor
