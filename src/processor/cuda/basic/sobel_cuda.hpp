/**
 * @file sobel_cuda.hpp
 * @brief Basic CUDA processor with persistent global-memory buffers.
 */
#ifndef SOBEL_CUDA_HPP
#define SOBEL_CUDA_HPP

#include <cstdint>
#include <iosfwd>
#include <memory>

namespace processor {

/** @brief Two-dimensional CUDA thread block dimensions. */
struct CudaBlock {
    unsigned x = 16;
    unsigned y = 16;
};

/** @brief Actual geometry of each image kernel launch. */
struct CudaGeometry {
    CudaBlock block;
    unsigned grid_x;
    unsigned grid_y;
    unsigned warp_size;
    unsigned factor = 1;
    unsigned shared_bytes = 0;
};

/** @brief Stage selection for individual launches and event measurements. */
enum class CudaStage { grayscale, sobel, combined };

/** @brief CUDA pipeline implementation to launch. */
enum class CudaVariant {
    basic, tiled, coarsened, coarsened_sobel, tiled_coarsened, fused_naive, fused_tiled
};

/**
 * @brief Determine whether a variant only supports combined processing.
 * @param variant Kernel implementation.
 * @return True for either fused kernel.
 */
constexpr bool is_fused(CudaVariant variant) {
    return variant == CudaVariant::fused_naive || variant == CudaVariant::fused_tiled;
}

/**
 * @brief Manage one RGB888, grayscale, magnitude, and edge buffer on the active GPU.
 * @note Use one host thread and the same active CUDA device for the object's lifetime.
 * All operations use the default CUDA stream.
 */
class CudaProcessor {
public:
    /**
     * @brief Validate geometry and allocate buffers and timing events.
     * @param columns Positive image width.
     * @param rows Positive image height.
     * @param block Requested two-dimensional thread block.
     * @param variant Kernel implementation.
     * @param factor Horizontal coarsening factor.
     */
    CudaProcessor(int columns, int rows, CudaBlock block = {},
                  CudaVariant variant = CudaVariant::basic, unsigned factor = 1);

    /** @brief Release CUDA buffers and timing events. */
    ~CudaProcessor();

    /**
     * @brief Copy the packed RGB888 input to device memory.
     * @param rgb Host input of three bytes per pixel.
     */
    void upload_rgb(const std::uint8_t* rgb);

    /**
     * @brief Copy a supplied grayscale plane for independent Sobel processing.
     * @param gray Host input of one byte per pixel.
     */
    void upload_gray(const std::uint8_t* gray);

    /**
     * @brief Enqueue one stage or the ordered grayscale and Sobel sequence.
     * @param stage Stage to enqueue. Its input must already be initialized.
     */
    void launch(CudaStage stage);

    /**
     * @brief Download grayscale after grayscale processing.
     * @param gray Host grayscale output of one byte per pixel.
     */
    void download_gray(std::uint8_t* gray);

    /**
     * @brief Download all three output planes.
     * @param gray Host grayscale output of one byte per pixel.
     * @param sobel Host scaled magnitude output of one byte per pixel.
     * @param edges Host thresholded edge output of one byte per pixel.
     */
    void download(std::uint8_t* gray, std::uint8_t* sobel, std::uint8_t* edges);

    /** @brief Wait for all work in the default stream and report execution errors. */
    void synchronize();

    /**
     * @brief Seed all device output planes before a correctness check.
     * @param value Byte used to fill all three planes.
     */
    void fill_outputs(std::uint8_t value);

    /**
     * @brief Time a GPU-resident stage with CUDA events and wait for completion.
     * @param stage Stage to enqueue. Its input must already be initialized.
     * @return Elapsed CUDA event time in milliseconds.
     */
    double measure_kernel(CudaStage stage);

    /**
     * @brief Return the validated launch dimensions.
     * @param stage Grayscale, Sobel, or the final launch of the combined pipeline.
     * @return Block and grid dimensions and the device warp size.
     */
    CudaGeometry geometry(CudaStage stage = CudaStage::combined) const;

    /**
     * @brief Print properties and runtime versions for the current CUDA device.
     * @param out Destination for diagnostics.
     */
    static void report_device(std::ostream& out);

private:
    struct State;
    std::unique_ptr<State> state_;
};

} // namespace processor

#endif
