# gen_reports_synth.tcl - writes the post-synthesis reports into <repo>/reports/synth/
# Usage (Vivado Tcl console), after a successful "Run Synthesis":
#   source C:/Users/Aurele/rv32im-vonneumann-gcc/buttons/scripts/gen_reports_synth.tcl
#
# The script lives in <repo>/scripts/, so the repo root is its parent folder.

set repo [file normalize [file join [file dirname [info script]] ..]]
set rpt  $repo/reports/synth
file mkdir $rpt

# Always work on the synthesized design (close any other open design first)
catch {close_design}
open_run synth_1

# ---- traceability: what exactly was synthesized ----
set fh [open $rpt/run_info.txt w]
puts $fh "Tool   : Vivado [version -short]"
puts $fh "Date   : [clock format [clock seconds] -format {%Y-%m-%d %H:%M}]"
puts $fh "Part   : [get_property PART [current_project]]"
puts $fh "Top    : [get_property TOP [current_fileset]]"
if {![catch {exec git -C $repo rev-parse --short HEAD} h]} { puts $fh "Commit : $h" }
if {![catch {exec git -C $repo status --porcelain} s] && $s ne ""} {
    puts $fh "WARNING: uncommitted changes in the repository when this was generated"
}
close $fh

# ---- reports ----
report_utilization               -file $rpt/utilization_synth.rpt
report_utilization -hierarchical -file $rpt/utilization_synth_hier.rpt
report_timing_summary            -file $rpt/timing_synth.rpt
report_timing -max_paths 5       -file $rpt/worst_paths_synth.rpt
check_timing                     -file $rpt/check_timing_synth.rpt
report_clock_networks            -file $rpt/clock_networks_synth.rpt

# ---- synthesis log (the "Vivado Synthesis Report") ----
file copy -force [get_property DIRECTORY [get_runs synth_1]]/runme.log $rpt/synth_runme.log

puts "Synthesis reports written to $rpt"
foreach f [lsort [glob $rpt/*]] { puts "  $f" }
