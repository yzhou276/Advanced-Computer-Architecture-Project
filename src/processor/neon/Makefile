# Run from the repository root with GNU Make and GCC.
.DEFAULT_GOAL := all

PROCESSOR := src/processor
NEON := $(PROCESSOR)/neon
BUILD ?= build/processor-neon
OBJDUMP ?= objdump
AARCH64 := $(filter aarch64%,$(shell $(CXX) -dumpmachine))
TARGET_FLAGS ?= $(if $(AARCH64),-mcpu=cortex-a78ae)

INCLUDES := -I$(PROCESSOR)/include -I$(PROCESSOR)/openMP -I$(NEON)
COMMON := -std=c++17 -Wall -Wextra -pedantic $(INCLUDES) $(TARGET_FLAGS)
SCALAR_FLAGS := -fno-tree-loop-vectorize -fno-tree-slp-vectorize
DLP_DEFINES := -DPROCESSOR_DLP -DPROCESSOR_NEON -DPROCESSOR_DLP_OPENMP
LEGACY := $(addprefix $(BUILD)/,sobel_cpu.o sobel_cpu_threaded.o sobel_openmp.o)
VECTORS := $(addprefix $(BUILD)/,scalar.o auto_vectorized.o omp_simd.o neon.o dlp_openmp.o)

.PHONY: all legacy neon assembly
all: legacy $(if $(AARCH64),neon)
legacy: $(BUILD)/benchmark_cpu $(BUILD)/test_cpu

ifneq ($(AARCH64),)
neon: $(BUILD)/benchmark_cpu_neon $(BUILD)/test_cpu_neon
assembly: $(addprefix $(BUILD)/,sobel_cpu.asm scalar.asm auto_vectorized.asm omp_simd.asm neon.asm)
else
neon assembly:
	@echo 'NEON requires an AArch64 GCC target. Set CXX to the appropriate compiler.' >&2
	@exit 1
endif

$(BUILD):
	mkdir -p $@

$(BUILD)/sobel_cpu.o: $(PROCESSOR)/src/cpu/sobel_cpu.cpp | $(BUILD)
	$(CXX) $(CPPFLAGS) $(CXXFLAGS) $(COMMON) -O2 -fopt-info-vec-all=$(@:.o=.vec.txt) -MMD -MP -c $< -o $@

$(BUILD)/sobel_cpu_threaded.o: $(PROCESSOR)/src/cpu/sobel_cpu_threaded.cpp | $(BUILD)
	$(CXX) $(CPPFLAGS) $(CXXFLAGS) $(COMMON) -O2 -pthread -MMD -MP -c $< -o $@

$(BUILD)/sobel_openmp.o: $(PROCESSOR)/openMP/sobel_openmp.cpp | $(BUILD)
	$(CXX) $(CPPFLAGS) $(CXXFLAGS) $(COMMON) -O2 -fopenmp -MMD -MP -c $< -o $@

# Build the same row source with isolated vectorization settings.
$(BUILD)/scalar.o: $(NEON)/compiler_rows.cpp | $(BUILD)
	$(CXX) $(CPPFLAGS) $(CXXFLAGS) $(COMMON) -O3 $(SCALAR_FLAGS) -DPROCESSOR_ROW_VARIANT=scalar_rows -MMD -MP -c $< -o $@

$(BUILD)/auto_vectorized.o: $(NEON)/compiler_rows.cpp | $(BUILD)
	$(CXX) $(CPPFLAGS) $(CXXFLAGS) $(COMMON) -O3 -ftree-vectorize -fopt-info-vec-all=$(@:.o=.vec.txt) -DPROCESSOR_ROW_VARIANT=auto_vectorized_rows -MMD -MP -c $< -o $@

$(BUILD)/omp_simd.o: $(NEON)/compiler_rows.cpp | $(BUILD)
	$(CXX) $(CPPFLAGS) $(CXXFLAGS) $(COMMON) -O3 -ftree-vectorize -fopenmp-simd -fopt-info-vec-all=$(@:.o=.vec.txt) -DPROCESSOR_OMP_SIMD -DPROCESSOR_ROW_VARIANT=omp_simd_rows -MMD -MP -c $< -o $@

$(BUILD)/neon.o: $(NEON)/neon_rows.cpp | $(BUILD)
	$(CXX) $(CPPFLAGS) $(CXXFLAGS) $(COMMON) -O3 $(SCALAR_FLAGS) -MMD -MP -c $< -o $@

$(BUILD)/dlp_openmp.o: $(NEON)/dlp_openmp.cpp | $(BUILD)
	$(CXX) $(CPPFLAGS) $(CXXFLAGS) $(COMMON) -O3 -fopenmp -MMD -MP -c $< -o $@

$(BUILD)/benchmark_cpu.o: $(PROCESSOR)/benchmarks/benchmark_cpu.cpp | $(BUILD)
	$(CXX) $(CPPFLAGS) $(CXXFLAGS) $(COMMON) -O2 -pthread -fopenmp -MMD -MP -c $< -o $@

$(BUILD)/test_cpu.o: $(PROCESSOR)/tests/test_cpu.cpp | $(BUILD)
	$(CXX) $(CPPFLAGS) $(CXXFLAGS) $(COMMON) -O2 -pthread -fopenmp -MMD -MP -c $< -o $@

$(BUILD)/benchmark_cpu_neon.o: $(PROCESSOR)/benchmarks/benchmark_cpu.cpp | $(BUILD)
	$(CXX) $(CPPFLAGS) $(CXXFLAGS) $(COMMON) -O2 -pthread -fopenmp $(DLP_DEFINES) -DPROCESSOR_TARGET_FLAGS='"$(TARGET_FLAGS)"' -MMD -MP -c $< -o $@

$(BUILD)/test_cpu_neon.o: $(PROCESSOR)/tests/test_cpu.cpp | $(BUILD)
	$(CXX) $(CPPFLAGS) $(CXXFLAGS) $(COMMON) -O2 -pthread -fopenmp $(DLP_DEFINES) -MMD -MP -c $< -o $@

$(BUILD)/benchmark_cpu: $(BUILD)/benchmark_cpu.o $(LEGACY)
$(BUILD)/test_cpu: $(BUILD)/test_cpu.o $(LEGACY)
$(BUILD)/benchmark_cpu_neon: $(BUILD)/benchmark_cpu_neon.o $(LEGACY) $(VECTORS)
$(BUILD)/test_cpu_neon: $(BUILD)/test_cpu_neon.o $(LEGACY) $(VECTORS)

$(addprefix $(BUILD)/,benchmark_cpu test_cpu benchmark_cpu_neon test_cpu_neon):
	$(CXX) $(CXXFLAGS) $(LDFLAGS) -pthread -fopenmp $^ $(LDLIBS) -o $@

# Disassemble each object so the generated instructions can be compared.
$(BUILD)/%.asm: $(BUILD)/%.o
	$(OBJDUMP) -drC $< > $@

-include $(wildcard $(BUILD)/*.d)
