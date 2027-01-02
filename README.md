# riscv-ml

# Machine Learning project using RISC-V and NVDLA on Linux

`ricv-ml` project contains FPGA prototype of functional RISCV core able to :
- run Linux rootfs build with riscv toolchain ( from `SDCARD` )
- connect to SDCARD core
- connect to DDR3 
- connect to NVDLA core ( not tested )
- run nvdla driver on Linux ( not implemented )
- run ml projects ( not implemented )       

`RISCV` core was generated with https://bar.eecs.berkeley.edu/projects/rocket_chip.html 
and was configured for `RochetChip` version with virtual memory , i$ and d$.

Github project for `RocketChip` : https://github.com/chipsalliance/rocket-chip/blob/master/README.md

Github project for `NVDLA` : https://github.com/nvdla


## Content
* `Makefile`, `build_image.sh` - build Linux, U-Boot and OpenSBI  
* `mk-sd-image`, `mk-sd-card` - create the SD card  
* `patches` - drivers, configuration and patches for Linux, U-Boot and OpenSBI  
* `gen_linux_img` - older build scripts, now calling the `Makefile`  
* `img` - diagrams  
* `old_ip` - older AXI4 and DDR ip cores, not used by the project  
* `nvdla` - rtl for NVIDIA Deep Learning Accelerator ( `NOT` connected to RocketChip )   
* `qmtech_board` - Vivado board configuration
* `vivado_proj` - RocketChip project ( constraints & ip cores )
* `tests` - check of the Vivado script, and a simulation of the SD card controller (needs `iverilog`). Both run without Vivado


## HARDWARE
Two setups are supported. The Wukong is the default.

* `board` [Qmtech Wukong](https://github.com/DavidJRichards/QMTECH_XC7A100T_Wukong_Board) :
  * `fpga` - XILINX XC7A100T ( 101,440 LC )
  * `ddr3` - MICRON MT41K128M16JT-125:K, 256M
  * `spi ` - S25FL128L,16M
  * `eth ` - RealTek RTL8211EG
  * `clk ` - 50 MHz  
* `board` [ZYJZGW XC7K325T Starter Kit](https://github.com/ChinaQMTECH/ZYJZGW_Kintex-7_XC7K325T_Starter_Kit),
  core board on the daughter board of the kit ( not tested on hardware ) :
  * `fpga` - XILINX XC7K325T ( 326,080 LC )
  * `ddr3` - MICRON MT41K128M16JT-125:K, 256M
  * `spi ` - S25FL256L, 32M
  * `sd  ` - microSD slot `J5` on the daughter board, used to boot Linux
  * `uart` - Pmod `J13` : pin 4 is the FPGA output, pin 10 the FPGA input, pin 5 ground. Use a 3.3 V USB to UART adapter
  * `clk ` - 50 MHz

  Keep jumper `J3` on the daughter board closed: it supplies 1.8 V to FPGA banks 12, 13, 32 and 33.

**Warning:** core board header `U4` must never get 3.3 V, it can damage the FPGA. So do not use the
[daughter board with RP2040](https://github.com/ChinaQMTECH/DB_FPGA_with_RP2040) with this core board.

## SOFTWARE
* `EDA` - Vivado. The project script was tested with 2026.1 and written for 2021.1
* `OS` - Debian or Ubuntu
* Build tools: run `make apt-install` (needs `make` and `sudo`), then `make check-tools`

## IP CORES
* `axi4-uart`  - AXI4 UART
* `sdc`  - AXI4 SDC controller
* `ddr3` - AXI4 Xilinx MIG  /  from Github project [DDR](https://github.com/buttercutter/DDR/blob/main/README.md)

## BUILD Linux

```
git clone https://github.com/imocanu/riscv-ml
cd riscv-ml
make apt-install
./build_image.sh
```

The first run downloads the pinned sources as git submodules: Linux 5.17.9,
U-Boot 2022.01-rc4 and OpenSBI 1.0. Later runs do not reset them, but they copy the
files from `patches` again, so make lasting changes there.

| Result | Content |
|-|-|
| `linux/arch/riscv/boot/Image` | Linux kernel |
| `build/boot.elf` | OpenSBI and U-Boot |

Options:
* `JOBS=8 ./build_image.sh` - limit the number of parallel jobs
* `./build_image.sh JTAG_BOOT=1` - boot a kernel and initrd already loaded into RAM
* `./build_image.sh ROOTFS=NFS ROOTFS_URL=<server>:<path>` - use a root file system over NFS

`workspace/boot.elf` is a prebuilt boot loader from July 2022. The build does not use
or change it.

## BUILD Vivado Project
* Project contains following components :
  * RocketChip cpu
  * DDR controller
  * IO : SPI & SDC & UART
  * PLL
  * BSCAN

* Generate project
  * cd <path>/vivado_proj
  * vivado -mode batch -source riscv-ml.tcl
  * For the XC7K325T board: vivado -mode batch -source riscv-ml.tcl -tclargs --board zyjzgw-xc7k325t
    creates the project in `vivado_proj/riscv-ml-xc7k325t`
  * The Wukong board files are taken from `qmtech_board`
  * Without `--board`, this replaces the folder `vivado_proj/riscv-ml`, so save your changes there first
  * The saved project in that folder still uses an 80 MHz CPU clock, and the unused copy
    `ip_rtl/bd/riscv.bd` uses 70 MHz. Generate the project again instead of using them
  * The saved project is an unfinished edit: its DDR controller is not connected to the CPU
    or to the memory pins, so Linux cannot run on it. The script has the same blocks and
    connections as the build from June 2022

* CPU clock is 50 MHz
  * The RocketChip timer ticks every 100 CPU clocks, and the boot ROM tells Linux it runs at 500 kHz
  * With another clock, Linux time runs fast or slow. To change it, generate RocketChip again
    for the new frequency, then set `CLKOUT1` in `riscv-ml.tcl`

* Check memory address :

| IP core | ADDRESS |
|-|-|
| RocketChip/DMA | 0x0000_0000 |
| IO/SPI | 0x44A0_0000 |
| IO/UART | 0x6001_0000 | 
| IO/SDC | 0x6000_0000 |
| DDR/mig_7 | 0x8000_0000 - 0x8FFF_FFFF (256 MB) | 

* Block Design :
![bd](img/riscv-ml.png)
* Top design is `riscv_wrapper.v`
* Generate bitstream
![bd](img/result.png)

## RUN Linux
* Put a USB card reader with the SD card in the PC and run `./mk-sd-card`
  * It builds what is missing, downloads a Debian root file system and creates the image
  * It shows each USB disk and asks before writing. Everything on that disk is lost
  * To create only the image file, run `./mk-sd-image`
* Boot log :

![boot_log](img/boot.png)

## NVDLA 
* Project is NOT tested or connected to RocketChip
* linux driver - https://github.com/caihuoq/nvdla
* rtl - folder `nvdla`

## LICENSE
The project is under the Apache License 2.0 ( `LICENSE` ), except for parts from other projects:
* `nvdla` - NVDLA Open Hardware License ( `nvdla/LICENSE` )
* `vivado_proj/ip_rtl/sdc` - LGPL 2.1 ( `license.txt` in that folder )
* Other files that name their own license, such as the Linux drivers in `patches`
