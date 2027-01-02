# Checks vivado_proj/riscv-ml.tcl without Vivado:
#   tclsh tests/check_vivado_project.tcl [board]
# Without a board name, every board is checked.
# Vivado commands are replaced by a stub that records their arguments. Then every
# file given to them must exist, the CPU clock must match the boot ROM, the
# board clock must be on the pin the board has it on, and the
# DDR3 controller must get a setup for the same FPGA and input clock,
# with an active high reset.

set clock_pins {wukong "" zyjzgw-xc7k325t F22}
if {$argc == 0} {
  set failed 0
  foreach name [dict keys $clock_pins] {
    if {[catch {exec [info nameofexecutable] [info script] $name >@stdout 2>@stderr}]} { set failed 1 }
  }
  exit $failed
}
set tested_board [lindex $argv 0]
set root [file dirname [file dirname [file normalize [info script]]]]
set argv [list --board $tested_board]
set argc 2
set paths {}
set cpu_clock ""
set mem_clock ""
set mig_setup ""
close [file tempfile ip_dir]
file delete $ip_dir
file mkdir $ip_dir

rename unknown original_unknown
proc unknown {args} {
  foreach arg $args {
    foreach word $arg {
      if {[string match "/?*" $word]} { lappend ::paths $word }
    }
    set i [lsearch -exact $arg CONFIG.CLKOUT1_REQUESTED_OUT_FREQ]
    if {$i >= 0} { set ::cpu_clock [lindex $arg [expr {$i + 1}]] }
    set i [lsearch -exact $arg CONFIG.CLKOUT4_REQUESTED_OUT_FREQ]
    if {$i >= 0} { set ::mem_clock [lindex $arg [expr {$i + 1}]] }
    set i [lsearch -exact $arg CONFIG.XML_INPUT_FILE]
    if {$i >= 0} { set ::mig_setup [lindex $arg [expr {$i + 1}]] }
  }
  # IS_LOCKED: take the branch that imports the saved wrapper file
  if {[lrange $args 0 1] eq "get_property IS_LOCKED"} { return 1 }
  # TYPE: the script only fills in a block design of type hier
  if {[lrange $args 0 1] eq "get_property TYPE"} { return hier }
  if {[lrange $args 0 1] eq "get_property IP_DIR"} { return $::ip_dir }
  if {[lindex $args 0] eq "get_files"} { return "" }
  return stub
}

set failed 0
if {[catch {source $root/vivado_proj/riscv-ml.tcl} message]} {
  puts "FAIL: riscv-ml.tcl stopped: $message"
  set failed 1
}
set paths [lsort -unique $paths]
foreach path $paths {
  if {![file exists $path]} { puts "FAIL: missing $path"; set failed 1 }
}
if {[llength $paths] < 15} {
  puts "FAIL: only [llength $paths] paths seen, expected at least 15"
  set failed 1
}
if {$cpu_clock != 50} {
  puts "FAIL: CPU clock is '$cpu_clock' MHz, the boot ROM needs 50"
  set failed 1
}
set mig_text ""
if {$mig_setup ne "" && [file isfile $ip_dir/$mig_setup]} {
  set f [open $ip_dir/$mig_setup]
  set mig_text [read $f]
  close $f
}
if {![string match "*<SysResetPolarity>ACTIVE HIGH<*" $mig_text]} {
  puts "FAIL: the DDR3 controller has no setup file with an active high reset"
  set failed 1
}
set mig_part ""
set mig_clock 0
regexp {<TargetFPGA>([^<]*)<} $mig_text -> mig_part
regexp {<InputClkFreq>([^<]*)<} $mig_text -> mig_clock
set part [dict get $board part]
if {[string map {/ "" - ""} $mig_part] ne [string map {- ""} $part]} {
  puts "FAIL: the DDR3 setup is for '$mig_part', but the board has $part"
  set failed 1
}
if {abs($mig_clock - $mem_clock) > 0.01} {
  puts "FAIL: the DDR3 setup needs a $mig_clock MHz clock, but gets $mem_clock MHz"
  set failed 1
}
file delete -force $ip_dir
proc first_match {pattern file} {
  set f [open $file]
  set text [read $f]
  close $f
  regexp $pattern $text -> value
  return [expr {[info exists value] ? $value : "missing"}]
}
set repo [file dirname [file dirname [file normalize [info script]]]]
set clock_pin ""
foreach file [dict get $board constraints] {
  set pin [first_match {(?n)^set_property -dict \{PACKAGE_PIN (\w+)[^\n]*get_ports sys_clock\]} \
    $repo/vivado_proj/constraints/$file]
  if {$pin ne "missing"} { append clock_pin $pin }
}
set board_pin [dict get $clock_pins $tested_board]
if {$board_pin eq ""} {
  set board_pin [first_match {name ="clk"[^>]*loc="(\w+)"} \
    $repo/qmtech_board/board/Wukong/1.0/part0_pins.xml]
}
if {$clock_pin ne $board_pin} {
  puts "FAIL: sys_clock is on pin $clock_pin, but the $tested_board board clock is on $board_pin"
  set failed 1
}
if {!$failed} {
  puts "PASS $tested_board: [llength $paths] paths exist, CPU clock is 50 MHz, DDR3 reset is active high"
}
exit $failed
