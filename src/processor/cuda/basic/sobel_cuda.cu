/**
 * @file sobel_cuda.cu
 * @brief One-pixel-per-thread CUDA kernels and their host-side processor.
 */
#include <cuda_runtime.h>

#include "sobel_cuda.hpp"

#include <cstdio>
#include <limits>
#include <ostream>
#include <stdexcept>
#include <string>
#include <type_traits>

#include "fixed_point.hpp"

namespace processor {
namespace {

// Each adjacent x index addresses an adjacent pixel in the packed row.
/**
 * @brief Convert one RGB888 pixel per thread to fixed-point grayscale.
 * @param rgb Packed device RGB888 buffer.
 * @param gray Device grayscale output.
 * @param columns Image width.
 * @param rows Image height.
 */
__global__ void grayscale_basic_kernel(const std::uint8_t* rgb, std::uint8_t* gray,
                                        unsigned columns, unsigned rows) {
    const auto x = blockIdx.x * blockDim.x + threadIdx.x;
    const auto y = blockIdx.y * blockDim.y + threadIdx.y;
    if (x >= columns || y >= rows) {
        return;
    }
    const auto pixel = static_cast<std::size_t>(y) * columns + x;
    gray[pixel] = grayscale_pixel(rgb + pixel * rgb_bytes_per_pixel);
}

/**
 * @brief Read a grayscale neighborhood and write its scaled magnitude and edge flag.
 * @param gray Device grayscale input.
 * @param sobel Device scaled magnitude output.
 * @param edges Device thresholded edge output.
 * @param columns Image width.
 * @param rows Image height.
 */
__global__ void sobel_basic_kernel(const std::uint8_t* gray, std::uint8_t* sobel,
                                    std::uint8_t* edges, unsigned columns, unsigned rows) {
    const auto x = blockIdx.x * blockDim.x + threadIdx.x;
    const auto y = blockIdx.y * blockDim.y + threadIdx.y;
    if (x >= columns || y >= rows) {
        return;
    }
    const auto pixel = static_cast<std::size_t>(y) * columns + x;
    // Check borders before forming any neighboring pointers, including for 1-pixel images.
    if (x == 0 || y == 0 || x == columns - 1 || y == rows - 1) {
        sobel[pixel] = edges[pixel] = 0;
        return;
    }
    const auto* middle = gray + pixel - 1;
    const auto magnitude = sobel_magnitude(middle - columns, middle, middle + columns);
    sobel[pixel] = scale_sobel(magnitude);
    edges[pixel] = threshold_sobel(magnitude);
}

/**
 * @brief Cooperatively load a grayscale tile and halo, optionally converting RGB during loading.
 * @param input Device grayscale or packed RGB888 input.
 * @param gray Device grayscale output for fused processing.
 * @param sobel Device scaled magnitude output.
 * @param edges Device thresholded edge output.
 * @param columns Image width.
 * @param rows Image height.
 */
template <unsigned Factor, bool Fused = false>
__global__ void sobel_tiled_kernel(const std::uint8_t* input, std::uint8_t* gray,
                                  std::uint8_t* sobel, std::uint8_t* edges,
                                  unsigned columns, unsigned rows) {
    extern __shared__ std::uint8_t tile[];
    const unsigned output_width = blockDim.x * Factor;
    const unsigned tile_width = output_width + 2;
    const unsigned origin_x = blockIdx.x * output_width;
    const unsigned origin_y = blockIdx.y * blockDim.y;
    const unsigned tid = threadIdx.y * blockDim.x + threadIdx.x;
    // Unsigned halo coordinates below zero wrap and fail the bounds check.
    for (unsigned i = tid; i < tile_width * (blockDim.y + 2); i += blockDim.x * blockDim.y) {
        const unsigned x = origin_x + i % tile_width - 1;
        const unsigned y = origin_y + i / tile_width - 1;
        tile[i] = 0;
        if (x < columns && y < rows) {
            const auto pixel = static_cast<std::size_t>(y) * columns + x;
            if constexpr (Fused) {
                tile[i] = grayscale_pixel(input + pixel * rgb_bytes_per_pixel);
            } else {
                tile[i] = input[pixel];
            }
        }
    }
    // Even threads outside a partial output tile contribute loads and reach this barrier.
    __syncthreads();
    const unsigned y = origin_y + threadIdx.y;
    if (y >= rows) {
        return;
    }
    #pragma unroll
    for (unsigned k = 0; k < Factor; ++k) {
        const unsigned local_x = threadIdx.x + k * blockDim.x;
        const unsigned x = origin_x + local_x;
        if (x >= columns) {
            continue;
        }
        const auto pixel = static_cast<std::size_t>(y) * columns + x;
        const auto* middle = tile + (threadIdx.y + 1) * tile_width + local_x;
        if constexpr (Fused) {
            // Only the thread owning this output writes it. Halo loads never write globally.
            gray[pixel] = middle[1];
        }
        if (x == 0 || y == 0 || x == columns - 1 || y == rows - 1) {
            sobel[pixel] = edges[pixel] = 0;
            continue;
        }
        const auto magnitude = sobel_magnitude(middle - tile_width, middle, middle + tile_width);
        sobel[pixel] = scale_sobel(magnitude);
        edges[pixel] = threshold_sobel(magnitude);
    }
}

/**
 * @brief Fuse grayscale and Sobel by converting each thread's RGB neighborhood in place.
 * @param rgb Packed device RGB888 input.
 * @param gray Device grayscale output.
 * @param sobel Device scaled magnitude output.
 * @param edges Device thresholded edge output.
 * @param columns Image width.
 * @param rows Image height.
 */
__global__ void fused_naive_kernel(const std::uint8_t* rgb, std::uint8_t* gray,
                                  std::uint8_t* sobel, std::uint8_t* edges,
                                  unsigned columns, unsigned rows) {
    const unsigned x = blockIdx.x * blockDim.x + threadIdx.x;
    const unsigned y = blockIdx.y * blockDim.y + threadIdx.y;
    if (x >= columns || y >= rows) {
        return;
    }
    const auto pixel = static_cast<std::size_t>(y) * columns + x;
    const auto convert = [&](std::size_t index) {
        return grayscale_pixel(rgb + index * rgb_bytes_per_pixel);
    };
    const auto center = convert(pixel);
    gray[pixel] = center;
    if (x == 0 || y == 0 || x == columns - 1 || y == rows - 1) {
        sobel[pixel] = edges[pixel] = 0;
        return;
    }
    const auto upper = pixel - columns;
    const auto lower = pixel + columns;
    const std::uint8_t top[]{convert(upper - 1), convert(upper), convert(upper + 1)};
    const std::uint8_t middle[]{convert(pixel - 1), center, convert(pixel + 1)};
    const std::uint8_t bottom[]{convert(lower - 1), convert(lower), convert(lower + 1)};
    const auto magnitude = sobel_magnitude(top, middle, bottom);
    sobel[pixel] = scale_sobel(magnitude);
    edges[pixel] = threshold_sobel(magnitude);
}

/**
 * @brief Process Factor pixels per thread, with neighboring lanes accessing neighboring pixels.
 * @param input Packed RGB888 for grayscale, or grayscale for Sobel.
 * @param output Grayscale or scaled Sobel output.
 * @param edges Thresholded output for Sobel, unused for grayscale.
 * @param columns Image width.
 * @param rows Image height.
 */
template <unsigned Factor, bool Grayscale>
__global__ void coarsened_kernel(const std::uint8_t* input, std::uint8_t* output,
                                 std::uint8_t* edges, unsigned columns, unsigned rows) {
    const unsigned base_x = blockIdx.x * blockDim.x * Factor + threadIdx.x;
    const unsigned y = blockIdx.y * blockDim.y + threadIdx.y;
    if (y >= rows) {
        return;
    }
    #pragma unroll
    for (unsigned k = 0; k < Factor; ++k) {
        const unsigned x = base_x + k * blockDim.x;
        if (x >= columns) {
            continue;
        }
        const auto pixel = static_cast<std::size_t>(y) * columns + x;
        if constexpr (Grayscale) {
            output[pixel] = grayscale_pixel(input + pixel * rgb_bytes_per_pixel);
        } else if (x == 0 || y == 0 || x == columns - 1 || y == rows - 1) {
            output[pixel] = edges[pixel] = 0;
        } else {
            const auto* middle = input + pixel - 1;
            const auto magnitude = sobel_magnitude(middle - columns, middle, middle + columns);
            output[pixel] = scale_sobel(magnitude);
            edges[pixel] = threshold_sobel(magnitude);
        }
    }
}

// Select an unrolled kernel without introducing a device-side factor branch.
template <typename Launch>
void dispatch_factor(unsigned factor, const Launch& launch) {
    switch (factor) {
    case 1: launch(std::integral_constant<unsigned, 1>{}); break;
    case 2: launch(std::integral_constant<unsigned, 2>{}); break;
    case 4: launch(std::integral_constant<unsigned, 4>{}); break;
    case 8: launch(std::integral_constant<unsigned, 8>{}); break;
    default: throw std::invalid_argument("Coarsening factor must be 1, 2, 4, or 8");
    }
}

// Propagate failures in normal operations, and report cleanup failures without throwing.
void check(cudaError_t status, const char* operation) {
    if (status != cudaSuccess) {
        throw std::runtime_error(std::string(operation) + ": " + cudaGetErrorString(status));
    }
}

void check_cleanup(cudaError_t status, const char* operation) noexcept {
    if (status != cudaSuccess) {
        std::fprintf(stderr, "%s: %s\n", operation, cudaGetErrorString(status));
    }
}

cudaDeviceProp current_device_properties() {
    int device = 0;
    cudaDeviceProp properties{};
    check(cudaGetDevice(&device), "cudaGetDevice");
    check(cudaGetDeviceProperties(&properties, device), "cudaGetDeviceProperties");
    return properties;
}

} // namespace

// Owning state survives partial construction so failed allocations still get cleaned up.
/** @brief Hold device allocations, launch dimensions, and reusable timing events. */
struct CudaProcessor::State {
    unsigned columns = 0;
    unsigned rows = 0;
    std::size_t pixels = 0;
    CudaGeometry geometry{};
    CudaVariant variant = CudaVariant::basic;
    unsigned shared_bytes = 0;
    unsigned factor = 1;
    unsigned grayscale_grid_x = 0;
    std::uint8_t* rgb = nullptr;
    std::uint8_t* gray = nullptr;
    std::uint8_t* sobel = nullptr;
    std::uint8_t* edges = nullptr;
    cudaEvent_t start = nullptr;
    cudaEvent_t stop = nullptr;

