#!/usr/bin/env bash
# Runs every self-checking testbench with Icarus Verilog and reports PASS / FAIL.
#
#   tools/run_tests.sh            run everything
#   tools/run_tests.sh tb_alu     run only the testbenches whose name contains "tb_alu"
#
# A testbench passes when it exits normally, prints at least one line containing
# "PASS" and no line containing "FAIL" or "TIMEOUT". Logs go to build/sim/<name>.log.
# These are Icarus results; the reference results of the project are the Vivado xsim ones.
set -u
cd "$(dirname "$0")/.."
FILTER="${1:-}"
OUT=build/sim
mkdir -p "$OUT"

RTL=$(ls rtl/*.sv | grep -v '/top\.sv$' || true)    # top.sv is only compiled for tb_top
ALL_RTL=$(ls rtl/*.sv)
fail=0; total=0; skipped=0; summary=""

# run <log name> <testbench> "<files to compile>" "<iverilog extra args>" "<vvp args>"
run() {
    local name="$1" tb="$2" files="$3" iargs="$4" vargs="$5"
    [[ -n "$FILTER" && "$name" != *"$FILTER"* ]] && return
    # Incremental repository: skip testbenches that have not been added yet.
    if [[ ! -f "tb/$tb.sv" ]]; then skipped=$((skipped + 1)); return; fi
    total=$((total + 1))
    local vvp="$OUT/$name.vvp" log="$OUT/$name.log" status="PASS"
    if ! iverilog -g2012 -s "$tb" $iargs -o "$vvp" $files "tb/$tb.sv" > "$log" 2>&1; then
        status="FAIL (compile error)"
    else
        timeout 600 vvp "$vvp" $vargs >> "$log" 2>&1 || status="FAIL (simulator exit code)"
        grep -q 'PASS' "$log"                       || status="FAIL (no PASS line)"
        grep -qE 'FAIL|TIMEOUT' "$log"              && status="FAIL (see log)"
    fi
    local ok; ok=$(grep -c '\[ OK \]' "$log")
    printf '%-34s %-22s %4s [ OK ] lines\n' "$name" "$status" "$ok"
    summary+="| \`$name\` | ${status%% *} | $ok |"$'\n'
    [[ "$status" == PASS ]] || fail=1
}

# ---- module testbenches ------------------------------------------------------
for t in tb_alu tb_pc tb_ram tb_register_file tb_sign_extender tb_load_extender tb_store_merger \
         tb_uart_tx tb_control_unit tb_csr_file tb_mmio_decoder tb_buttons tb_debounce \
         tb_edge_detect tb_synchronizer tb_vga_timing tb_vga_matrix; do
    run "$t" "$t" "$RTL" "" ""
done
run tb_vga_buttons_test_top tb_vga_buttons_test_top "$RTL legacy/vga_buttons_test_top.sv" "" ""

# ---- interrupts (program images in progs/) ------------------------------------
for m in ext nested timer masked; do
    run "tb_cpu_irq_$m" tb_cpu_irq "$RTL" "" "+MODE=$m +PROG=progs/irq_$m.hex"
done

# ---- whole system: top level with UART receiver and buttons -----------------------
run tb_top_hello tb_top "$ALL_RTL" "" "+MODE=hello +PROG=progs/tty_hello_test.hex +EXPECT_FILE=progs/expect_hello.txt"
run tb_top_multi tb_top "$ALL_RTL" "" "+MODE=hello +PROG=progs/tty_multi_test.hex +EXPECT_FILE=progs/expect_multi.txt"
run tb_top_button tb_top "$ALL_RTL" "" "+MODE=button +PROG=progs/irq_ext.hex"

# ---- Tetris (button scenario: timer off; timer scenario: fast timer) ---------------
run tb_tetris_buttons tb_tetris "$RTL" "-P tb_tetris.TBIT=30" "+MODE=buttons +PROG=progs/tetris.hex"
run tb_tetris_timer   tb_tetris "$RTL" "-P tb_tetris.TBIT=14" "+MODE=timer +PROG=progs/tetris.hex"

echo
[[ $skipped -gt 0 ]] && echo "($skipped testbench(es) not in the repository yet, skipped)"
if [[ $total -eq 0 ]]; then echo "no testbench matches '$FILTER'"; exit 1; fi
if [[ $fail -eq 0 ]]; then echo "ALL $total TESTBENCHES PASS"; else echo "SOME TESTBENCHES FAILED"; fi

if [[ -n "${GITHUB_STEP_SUMMARY:-}" ]]; then
    { echo "## Simulation results (Icarus Verilog)"; echo
      echo "| Testbench | Result | [ OK ] lines |"; echo "|---|---|---|"; printf '%s' "$summary"; } >> "$GITHUB_STEP_SUMMARY"
fi
exit $fail
