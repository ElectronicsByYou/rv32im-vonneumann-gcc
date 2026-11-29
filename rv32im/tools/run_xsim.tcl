# ============================================================================
# run_xsim.tcl - run a testbench from the Vivado Tcl console and save its log
#
# In Vivado (project open, all rtl/*.sv as design sources, tb/*.sv as simulation
# sources), in the Tcl console:
#
#   source C:/path/to/repo/tools/run_xsim.tcl
#   run_tb tb_alu
#   run_tb tb_cpu_irq_ext tb_cpu_irq "-testplusarg MODE=ext -testplusarg PROG=[repo_path progs/irq_ext.hex]"
#   run_tb tb_tetris_buttons tb_tetris "-testplusarg MODE=buttons -testplusarg PROG=[repo_path progs/tetris.hex]" "TBIT=30"
#
# run_tb <log name> ?<testbench module>? ?<xsim plusargs>? ?<generics>?
#   - <log name> : file name of the log, docs/sim_results/<log name>.log
#   - <testbench module> : defaults to <log name>
# The log starts with a header (tool, version, date) followed by the simulator
# output, unchanged. The script prints the number of [ OK ] and [FAIL] lines.
#
# NOTE: written from the Vivado Tcl documentation, not run on a Vivado install
# at the time of writing: check it on tb_alu first.
# ============================================================================

set ::repo_root [file normalize [file join [file dirname [info script]] ..]]

proc repo_path {rel} {
    return [file join $::repo_root $rel]
}

proc count_lines {text pattern} {
    set n 0
    foreach line [split $text "\n"] {
        if {[string first $pattern $line] >= 0} { incr n }
    }
    return $n
}

proc run_tb {name {top ""} {plusargs ""} {generics ""}} {
    if {$top eq ""} { set top $name }
    set fs [get_filesets sim_1]

    set_property top $top $fs
    set_property -name {xsim.simulate.runtime} -value {all} -objects $fs
    set_property -name {xsim.simulate.xsim.more_options} -value $plusargs -objects $fs
    set_property generic $generics $fs
    update_compile_order -fileset sim_1

    puts "=== run_tb: $name (top=$top) ==="
    launch_simulation
    catch { close_sim }

    set proj_dir  [get_property DIRECTORY [current_project]]
    set proj_name [get_property NAME [current_project]]
    set src "$proj_dir/$proj_name.sim/sim_1/behav/xsim/simulate.log"
    if {![file exists $src]} {
        puts "ERROR: $src not found. Copy the Tcl console output into the log by hand."
        return
    }

    set fh [open $src r]
    set body [read $fh]
    close $fh

    set outdir [repo_path docs/sim_results]
    file mkdir $outdir
    set dst "$outdir/$name.log"
    set out [open $dst w]
    puts $out "# Vivado xsim [version -short], [clock format [clock seconds] -format {%Y-%m-%d %H:%M}]"
    puts $out "# testbench: $top   plusargs: $plusargs   generics: $generics"
    puts -nonewline $out $body
    close $out

    puts "log written: $dst"
    puts "  \[ OK \] lines: [count_lines $body {[ OK ]}]    \[FAIL\] lines: [count_lines $body {[FAIL]}]"
}
