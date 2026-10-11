SIM ?= verilator
TOPLEVEL_LANG ?= verilog

VERILOG_SOURCES += $(PWD)/../../rtl/alu.sv
COCOTB_TOPLEVEL = alu
COCOTB_TEST_MODULES = test_alu

# rend tb/common/ (outils partages) importable depuis les tests
export PYTHONPATH := $(PWD)/../common:$(PYTHONPATH)

# make WAVES=1     -> enregistre les chronogrammes dans dump.fst
ifeq ($(WAVES),1)
EXTRA_ARGS += --trace --trace-fst --trace-structs
endif

# make COV=1       -> mesure la couverture de code dans coverage.dat
ifeq ($(COV),1)
EXTRA_ARGS += --coverage
endif

include $(shell cocotb-config --makefiles)/Makefile.sim

# make coverage-report -> code source annote, en HTML, dans coverage_html/
coverage-report:
	verilator_coverage --write-info coverage.info coverage.dat
	genhtml coverage.info --output-directory coverage_html

# make report -> relance tout avec la couverture et ecrit report.md
# (le "-" laisse le rapport se generer meme si des tests echouent)
report:
	$(MAKE) clean
	-$(MAKE) sim COV=1
	python3 ../common/make_report.py --name $(COCOTB_TOPLEVEL) --out report.md

.PHONY: coverage-report report