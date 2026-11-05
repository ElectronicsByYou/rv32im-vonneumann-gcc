# ============================================================================
# Makefile of the mini_alu tutorial testbench
#
#   make                          run all tests on the correct RTL
#   make DESIGN=buggy             run all tests on the buggy RTL
#   make COCOTB_TEST_FILTER=xxx   run only the tests whose name matches xxx
#   make WAVES=1                  also record waveforms into dump.fst
#   make COV=1                    also measure code coverage into coverage.dat
#   make report                   full run with coverage, writes report_<design>.md
#   make clean                    delete everything generated
# ============================================================================

# ---- 1. Which simulator, which language -----------------------------------
SIM ?= verilator
TOPLEVEL_LANG ?= verilog

# ---- 2. Which RTL to test -------------------------------------------------
# DESIGN=good  -> ../rtl/mini_alu.sv        (default)
# DESIGN=buggy -> ../rtl/mini_alu_buggy.sv
DESIGN ?= good
ifeq ($(DESIGN),good)
RTL_FILE := $(PWD)/../rtl/mini_alu.sv
else ifeq ($(DESIGN),buggy)
RTL_FILE := $(PWD)/../rtl/mini_alu_buggy.sv
else
$(error DESIGN must be "good" or "buggy", not "$(DESIGN)")
endif

VERILOG_SOURCES += $(RTL_FILE)       # the RTL file(s) to compile
COCOTB_TOPLEVEL = mini_alu           # name of the SystemVerilog module under test
COCOTB_TEST_MODULES = test_mini_alu  # Python file holding the tests (without .py)

# ---- 3. Let the tests import the shared tools in tools/ -------------------
export PYTHONPATH := $(PWD)/tools:$(PYTHONPATH)

# ---- 4. Optional switches --------------------------------------------------
# Waveforms: Verilator writes every signal change into dump.fst
ifeq ($(WAVES),1)
EXTRA_ARGS += --trace --trace-fst --trace-structs
endif

# Code coverage: Verilator counts executed lines and toggled bits into coverage.dat
# (named COV, not COVERAGE: cocotb already uses COVERAGE for Python coverage)
ifeq ($(COV),1)
EXTRA_ARGS += --coverage
endif

# One build folder per configuration, so switching DESIGN, WAVES or COV
# never reuses a simulator compiled with other settings.
SIM_BUILD := sim_build/$(DESIGN)$(if $(filter 1,$(WAVES)),_waves)$(if $(filter 1,$(COV)),_cov)

# ---- 5. cocotb does the rest (compile, run, results.xml) ------------------
include $(shell cocotb-config --makefiles)/Makefile.sim

# ---- 6. Extra targets -------------------------------------------------------
# Full run with code coverage, then the report. The "-" keeps going even if
# tests fail, so a report is still written; make_report.py then returns an
# error code itself if anything failed.
report:
	rm -f coverage.dat funcov.json
	-$(MAKE) sim COV=1
	python3 tools/make_report.py --name $(COCOTB_TOPLEVEL) \
	    --source $(notdir $(RTL_FILE)) --out report_$(DESIGN).md

# Annotated HTML view of the RTL source (after make COV=1 or make report)
coverage-html:
	verilator_coverage --write-info coverage.info coverage.dat
	genhtml coverage.info --output-directory coverage_html

clean::
	rm -rf sim_build results.xml funcov.json coverage.dat coverage.info \
	       coverage_html dump.fst dump.vcd __pycache__ tools/__pycache__

.PHONY: report coverage-html
