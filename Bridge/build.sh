#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
clang++ -std=c++20 -O2 -Wall -Wextra -Werror \
    -framework CoreAudio -framework AudioToolbox -framework AudioUnit -framework CoreFoundation \
    Bridge/main.cpp -o build/scarlett-bridge
