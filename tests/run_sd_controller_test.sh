#!/bin/bash
# Simulate the SD card controller with Icarus Verilog (package iverilog).
set -e
cd "$(dirname "$0")/.."
rtl=vivado_proj/ip_rtl/sdc
out=$(mktemp -d)
trap 'rm -rf "$out"' EXIT
iverilog -g2012 -I $rtl -o "$out/test" -s sd_controller_tb tests/sd_controller_tb.sv $rtl/*.v
vvp "$out/test" | tee "$out/log"
grep -q '^PASS' "$out/log"
