#!/bin/sh
# Kept for compatibility: the build now lives in the top-level Makefile.
set -e
cd "$(dirname "$0")/.."
exec make -j"${JOBS:-$(nproc)}" u-boot "$@"
