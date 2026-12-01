#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build/Engine
clang++ -std=c++20 -O2 -Wall -Wextra -Werror -pedantic -IEngine \
    Engine/test_matrix.cpp -o build/Engine/test-matrix
build/Engine/test-matrix
