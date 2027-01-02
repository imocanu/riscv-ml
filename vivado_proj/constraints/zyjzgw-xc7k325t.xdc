# ZYJZGW XC7K325T Starter Kit: core board on the daughter board of the kit
# (ZYJZGW_DB_KINTEX-7_V01). Core board header U5 is J4 on the daughter board.
#
# WARNING: header U4 goes to FPGA banks 12, 13, 32 and 33, which run at 1.8 V.
# Banks 32 and 33 are damaged by 3.3 V. This file uses only 3.3 V pins on U5.

# Stop the build if a port has no pin: a pin chosen by Vivado could be on a
# bank with another voltage
set_property SEVERITY {Error} [get_drc_checks NSTD-1]
set_property SEVERITY {Error} [get_drc_checks UCIO-1]

# Clock, 50 MHz
set_property -dict {PACKAGE_PIN F22 IOSTANDARD LVCMOS33} [get_ports sys_clock]

# Reset, active low: Pmod J13 pin 3. Leave it open, or connect it to ground to
# reset. The keys are not used because they are on a 1.8 V bank.
set_property -dict {PACKAGE_PIN D10 IOSTANDARD LVCMOS33 PULLUP TRUE} [get_ports reset]

# UART on Pmod J13: pin 4 is the FPGA output, pin 10 the FPGA input
set_property -dict {PACKAGE_PIN B12 IOSTANDARD LVCMOS33 PULLUP TRUE} [get_ports usb_uart_rxd]
set_property -dict {PACKAGE_PIN B11 IOSTANDARD LVCMOS33} [get_ports usb_uart_txd]

# MicroSD slot J5 on the daughter board. Card detect (D26) is not used.
set_property -dict {PACKAGE_PIN B26 IOSTANDARD LVCMOS33 IOB TRUE} [get_ports sdio_clk]
set_property -dict {PACKAGE_PIN F25 IOSTANDARD LVCMOS33 IOB TRUE} [get_ports sdio_cmd]
set_property -dict {PACKAGE_PIN B25 IOSTANDARD LVCMOS33 IOB TRUE} [get_ports {sdio_dat[0]}]
set_property -dict {PACKAGE_PIN C26 IOSTANDARD LVCMOS33 IOB TRUE} [get_ports {sdio_dat[1]}]
set_property -dict {PACKAGE_PIN D25 IOSTANDARD LVCMOS33 IOB TRUE} [get_ports {sdio_dat[2]}]
set_property -dict {PACKAGE_PIN E26 IOSTANDARD LVCMOS33 IOB TRUE} [get_ports {sdio_dat[3]}]

# Configuration flash S25FL256L. Its clock goes through the STARTUPE2 block.
set_property -dict {PACKAGE_PIN C23 IOSTANDARD LVCMOS33} [get_ports {qspi_flash_ss_io[0]}]
set_property -dict {PACKAGE_PIN B24 IOSTANDARD LVCMOS33} [get_ports qspi_flash_io0_io]
set_property -dict {PACKAGE_PIN A25 IOSTANDARD LVCMOS33} [get_ports qspi_flash_io1_io]
set_property -dict {PACKAGE_PIN B22 IOSTANDARD LVCMOS33} [get_ports qspi_flash_io2_io]
set_property -dict {PACKAGE_PIN A22 IOSTANDARD LVCMOS33} [get_ports qspi_flash_io3_io]

# DDR3 at 1.5 V. The memory controller asks for DCI termination on the data pins.
# DCI needs reference resistors on U4 and T7, but the board has none and uses T7
# for the DDR3 reset, so use the same standards without DCI.
set_property INTERNAL_VREF 0.750 [get_iobanks 34]
set_property IOSTANDARD SSTL15 [get_ports {ddr3_sdram_dq[*]}]
set_property IOSTANDARD DIFF_SSTL15 [get_ports {ddr3_sdram_dqs_p[*] ddr3_sdram_dqs_n[*]}]
