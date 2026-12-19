# ============================================================
# Makefile — RV32I Pipelined Core (Verilator 5+)
# ============================================================
VERILATOR  = verilator
PYTHON     ?= python3
TOP_MODULE ?= tb_core
BUILD_DIR  = obj_dir
SIM_BIN    = $(BUILD_DIR)/V$(TOP_MODULE)

PROGRAM     ?= tb/programs/sample_hazards.s
PROGRAMS    ?= $(sort $(wildcard tb/programs/*.s))
MAX_CYCLES  ?= 1000
TRAP_VECTOR ?= 0x100

# List rv32i_pkg.sv first so all modules see shared types
RTL_SRCS = rtl/rv32i_pkg.sv \
           rtl/regfile.sv \
           rtl/alu.sv \
           rtl/imem.sv \
           rtl/dmem.sv \
           rtl/if_stage.sv \
           rtl/id_stage.sv \
           rtl/ex_stage.sv \
           rtl/mem_stage.sv \
           rtl/wb_stage.sv \
           rtl/hazard_unit.sv \
           rtl/branch_predictor.sv \
           rtl/cache.sv \
           rtl/tlb.sv \
           rtl/core_top.sv

TB_SRCS  = tb/tb_core.sv

# Verilator 5 flags
VFLAGS = --binary --timing --trace --assert --coverage -Wall \
         --timescale 1ns/1ps \
         -Wno-DECLFILENAME -Wno-UNUSEDSIGNAL -Wno-UNUSEDPARAM \
         --top-module $(TOP_MODULE) \
         --Mdir $(BUILD_DIR)

ifeq ($(STATIC),1)
VFLAGS += +define+STATIC_PRED
endif
.PHONY: all build test assemble coverage clean

all: test

build: $(SIM_BIN)

$(SIM_BIN): $(RTL_SRCS) $(TB_SRCS)
	$(VERILATOR) $(VFLAGS) $(RTL_SRCS) $(TB_SRCS)

test: build
	$(PYTHON) sw/run_test.py $(PROGRAM) --sim $(SIM_BIN) --max-cycles $(MAX_CYCLES) --trap-vector $(TRAP_VECTOR)

assemble:
	$(PYTHON) sw/asm.py $(PROGRAM)

coverage: build
	@rm -rf $(BUILD_DIR)/cov_runs coverage.dat coverage.info coverage_report
	@mkdir -p $(BUILD_DIR)/cov_runs
	@i=0; errs=0; \
	for prog in $(PROGRAMS); do \
		out=$$($(PYTHON) sw/run_test.py "$$prog" --sim $(SIM_BIN) --max-cycles $(MAX_CYCLES) --trap-vector $(TRAP_VECTOR) 2>&1) || { echo "$$out"; exit 1; }; \
		e=$$(printf '%s\n' "$$out" | grep -cE "ASSERT .* FAIL|%Error" || true); \
		errs=$$((errs + e)); \
		mv coverage.dat "$(BUILD_DIR)/cov_runs/cov_$$i.dat"; \
		i=$$((i + 1)); \
	done; \
	verilator_coverage --write coverage.dat $(BUILD_DIR)/cov_runs/cov_*.dat; \
	rm -rf $(BUILD_DIR)/cov_runs; \
	echo "All $$i/$$i tests PASSED | Assertion errors: $$errs"; \
	test "$$errs" -eq 0
	verilator_coverage --annotate coverage_report --annotate-min 1 --write-info coverage.info coverage.dat

clean:
	rm -rf $(BUILD_DIR) *.vcd retire_log.txt golden_log.txt coverage.dat coverage.info coverage_report
