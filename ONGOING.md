# Ongoing work

Open items for riscv-ml, as of 2027-01-02.

## Next
- [ ] Test the ZYJZGW XC7K325T setup on the board, booting from the SD card.
  Check the DDR3 first: it runs at 333 MHz without DCI termination
- [ ] Test the Wukong setup with the new SD card controller
- [ ] Test `mk-sd-card` and `mk-sd-image`

## Later
- [ ] **Raise the SD card speed from 12.5 MHz to 25 MHz** (not yet: first boot at the current speed)
  - The limit is `max-frequency` in the device tree, inside the boot ROM of the generated CPU
  - Plan: U-Boot changes it in the device tree it passes to Linux. No new bitstream needed
  - The controller can go up to 50 MHz, but signal quality is a bigger risk there
- [ ] **PmodSF3** (32 MB serial flash) as extra storage in Linux. Not decided: which board.
  On the ZYJZGW daughter board, Pmod J11 and J12 are free; J13 has the UART
  - Needs a second SPI controller, Linux SPI and MTD options, and a device tree node added by U-Boot

## Ideas, not planned
- Boot from flash instead of the SD card. Needs a change to the boot ROM, which only reads the SD card
- Update Linux, OpenSBI and U-Boot to the versions in vivado-risc-v
- Generate the CPU from source (needs Java)

## Notes: SD card or flash
Highest possible read speed, calculated from the clocks, not measured:

| Setup | Read | Needs |
|-|-|-|
| SD card, today (12.5 MHz, 4 bits) | 6.25 MB/s | - |
| SD card at 25 MHz | 12.5 MB/s | setting in U-Boot |
| SD card at 50 MHz | 25 MB/s | setting in U-Boot |
| Flash with the standard Linux driver (25 MHz, 1 bit) | 3.1 MB/s, less in practice | flash support |
| One flash chip, 4 bits at 50 MHz | 25 MB/s | new controller setup and driver |
| On-board flash and PmodSF3 read together | 50 MB/s | the same, and combining the chips |

- The on-board S25FL256L is rated at 0.85 MB/s for writing and 0.08 to 0.24 MB/s for erasing
- Flash space: about 15.6 MB free on board after the FPGA design, boot loader and kernel, and 32 MB on a PmodSF3

Size of Debian 13 for RISC-V, compressed with xz:

| System | Size |
|-|-|
| Official minimal image, without `apt`, `dpkg`, Perl, languages and time zones | 12.8 MB (measured) |
| Official minimal image | 18.0 MB (measured) |
| Bootable, with network and Dropbear SSH, without `apt` | about 19 MB (estimate) |
| Bootable, with systemd, network, OpenSSH and `apt` | about 27 MB (estimate) |

Decision: stay with the SD card. It is simpler and holds the full Debian.
