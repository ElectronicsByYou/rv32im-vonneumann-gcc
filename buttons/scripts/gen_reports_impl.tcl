# ============================================================================
# gen_reports_impl.tcl - write the implementation reports to reports/impl/
#
# Usage (Vivado Tcl console, after Run Implementation has finished):
#   source C:/Users/Aurele/rv32im-vonneumann-gcc/buttons/scripts/gen_reports_impl.tcl
#
# Paths are built from the location of this script (scripts/..), so the files
# always land in <repo>/reports/impl whatever the current directory is.
# ============================================================================
set repo [file normalize [file join [file dirname [info script]] ..]]
set rpt  $repo/reports/impl
file mkdir $rpt

# The implementation run must be finished, otherwise the reports are meaningless
set run [get_runs impl_1]
if {[get_property PROGRESS $run] ne "100%"} {
    error "impl_1 is not complete (status: [get_property STATUS $run]). Run Implementation first."
}

catch {close_design}
open_run impl_1

# ---- traceability: which tool, which part, which commit -------------------
set fh [open $rpt/run_info.txt w]
puts $fh "Tool   : Vivado [version -short]"
puts $fh "Date   : [clock format [clock seconds] -format {%Y-%m-%d %H:%M}]"
puts $fh "Part   : [get_property PART [current_project]]"
puts $fh "Top    : [get_property TOP [current_fileset]]"
if {[catch {exec git -C $repo rev-parse --short HEAD} hash]} { set hash "unknown" }
puts $fh "Commit : $hash"
# only RTL / constraints / testbench changes make the reports stale
if {![catch {exec git -C $repo status --porcelain -- rtl xdc} dirty] && $dirty ne ""} {
    puts $fh "WARNING: uncommitted changes in rtl/ or xdc/ when this was generated:"
    puts $fh $dirty
}
close $fh

# ---- timing ---------------------------------------------------------------
report_timing_summary -max_paths 10 -file $rpt/timing_impl.rpt
report_timing -max_paths 5           -file $rpt/worst_paths_impl.rpt
report_clock_networks                -file $rpt/clock_networks_impl.rpt
report_clock_utilization             -file $rpt/clock_utilization_impl.rpt
check_timing                         -file $rpt/check_timing_impl.rpt

# ---- resources ------------------------------------------------------------
report_utilization                   -file $rpt/utilization_impl.rpt
report_utilization -hierarchical     -file $rpt/utilization_impl_hier.rpt
report_io                            -file $rpt/io_impl.rpt

# ---- safety checks --------------------------------------------------------
report_cdc                           -file $rpt/cdc_impl.rpt
report_drc                           -file $rpt/drc_impl.rpt
report_methodology                   -file $rpt/methodology_impl.rpt
report_route_status                  -file $rpt/route_status_impl.rpt

# ---- power ----------------------------------------------------------------
report_power                         -file $rpt/power_impl.rpt

# ---- implementation log ---------------------------------------------------
file copy -force [get_property DIRECTORY $run]/runme.log $rpt/impl_runme.log

puts "Implementation reports written to $rpt"
