# Builds Linux, U-Boot and OpenSBI for the riscv-ml FPGA design.
#
#   make check-tools   list missing build tools
#   make submodules    fetch the pinned linux / u-boot / opensbi sources
#   make linux         linux/arch/riscv/boot/Image
#   make bootloader    build/boot.elf (OpenSBI + U-Boot)
#   make all           linux + bootloader
#
# Options:
#   CROSS_COMPILE_LINUX  toolchain prefix (default: riscv64-linux-gnu-)
#   ROOTFS=NFS           boot with the root file system at ROOTFS_URL
#   JTAG_BOOT=1          boot a kernel and initrd already loaded into RAM
#
# The default U-Boot setup boots from the SD card made by mk-sd-image.

CROSS_COMPILE_LINUX ?= riscv64-linux-gnu-
ROOTFS ?= SD
ROOTFS_URL ?= 192.168.0.100:/home/nfsroot/192.168.0.243
JTAG_BOOT ?= 0

# Must match UUID in mk-sd-image
ROOTFS_UUID = 68d82fa1-1bb5-435f-a5e3-862176586eec

# GCC 12 and newer want these extensions named; older compilers may not know them
ISA_EXT = $(shell $(CROSS_COMPILE_LINUX)gcc -march=rv64imac_zicsr_zifencei -mabi=lp64 \
  -x c -c /dev/null -o /dev/null 2>/dev/null && echo _zicsr_zifencei)

REQUIRED_TOOLS = git gcc bc flex bison dtc python3 \
  $(CROSS_COMPILE_LINUX)gcc $(CROSS_COMPILE_LINUX)ld

.PHONY: all apt-install check-tools submodules clean \
	linux linux-patch u-boot u-boot-patch bootloader

all: linux bootloader

# --- tools and sources ---

apt-install:
	sudo apt update
	sudo apt install git make gcc bc flex bison device-tree-compiler python3 \
	  libssl-dev gcc-riscv64-linux-gnu libc6-dev-riscv64-cross \
	  curl dosfstools e2fsprogs fdisk parted rsync

check-tools:
	@missing=; for t in $(REQUIRED_TOOLS) ; do \
	  command -v $$t >/dev/null || missing="$$missing $$t" ; done ; \
	if [ -n "$$missing" ] ; then \
	  echo "Missing tools:$$missing. On Debian or Ubuntu run: make apt-install" ; exit 1 ; fi

# Only fetches submodules that are not there yet, so local changes are kept.
submodules:
	@for m in linux u-boot opensbi ; do \
	  if [ ! -e $$m/.git ] ; then git submodule update --init --depth 1 $$m || exit 1 ; fi ; done

clean:
	@for m in linux u-boot opensbi ; do \
	  if [ -e $$m/.git ] ; then $(MAKE) -C $$m ARCH=riscv CROSS_COMPILE=$(CROSS_COMPILE_LINUX) clean ; fi ; done

# Apply patch $(2) in submodule $(1), unless it is already applied
apply-patch = cd $(1) && { git apply -R --check $(2) 2>/dev/null || git apply $(2) ; }

# --- Debian initrd and rootfs, from the vivado-risc-v project ---

ASSETS = https://api.github.com/repos/eugene-tarassov/vivado-risc-v/releases/assets

debian-riscv64/initrd: ASSET = 59988402
debian-riscv64/rootfs.tar.gz: ASSET = 59988403

debian-riscv64/initrd debian-riscv64/rootfs.tar.gz:
	mkdir -p debian-riscv64
	curl --fail --location --header 'Accept: application/octet-stream' $(ASSETS)/$(ASSET) -o $@.tmp
	mv $@.tmp $@

# --- Linux ---

LINUX_MAKE = $(MAKE) -C linux ARCH=riscv CROSS_COMPILE=$(CROSS_COMPILE_LINUX)

linux-patch: check-tools submodules
	$(call apply-patch,linux,../patches/linux.patch)
	cp -p patches/fpga-axi-eth.c  linux/drivers/net/ethernet/
	cp -p patches/fpga-axi-sdc.c  linux/drivers/mmc/host/
	cp -p patches/fpga-axi-uart.c linux/drivers/tty/serial/
	cp patches/linux.config linux/.config

linux: linux-patch
	$(LINUX_MAKE) olddefconfig
	$(LINUX_MAKE) all

# --- U-Boot ---

U_BOOT_MAKE = $(MAKE) -C u-boot CROSS_COMPILE=$(CROSS_COMPILE_LINUX)
U_BOOT_CONFIG = u-boot/configs/riscv_ml_defconfig

u-boot-patch: check-tools submodules
	$(call apply-patch,u-boot,../patches/u-boot.patch)
	mkdir -p u-boot/board/xilinx/riscv_ml
	cp -p patches/u-boot/riscv_ml/* u-boot/board/xilinx/riscv_ml/
	cp -p patches/u-boot/riscv_ml.h u-boot/include/configs/
	cp patches/u-boot/riscv_ml_defconfig $(U_BOOT_CONFIG)
ifeq ($(ROOTFS),NFS)
	echo 'CONFIG_USE_BOOTARGS=y' >>$(U_BOOT_CONFIG)
	echo 'CONFIG_BOOTCOMMAND="booti $${kernel_addr_r} - $${fdt_addr}"' >>$(U_BOOT_CONFIG)
	echo 'CONFIG_BOOTARGS="root=/dev/nfs rootfstype=nfs rw nfsroot=$(ROOTFS_URL),nolock,vers=4,tcp ip=dhcp earlycon console=ttyAU0,115200n8 locale.LANG=en_US.UTF-8"' >>$(U_BOOT_CONFIG)
else ifeq ($(JTAG_BOOT),1)
	echo 'CONFIG_USE_BOOTARGS=y' >>$(U_BOOT_CONFIG)
	echo 'CONFIG_BOOTCOMMAND="booti $${kernel_addr_r} $${ramdisk_addr_r} $${fdt_addr}"' >>$(U_BOOT_CONFIG)
	echo 'CONFIG_BOOTARGS="ro root=UUID=$(ROOTFS_UUID) earlycon initramfs.runsize=24M locale.LANG=en_US.UTF-8"' >>$(U_BOOT_CONFIG)
endif

u-boot: u-boot-patch
	$(U_BOOT_MAKE) riscv_ml_defconfig
	$(U_BOOT_MAKE) KCFLAGS='-O1 -gno-column-info' all

# --- OpenSBI, with U-Boot as its payload ---

bootloader: u-boot
	mkdir -p opensbi/platform/riscv-ml build
	cp -p patches/opensbi/* opensbi/platform/riscv-ml/
	$(MAKE) -C opensbi CROSS_COMPILE=$(CROSS_COMPILE_LINUX) PLATFORM=riscv-ml \
	  PLATFORM_RISCV_ISA=rv64imafdc$(ISA_EXT) FW_PAYLOAD_PATH=$(CURDIR)/u-boot/u-boot-nodtb.bin
	cp opensbi/build/platform/riscv-ml/firmware/fw_payload.elf build/boot.elf
