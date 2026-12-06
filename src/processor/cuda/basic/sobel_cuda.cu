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

CudaProcessor::CudaProcessor(int columns, int rows, CudaBlock block)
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
    state.columns = columns;
    state.rows = rows;
    state.pixels = static_cast<std::size_t>(rows) * columns;
    state.geometry = {block, 1 + (state.columns - 1) / block.x,
                      1 + (state.rows - 1) / block.y, static_cast<unsigned>(device.warpSize)};
    if (state.geometry.grid_x > static_cast<unsigned>(device.maxGridSize[0])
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
    if (stage == CudaStage::grayscale || stage == CudaStage::combined) {
        grayscale_basic_kernel<<<grid, block>>>(state.rgb, state.gray, state.columns, state.rows);
        check(cudaGetLastError(), "grayscale_basic_kernel launch");
    }
    if (stage == CudaStage::sobel || stage == CudaStage::combined) {
        sobel_basic_kernel<<<grid, block>>>(state.gray, state.sobel, state.edges,
                                           state.columns, state.rows);
        check(cudaGetLastError(), "sobel_basic_kernel launch");
    }
}

void CudaProcessor::synchronize() {
    check(cudaStreamSynchronize(nullptr), "cudaStreamSynchronize");
}

double CudaProcessor::measure_kernel(CudaStage stage) {
    check(cudaEventRecord(state_->start), "cudaEventRecord start");
    launch(stage);
    check(cudaEventRecord(state_->stop), "cudaEventRecord stop");
    check(cudaEventSynchronize(state_->stop), "cudaEventSynchronize stop");
    float elapsed_ms = 0;
    check(cudaEventElapsedTime(&elapsed_ms, state_->start, state_->stop), "cudaEventElapsedTime");
    return elapsed_ms;
}

CudaGeometry CudaProcessor::geometry() const { return state_->geometry; }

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
