# QMTECH Wukong XC7A100T: clock, reset and DDR3 reference voltage

## Clock Signal
set_property -dict {PACKAGE_PIN M21 IOSTANDARD LVCMOS33} [get_ports sys_clock]

## Reset button
set_property -dict {PACKAGE_PIN M6 IOSTANDARD LVCMOS33} [get_ports reset]

set_property INTERNAL_VREF 0.675 [get_iobanks 16]

# SD card detect and reset
set sdio_clock [get_clocks -of_objects [get_pins -hier SD/clock]]
set_max_delay -from $sdio_clock -to [get_ports sdio_reset] -datapath_only 100.0
set_min_delay -from $sdio_clock -to [get_ports sdio_reset] 0.0
set_max_delay -from [get_ports sdio_cd] -to $sdio_clock -datapath_only 100.0
set_min_delay -from [get_ports sdio_cd] -to $sdio_clock 0.0
