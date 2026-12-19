CC ?= gcc
CFLAGS ?= -O3 -march=native -fopenmp -Wall -Wextra
NVFLAGS ?= -O3 -arch=native
all: bin/cef-cpu
bin/cef-cpu: src/cpu.c src/core.h src/sieve.h src/u128io.h
	mkdir -p bin && $(CC) $(CFLAGS) -o $@ src/cpu.c
bin/cef-gpu: src/gpu.cu src/core.h src/sieve.h src/u128io.h
	mkdir -p bin && nvcc $(NVFLAGS) -o $@ src/gpu.cu
test: bin/cef-cpu
	python3 tests/test_known.py
clean:
	rm -rf bin
.PHONY: all test clean
