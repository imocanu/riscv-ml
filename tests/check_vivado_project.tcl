# Checks vivado_proj/riscv-ml.tcl without Vivado:
#   tclsh tests/check_vivado_project.tcl
# Vivado commands are replaced by a stub that records their arguments. Then every
# file given to them must exist, and the CPU clock must match the boot ROM.

set root [file dirname [file dirname [file normalize [info script]]]]
set argc 0
set argv {}
set paths {}
set cpu_clock ""

rename unknown original_unknown
proc unknown {args} {
  foreach arg $args {
    foreach word $arg {
      if {[string match "/?*" $word]} { lappend ::paths $word }
    }
    set i [lsearch -exact $arg CONFIG.CLKOUT1_REQUESTED_OUT_FREQ]
    if {$i >= 0} { set ::cpu_clock [lindex $arg [expr {$i + 1}]] }
  }
  # IS_LOCKED: take the branch that imports the saved wrapper file
  if {[lrange $args 0 1] eq "get_property IS_LOCKED"} { return 1 }
  # TYPE: the script only fills in a block design of type hier
  if {[lrange $args 0 1] eq "get_property TYPE"} { return hier }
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
if {!$failed} { puts "PASS: [llength $paths] paths exist, CPU clock is 50 MHz" }
exit $failed
