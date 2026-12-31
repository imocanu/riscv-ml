# Build Linux

The build runs from the top-level folder. See [BUILD Linux](../README.md#build-linux)
in the main README.

The scripts in this folder only call the top-level `Makefile`:

| Script | Same as |
|-|-|
| `linux.sh`, `update_and_build_linux.sh` | `make linux` |
| `u-boot.sh` | `make u-boot` |

`bootrom.dts` describes the UART and SD card controller. It is the source of the
`io-bus` part of the device tree in the RocketChip boot ROM. Linux and U-Boot read
the device tree from that boot ROM, so changing this file has no effect until
RocketChip is generated again.

`device_tree.dts` is an older device tree for a two-core system with Ethernet. The
build does not use it.

The patches are in [`../patches`](../patches).
