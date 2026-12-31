#!/bin/sh
# Linux 6.x is not supported yet. This script used to hold placeholder commit
# ids for linux and u-boot. To add 6.x, move the linux submodule to a 6.x tag
# and port patches/linux.patch, patches/linux.config and the patches/fpga-axi-*
# drivers to it.
echo "Linux 6.x is not supported yet. Use ./build_image.sh (Linux 5.17.9)." >&2
exit 1
