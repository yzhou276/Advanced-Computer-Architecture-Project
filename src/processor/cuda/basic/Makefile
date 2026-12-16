# Run from the repository root. CPU-only targets use their existing build commands.
.DEFAULT_GOAL := all

PROCESSOR := src/processor
CUDA_BASIC := $(PROCESSOR)/cuda/basic
BUILD ?= build/processor-cuda
NVCC ?= nvcc
NVCC_FLAGS ?=
CUDA_ARCH ?= sm_87
AARCH64 := $(filter aarch64%,$(shell $(CXX) -dumpmachine))
CPU_TARGET_FLAGS ?= $(if $(AARCH64),-mcpu=cortex-a78ae)
INCLUDES := -I$(PROCESSOR)/include -I$(PROCESSOR)/neon -I$(PROCESSOR)/openMP -I$(PROCESSOR)/benchmarks
COMMON := -std=c++17 $(INCLUDES)
HOST_FLAGS := -Wall -Wextra -pedantic $(CPU_TARGET_FLAGS)
# Keep the controlled CPU reference independent of compiler auto-vectorization.
SCALAR_FLAGS := -fno-tree-loop-vectorize -fno-tree-slp-vectorize
OBJECTS := $(addprefix $(BUILD)/,benchmark_gpu_cuda.o sobel_cuda.o sobel_cpu.o scalar.o)

# Include the optimized CPU comparison when building on an AArch64 target.
ifneq ($(AARCH64),)
OBJECTS += $(addprefix $(BUILD)/,neon.o dlp_openmp.o)
BENCH_HOST_FLAGS := -DPROCESSOR_CUDA_NEON -fopenmp
OPENMP_LINK := -Xcompiler=-fopenmp
endif

.PHONY: all
all: $(BUILD)/benchmark_gpu_cuda

$(BUILD):
	mkdir -p $@

$(BUILD)/sobel_cuda.o: $(CUDA_BASIC)/sobel_cuda.cu | $(BUILD)
	$(NVCC) -ccbin $(CXX) $(COMMON) -O3 -lineinfo -arch=$(CUDA_ARCH) $(NVCC_FLAGS) -MMD -c $< -o $@

$(BUILD)/benchmark_gpu_cuda.o: $(CUDA_BASIC)/benchmark_gpu_cuda.cpp | $(BUILD)
	$(CXX) $(CPPFLAGS) $(CXXFLAGS) $(COMMON) $(HOST_FLAGS) $(BENCH_HOST_FLAGS) -O2 -DCUDA_TARGET_ARCH='"$(CUDA_ARCH)"' -MMD -MP -c $< -o $@

$(BUILD)/sobel_cpu.o: $(PROCESSOR)/src/cpu/sobel_cpu.cpp | $(BUILD)
	$(CXX) $(CPPFLAGS) $(CXXFLAGS) $(COMMON) $(HOST_FLAGS) -O2 -MMD -MP -c $< -o $@

$(BUILD)/scalar.o: $(PROCESSOR)/neon/compiler_rows.cpp | $(BUILD)
	$(CXX) $(CPPFLAGS) $(CXXFLAGS) $(COMMON) $(HOST_FLAGS) -O3 $(SCALAR_FLAGS) -DPROCESSOR_ROW_VARIANT=scalar_rows -MMD -MP -c $< -o $@

$(BUILD)/neon.o: $(PROCESSOR)/neon/neon_rows.cpp | $(BUILD)
	$(CXX) $(CPPFLAGS) $(CXXFLAGS) $(COMMON) $(HOST_FLAGS) -O3 $(SCALAR_FLAGS) -MMD -MP -c $< -o $@

$(BUILD)/dlp_openmp.o: $(PROCESSOR)/neon/dlp_openmp.cpp | $(BUILD)
	$(CXX) $(CPPFLAGS) $(CXXFLAGS) $(COMMON) $(HOST_FLAGS) -O3 -fopenmp -MMD -MP -c $< -o $@

$(BUILD)/benchmark_gpu_cuda: $(OBJECTS)
	$(NVCC) -ccbin $(CXX) -arch=$(CUDA_ARCH) $(OPENMP_LINK) $^ $(LDFLAGS) $(LDLIBS) -o $@

-include $(wildcard $(BUILD)/*.d)
