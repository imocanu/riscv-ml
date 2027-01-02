# Checks vivado_proj/riscv-ml.tcl without Vivado:
#   tclsh tests/check_vivado_project.tcl
# Vivado commands are replaced by a stub that records their arguments. Then every
# file given to them must exist, the CPU clock must match the boot ROM, the
# board clock must be on the pin from the board file, and the
# DDR3 controller must get a setup with an active high reset.

set root [file dirname [file dirname [file normalize [info script]]]]
set argc 0
set argv {}
set paths {}
set cpu_clock ""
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
if {[llength $paths] < 20} {
  puts "FAIL: only [llength $paths] paths seen, expected at least 20"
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
file delete -force $ip_dir
proc first_match {pattern file} {
  set f [open $file]
  set text [read $f]
  close $f
  regexp $pattern $text -> value
  return [expr {[info exists value] ? $value : "missing"}]
}
set repo [file dirname [file dirname [file normalize [info script]]]]
set clock_pin [first_match {(?n)^set_property -dict \{PACKAGE_PIN (\w+)[^\n]*get_ports sys_clock\]} \
  $repo/vivado_proj/constraints/top.xdc]
set board_pin [first_match {name ="clk"[^>]*loc="(\w+)"} \
  $repo/qmtech_board/board/Wukong/1.0/part0_pins.xml]
if {$clock_pin ne $board_pin} {
  puts "FAIL: sys_clock is on pin $clock_pin, but the Wukong board clock is on $board_pin"
  set failed 1
}
if {!$failed} {
  puts "PASS: [llength $paths] paths exist, CPU clock is 50 MHz, DDR3 reset is active high"
}
exit $failed