    /** @brief Release each resource that was successfully allocated. */
    ~State() {
        for (auto event : {start, stop}) {
            if (event) {
                check_cleanup(cudaEventDestroy(event), "cudaEventDestroy");
            }
        }
        for (auto* buffer : {rgb, gray, sobel, edges}) {
            if (buffer) {
                check_cleanup(cudaFree(buffer), "cudaFree");
            }
        }
    }
};

CudaProcessor::CudaProcessor(int columns, int rows, CudaBlock block, CudaVariant variant,
                             unsigned factor)
    : state_(std::make_unique<State>()) {
    if (columns < 1 || rows < 1 || static_cast<std::size_t>(rows)
            > std::numeric_limits<std::size_t>::max() / rgb_bytes_per_pixel / columns) {
        throw std::invalid_argument("Invalid CUDA image dimensions");
    }
    const auto device = current_device_properties();
    if (block.x == 0 || block.y == 0
        || block.x > static_cast<unsigned>(device.maxThreadsDim[0])
        || block.y > static_cast<unsigned>(device.maxThreadsDim[1])
        || block.x > static_cast<unsigned>(device.maxThreadsPerBlock) / block.y) {
        throw std::invalid_argument("CUDA block dimensions exceed device limits");
    }
    auto& state = *state_;
    state.variant = variant;
    if ((factor != 1 && factor != 2 && factor != 4 && factor != 8)
        || (factor != 1 && variant != CudaVariant::coarsened && variant != CudaVariant::coarsened_sobel
            && !(variant == CudaVariant::tiled_coarsened && factor <= 4))) {
        throw std::invalid_argument("Unsupported coarsening factor for CUDA variant");
    }
    state.factor = factor;
    if (variant == CudaVariant::tiled || variant == CudaVariant::tiled_coarsened
        || variant == CudaVariant::fused_tiled) {
        state.shared_bytes = (block.x * factor + 2) * (block.y + 2);
        if (state.shared_bytes > device.sharedMemPerBlock) {
            throw std::invalid_argument("CUDA tile exceeds shared memory per block");
        }
    }
    state.columns = columns;
    state.rows = rows;
    state.pixels = static_cast<std::size_t>(rows) * columns;
    state.geometry = {block, 1 + (state.columns - 1) / (block.x * factor),
                      1 + (state.rows - 1) / block.y, static_cast<unsigned>(device.warpSize)};
    state.grayscale_grid_x = variant == CudaVariant::coarsened ? state.geometry.grid_x
                             : 1 + (state.columns - 1) / block.x;
    if (state.grayscale_grid_x > static_cast<unsigned>(device.maxGridSize[0])
        || state.geometry.grid_y > static_cast<unsigned>(device.maxGridSize[1])) {
        throw std::invalid_argument("CUDA grid dimensions exceed device limits");
    }
    // Allocation also initializes the context before any warmup or timed pass.
    check(cudaMalloc(&state.rgb, state.pixels * rgb_bytes_per_pixel), "cudaMalloc RGB");
    check(cudaMalloc(&state.gray, state.pixels), "cudaMalloc grayscale");
    check(cudaMalloc(&state.sobel, state.pixels), "cudaMalloc Sobel");
    check(cudaMalloc(&state.edges, state.pixels), "cudaMalloc edges");
    check(cudaEventCreate(&state.start), "cudaEventCreate start");
    check(cudaEventCreate(&state.stop), "cudaEventCreate stop");
}

CudaProcessor::~CudaProcessor() = default;

// Transfers deliberately use pageable CPU buffers and explicit logical copies.
void CudaProcessor::upload_rgb(const std::uint8_t* rgb) {
    check(cudaMemcpy(state_->rgb, rgb, state_->pixels * rgb_bytes_per_pixel,
                     cudaMemcpyHostToDevice), "cudaMemcpy RGB H2D");
}

void CudaProcessor::upload_gray(const std::uint8_t* gray) {
    check(cudaMemcpy(state_->gray, gray, state_->pixels, cudaMemcpyHostToDevice),
          "cudaMemcpy grayscale H2D");
}

void CudaProcessor::download_gray(std::uint8_t* gray) {
    check(cudaMemcpy(gray, state_->gray, state_->pixels, cudaMemcpyDeviceToHost),
          "cudaMemcpy grayscale D2H");
}

void CudaProcessor::download(std::uint8_t* gray, std::uint8_t* sobel, std::uint8_t* edges) {
    download_gray(gray);
    check(cudaMemcpy(sobel, state_->sobel, state_->pixels, cudaMemcpyDeviceToHost),
          "cudaMemcpy Sobel D2H");
    check(cudaMemcpy(edges, state_->edges, state_->pixels, cudaMemcpyDeviceToHost),
          "cudaMemcpy edges D2H");
}

// The default stream orders both kernels and the blocking host-facing copies.
void CudaProcessor::launch(CudaStage stage) {
    const auto& state = *state_;
    const auto& geometry = state.geometry;
    const dim3 block(geometry.block.x, geometry.block.y);
    const dim3 grid(geometry.grid_x, geometry.grid_y);
    if (is_fused(state.variant)) {
        if (stage != CudaStage::combined) {
            throw std::invalid_argument("Fused CUDA variants only support combined processing");
        }
        if (state.variant == CudaVariant::fused_naive) {
            fused_naive_kernel<<<grid, block>>>(
                state.rgb, state.gray, state.sobel, state.edges, state.columns, state.rows);
        } else {
            sobel_tiled_kernel<1, true><<<grid, block, state.shared_bytes>>>(
                state.rgb, state.gray, state.sobel, state.edges, state.columns, state.rows);
        }
        check(cudaGetLastError(), "fused kernel launch");
        return;
    }
    if (stage == CudaStage::grayscale || stage == CudaStage::combined) {
        if (state.variant == CudaVariant::coarsened) {
            dispatch_factor(state.factor, [&](auto factor) {
                coarsened_kernel<decltype(factor)::value, true><<<grid, block>>>(
                    state.rgb, state.gray, nullptr, state.columns, state.rows);
            });
            check(cudaGetLastError(), "coarsened grayscale launch");
        } else {
            const dim3 gray_grid(state.grayscale_grid_x, grid.y);
            grayscale_basic_kernel<<<gray_grid, block>>>(state.rgb, state.gray, state.columns, state.rows);
            check(cudaGetLastError(), "grayscale_basic_kernel launch");
        }
    }
    if (stage == CudaStage::sobel || stage == CudaStage::combined) {
        if (state.variant == CudaVariant::coarsened || state.variant == CudaVariant::coarsened_sobel) {
            dispatch_factor(state.factor, [&](auto factor) {
                coarsened_kernel<decltype(factor)::value, false><<<grid, block>>>(
                    state.gray, state.sobel, state.edges, state.columns, state.rows);
            });
            check(cudaGetLastError(), "coarsened Sobel launch");
            return;
        }
        if (state.variant == CudaVariant::tiled || state.variant == CudaVariant::tiled_coarsened) {
            dispatch_factor(state.factor, [&](auto factor) {
                sobel_tiled_kernel<decltype(factor)::value><<<grid, block, state.shared_bytes>>>(
                    state.gray, nullptr, state.sobel, state.edges, state.columns, state.rows);
            });
            check(cudaGetLastError(), "sobel_tiled_kernel launch");
            return;
        }
        sobel_basic_kernel<<<grid, block>>>(state.gray, state.sobel, state.edges,
                                           state.columns, state.rows);
        check(cudaGetLastError(), "sobel_basic_kernel launch");
    }
}

void CudaProcessor::synchronize() {
    check(cudaStreamSynchronize(nullptr), "cudaStreamSynchronize");
}

void CudaProcessor::fill_outputs(std::uint8_t value) {
    for (auto* output : {state_->gray, state_->sobel, state_->edges}) {
        check(cudaMemset(output, value, state_->pixels), "cudaMemset output");
    }
}

// Event timing begins after the input is staged on the device.
double CudaProcessor::measure_kernel(CudaStage stage) {
    check(cudaEventRecord(state_->start), "cudaEventRecord start");
    launch(stage);
    check(cudaEventRecord(state_->stop), "cudaEventRecord stop");
    check(cudaEventSynchronize(state_->stop), "cudaEventSynchronize stop");
    float elapsed_ms = 0;
    check(cudaEventElapsedTime(&elapsed_ms, state_->start, state_->stop), "cudaEventElapsedTime");
    return elapsed_ms;
}

CudaGeometry CudaProcessor::geometry(CudaStage stage) const {
    auto geometry = state_->geometry;
    if (stage == CudaStage::grayscale) {
        geometry.grid_x = state_->grayscale_grid_x;
        geometry.factor = state_->variant == CudaVariant::coarsened ? state_->factor : 1;
    } else {
        geometry.factor = state_->factor;
        geometry.shared_bytes = state_->shared_bytes;
    }
    return geometry;
}

void CudaProcessor::report_device(std::ostream& out) {
    const auto p = current_device_properties();
    int driver = 0;
    int runtime = 0;
    std::size_t free_bytes = 0;
    std::size_t total_bytes = 0;
    check(cudaDriverGetVersion(&driver), "cudaDriverGetVersion");
    check(cudaRuntimeGetVersion(&runtime), "cudaRuntimeGetVersion");
    check(cudaMemGetInfo(&free_bytes, &total_bytes), "cudaMemGetInfo");
    out << "GPU: " << p.name << ", compute capability " << p.major << '.' << p.minor
        << ", integrated=" << p.integrated << ", SMs=" << p.multiProcessorCount
        << ", warp=" << p.warpSize << ", max threads/block=" << p.maxThreadsPerBlock
        << ", max threads/SM=" << p.maxThreadsPerMultiProcessor
        << ", shared bytes/block=" << p.sharedMemPerBlock << '\n'
        << "Max block " << p.maxThreadsDim[0] << 'x' << p.maxThreadsDim[1] << 'x'
        << p.maxThreadsDim[2] << ", max grid " << p.maxGridSize[0] << 'x'
        << p.maxGridSize[1] << 'x' << p.maxGridSize[2] << ", free/total global bytes "
        << free_bytes << '/' << total_bytes << ", concurrent kernels=" << p.concurrentKernels
        << ", copy engines=" << p.asyncEngineCount << ", CUDA driver/runtime="
        << driver << '/' << runtime << ", NVCC " << __CUDACC_VER_MAJOR__ << '.'
        << __CUDACC_VER_MINOR__ << '.' << __CUDACC_VER_BUILD__ << '\n';
}

} // namespace processor
