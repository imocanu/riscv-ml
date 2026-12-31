#!/bin/sh
# Build Linux and the boot loader. Arguments go to make, for example:
#   ./build_image.sh JTAG_BOOT=1
# JOBS sets the number of parallel jobs (default: all processors).
set -e
cd "$(dirname "$0")"
exec make -j"${JOBS:-$(nproc)}" all "$@"
