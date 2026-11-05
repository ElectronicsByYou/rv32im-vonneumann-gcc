# ============================================================================
# gen_reports.tcl - dumps the Vivado reports of an implemented design to reports/
#
# Usage (Vivado Tcl console, project open, implementation finished):
#     open_run impl_1
#     source <path>/scripts/gen_reports.tcl
#
# Every report is wrapped in "safe": if one command is not available in your Vivado
# version, the script prints a warning and continues with the next one.
# ============================================================================
set root [file normalize [file join [file dirname [info script]] ..]]
set out  [file join $root reports]
file mkdir $out
file mkdir [file join $root build]

proc safe {label script} {
    if {[catch {uplevel #0 $script} msg]} {
        puts "WARNING: $label FAILED -> $msg"
    } else {
        puts "OK: $label"
    }
}

# ---- context: what exactly was reported (reproducibility) ----
safe run_info {
    set fh [open $out/run_info.txt w]
    puts $fh "date    : [clock format [clock seconds] -format {%Y-%m-%d %H:%M:%S}]"
    puts $fh "vivado  : [version -short]"
    puts $fh "part    : [get_property PART [current_project]]"
    puts $fh "top     : [get_property TOP [current_fileset]]"
    puts $fh "run     : [get_property NAME [current_run]]"
    close $fh
}

# ---- timing ----
safe timing_summary { report_timing_summary -delay_type min_max -max_paths 10 -report_unconstrained -file $out/timing_summary.rpt }
safe worst_paths    { report_timing -sort_by slack -max_paths 5 -path_type full_clock_expanded -file $out/worst_paths.rpt }
safe check_timing   { check_timing -verbose -file $out/check_timing.rpt }

# ---- resources, clocks, fan-out ----
safe utilization    { report_utilization -file $out/utilization.rpt }
safe clock_networks { report_clock_networks -file $out/clock_networks.rpt }
safe clock_interaction { report_clock_interaction -file $out/clock_interaction.rpt }
safe fanout         { report_high_fanout_nets -max_nets 10 -file $out/fanout.rpt }

# ---- asynchronous signals, rules, I/O, power ----
safe cdc            { report_cdc -details -file $out/cdc.rpt }
safe methodology    { report_methodology -file $out/methodology.rpt }
safe drc            { report_drc -file $out/drc.rpt }
safe io             { report_io -file $out/io.rpt }
safe power          { report_power -file $out/power.rpt }

# ---- checkpoint (binary, NOT committed: see .gitignore) ----
safe checkpoint     { write_checkpoint -force [file join $root build impl_checkpoint.dcp] }

puts "Done. Reports are in: $out"
