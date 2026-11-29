#!/bin/bash
set -euo pipefail
cd "$(dirname "$0")/.."
mkdir -p build
cc -std=c11 -Wall -Wextra -Werror -O2 USBControl/scarlett2_probe.c \
  -o build/scarlett2_probe $(pkg-config --cflags --libs libusb-1.0)
echo "Wrote build/scarlett2_probe"
