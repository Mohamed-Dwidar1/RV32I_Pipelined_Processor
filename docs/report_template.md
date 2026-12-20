# RV32I Pipelined Processor — Final Project Report

---

## Cover Page

* **Course:** [EECG341] Advanced Processor Architecture (Cairo University — Faculty of Engineering - EECE Department)
* **Project:** 5-Stage Pipelined RV32I Processor 
* **Group Name:** `[Insert Group Name]`
* **Demo Video Link:** `[Insert Google Drive / Unlisted YouTube Link — Ensure View Access Is Enabled]`

### Group Members & Contributions

| # | Full Name | Student ID | Primary Contribution(s) |
| :---: | :--- | :--- | :--- |
| 1 | Mohamed Hany Ramadan  | 91240693 | Phase 1 & Phase 0 |
| 2 | Yahya Mohamed Ibrahim | 91240855 | Phase 1 & Phase 0 |
| 3 | Yassin Ali Mohamed    | 91240852 | Phase 2 (Branches) |
| 4 | Michael Hossam Fayek  | 91240612 | Phase 2 (Exception) & Bonus  |
| 5 | Pola Ayman Fly        | 91240219 | Phase 3 |
| 6 | Ramez Reda Lotfy      | 91240286 | Phase 3 |

---

## 0. Phase 0: Baseline Hazard-Free Datapath Verification

### 0.1 Test Program Design (`tb/programs/phase0_basic.s`)
The baseline program `tb/programs/phase0_basic.s` verifies the fundamental RV32I datapath across all five pipeline stages (`IF → ID → EX → MEM → WB`) without relying on forwarding or stalling logic:
* **Instructions Covered:** Includes immediate arithmetic (`addi`), register-register ALU operations (`add`, `sub`, `or`), upper-immediate loading (`lui`), data memory store/load (`sw`, `lw`), and clean termination (`ebreak`).
* **Hazard-Free Spacing:** Independent `nop` instructions (`addi x0, x0, 0`) are explicitly inserted between dependent producer-consumer pairs so that every writeback completes and settles in the register file before the subsequent instruction reads the operand in `ID`. No branches, jumps, or misaligned accesses are used, guaranteeing zero control hazards and zero exceptions.

### 0.2 Verification Results & Waveforms
Running `make test PROGRAM=tb/programs/phase0_basic.s` passed against `sw/golden_model.py` (30 assembled instructions, 8 architectural retirements, `ebreak` retired at `PC = 0x0000_0074` after 33 cycles) with zero Verilator `-Wall` warnings.

**Phase 0 Verification Waveforms (captured directly in GTKWave from Verilator `dump.vcd`):**

*Arithmetic execution and register writebacks (`x1 = 0x5`, `x2 = 0xA`, `x3 = 0xF`, `x4 = 0xA`, `x5 = 0x5`, `x6 = 0x1000`) progressing cleanly through the pipeline with `wb_rd_we = 1`:*

![Phase 0 Basic Datapath Waveform - Part 1](waveforms/p0_wave_part1.png)
![Phase 0 Basic Datapath Waveform - Part 2](waveforms/p0_wave_part2.png)

### 0.3 Explicit AI Usage (Phase 0)
* **Tool(s) Used:** Gemini.
* **Prompts / Questions Asked:**
  * "How do I verify the baseline Phase 0 signals in GTKWave and capture clean waveforms for the report?"
* **AI Output Summary:**
  * Provided the Verilator/GTKWave inspection workflow (`tb_core -> dut`), identifying the key datapath signals (`clk`, `if_pc`, `if_instr`, `ex_alu_result`, `wb_rd_addr`, `wb_rd_data`, `wb_rd_we`) and time windows to capture.
* **Verification & Corrections:**
  * Ran `make test PROGRAM=tb/programs/phase0_basic.s` on Ubuntu/WSL, cross-checked every retired register value against `golden_model.py` (`8 retirements`), and visually verified the `dump.vcd` waveform timestamps before selecting the active execution windows.

---

## 1. Phase 1: Pipeline Hazards, Forwarding & Load-Use Stalling

### 1.1 Design Summary
Phase 1 resolves data hazards inside `rtl/hazard_unit.sv` and eliminates false stalls inside `rtl/id_stage.sv`:
* **Data Forwarding Priority (`EX/MEM` vs. `MEM/WB`):**
  * `fwd_a_sel` and `fwd_b_sel` drive the ALU operand multiplexers in `ex_stage_inst` directly from `exmem_fwd_data` (supporting both ALU results and `PC+4` for `JAL`/`JALR`) or `memwb_wb_data_q`.
  * When both `EX/MEM` and `MEM/WB` hold valid writes to the same destination register matching `idex_rs1_addr_q` or `idex_rs2_addr_q`, the unit strictly prioritizes **`EX/MEM` (`2'b01`)** over **`MEM/WB` (`2'b10`)** so the instruction in `EX` always receives the most recent architectural value.
* **`x0` Protection & Valid-Bit Gating:**
  * Forwarding and stalling checks explicitly exclude register `x0` (`rd != 5'd0` and `rs != 5'd0`) to keep `x0` hardwired to zero.
  * Pipeline valid bits (`idex_valid_q`, `exmem_valid_q`, `memwb_valid_q`) are wired into `hazard_unit_inst` so squashed bubbles never trigger spurious forwarding or stalls.
* **Load-Use Stall & Bubble Insertion:**
  * When an instruction in `EX` is a valid load (`lw`/`lh`/`lb`/`lhu`/`lbu`) targeting a non-zero register needed by the instruction in `ID`, `hazard_unit` asserts `stall_if = 1`, `stall_id = 1`, and `bubble_ex = 1` for exactly 1 cycle. This freezes `if_pc` and `IF/ID`, injects a `NOP` bubble into `ID/EX`, and allows the loaded value to forward from `MEM/WB` on the following cycle.
* **False-Stall Prevention (`rtl/id_stage.sv`):**
  * Unused source register address fields are forced to `5'd0` for instruction formats that do not read `rs1`/`rs2` (e.g., `I-type` ALU immediates, `LUI`, `AUIPC`, `JAL`), preventing unnecessary load-use stalls on immediate fields that happen to match an active load destination register.

### 1.2 Verification Testbenches & Test Cases

| Test File (`.s`) | Target Hazard / Scenario | Expected Result | Status (PASS/FAIL) |
| :--- | :--- | :--- | :---: |
| `tb/programs/phase1_forwarding.s` | Back-to-back RAW (`EX/MEM` & `MEM/WB` forwarding) | `fwd_a_sel = 10`, `fwd_b_sel = 01`, no stall; 4 retirements, matches `golden_model.py` | PASS |
| `tb/programs/phase1_memwb.s` | Isolated `MEM/WB` forwarding (`2`-instruction distance) | `fwd_a_sel = 10`, `ex_alu_result = 0x19`; 3 retirements, matches `golden_model.py` | PASS |
| `tb/programs/phase1_load_use.s` | Load followed immediately by dependent ALU op | 1-cycle stall (`stall_if = stall_id = bubble_ex = 1`), `if_pc` frozen at `0x10`; 5 retirements, matches `golden_model.py` | PASS |
| `tb/programs/phase1_false_stall.s` | Non-`rs` fields matching an in-flight load `rd` | `stall_if = stall_id = bubble_ex = 0` throughout; 6 retirements, matches `golden_model.py` | PASS |
| `tb/programs/phase1_x0.s` | RAW dependency involving `x0` | `fwd_a_sel = 00`, no stall or false forward on `x0`; 2 retirements, matches `golden_model.py` | PASS |
| `tb/programs/phase1_priority.s` | Double hazard (`EX/MEM` and `MEM/WB` match same `rs1`) | Priority selects `EX/MEM` (`fwd_a_sel = 01`) over `MEM/WB` (`10`); 3 retirements, matches `golden_model.py` | PASS |

**Phase 1 Verification Waveforms (captured directly in GTKWave from Verilator `dump.vcd`):**

*EX/MEM and MEM/WB forwarding (`phase1_forwarding.s`): at `50 ns`, `fwd_a_sel = 10` and `fwd_b_sel = 01` forward operands directly into `EX`, producing `ex_alu_result = 0x0F` with zero stall cycles:*

![Phase 1 Forwarding Waveform](waveforms/p1_forwarding_wave.png)

*MEM/WB forwarding (`phase1_memwb.s`): `fwd_a_sel = 10` forwards `0x19` cleanly from `MEM/WB` to `EX`:*

![Phase 1 MEM/WB Forwarding Waveform](waveforms/p1_memwb_wave.png)

*Load-use stall and bubble insertion (`phase1_load_use.s`): at `55 ns`, `stall_if`, `stall_id`, and `bubble_ex` assert for exactly 1 cycle while `if_pc` holds steady at `0x10`, followed by forwarding and writeback of `0x2A` to `x2`:*

![Phase 1 Load-Use Stall Waveform](waveforms/p1_load_use_wave.png)

*False-stall prevention (`phase1_false_stall.s`): `stall_if`, `stall_id`, and `bubble_ex` remain `0` throughout execution:*

![Phase 1 False-Stall Prevention Waveform](waveforms/p1_false_stall_wave.png)

*`x0` protection (`phase1_x0.s`): `fwd_a_sel` remains `00` when referencing `x0`, while `fwd_b_sel = 10` forwards `x1 = 0x05` normally:*

![Phase 1 x0 Protection Waveform](waveforms/p1_x0_wave.png)

*Forwarding priority (`phase1_priority.s`): at `45–55 ns`, `fwd_a_sel` selects `01` (`EX/MEM`, newest) over `10` (`MEM/WB`, older):*

![Phase 1 Forwarding Priority Waveform](waveforms/p1_priority_wave.png)

### 1.3 Explicit AI Usage (Phase 1)
* **Tool(s) Used:** Gemini.
* **Prompts / Questions Asked:**
  * "Confirm the required Phase 1 connections (`fwd_a_sel`/`fwd_b_sel`, `stall_if`/`stall_id`/`bubble_ex`, and valid bits) in `core_top.sv` and how to verify each one."
  * "Walk through running all `phase1_*.s` tests in Ubuntu/WSL and capturing the key GTKWave waveforms for each hazard case."
* **AI Output Summary:**
  * Verified the wiring of `hazard_unit_inst` in `core_top.sv`, mapped each connection to its corresponding directed assembly test (`phase1_forwarding.s`, `phase1_memwb.s`, `phase1_load_use.s`, `phase1_false_stall.s`, `phase1_x0.s`, `phase1_priority.s`), and guided GTKWave signal selection and timestamp inspection.
* **Verification & Corrections:**
  * Executed all 6 directed tests plus `phase0_basic.s` on Ubuntu/WSL using Verilator (`make test`), confirming `PASS` against `sw/golden_model.py` with zero `-Wall` warnings.
  * Manually inspected every waveform screenshot in GTKWave to confirm `fwd_a_sel`/`fwd_b_sel` encoding, 1-cycle `stall_if`/`stall_id`/`bubble_ex` assertion on `load-use`, zero false stalls, `x0` isolation, and `EX/MEM` priority.
---

## 2. Phase 2: Exceptions & Branch Prediction

### 2.1 Design Summary
* **RV32I Branches (`rtl/id_stage.sv`, `rtl/ex_stage.sv`):**
  * `id_stage.sv` decodes opcode `7'b1100011` (`BEQ`, `BNE`, `BLT`, `BGE`, `BLTU`, `BGEU`) using the B-type immediate (`imm_b`), setting `ctrl.is_branch = 1'b1` and `ctrl.branch_funct3 = funct3`, while flagging invalid branch encodings (`funct3 == 3'b010` or `3'b011`) with `ctrl.illegal = 1'b1`.
  * `ex_stage.sv` evaluates all six signed/unsigned branch comparisons directly on the forwarded operands (`rs1_fwd`, `rs2_fwd`), and computes branch/`JAL` targets as `pc + imm` (while `JALR` uses `(rs1_fwd + imm) & ~1`).
* **Exceptions (`rtl/core_top.sv`):**
  * All five RV32I synchronous exceptions modeled by `sw/golden_model.py` are committed precisely at a single pipeline point—the **MEM stage** (`EX/MEM` register)—using parameterized `TRAP_VECTOR = 32'h0000_0100`:
    * **Instruction address misaligned (`mcause = 0`):** Detected in `IF` when `if_pc[1:0] != 2'b00`. `pred_taken` and `redirect_ex` are gated off and `ifid_instr_q` is forced to `NOP` (preventing execution of the aliased word at `pc & ~3`) while carrying the misaligned PC down to `MEM`, where `instr_misaligned_mem` triggers the trap after any preceding `JAL`/`JALR` retires its link register.
    * **Illegal instruction (`mcause = 2`):** Flagged in `id_stage.sv` (`ctrl.illegal`) for unknown opcodes, invalid R-type `{funct7, funct3}`, invalid load/store/branch `funct3`, or invalid `SYSTEM` encodings, and committed via `illegal_mem`.
    * **Load / Store address misaligned (`mcause = 4` / `mcause = 6`):** Checked in `MEM` on `exmem_alu_result_q` (`addr[0] != 0` for halfword `mem_size == 2'b01`; `addr[1:0] != 0` for word `mem_size == 2'b10`; byte accesses always aligned).
    * **`ECALL` (`mcause = 11`):** Decoded in `id_stage.sv` (`instr == 32'h0000_0073`, `ctrl.is_ecall = 1'b1`) and committed via `ecall_mem`.
  * **Precise Flush & Side-Effect Suppression:** When `trap_mem` asserts, `mepc_q` captures `exmem_pc = exmem_pc4_q - 4` and `mcause_q` captures the highest-priority cause (`0 > 2 > 4 > 6 > 11`). `mem_stage_inst.valid` is gated with `!trap_mem` (suppressing `dmem.we` on misaligned stores), `hazard_unit_inst.exmem_reg_write` is gated with `!trap_mem` (no forwarding from faulting loads), and `branch_predictor_inst.update_en` plus branch counters are gated with `!trap_mem && !mem_stall`. Simultaneously, the faulting slot entering `MEM/WB` and all younger slots (`IF/ID`, `ID/EX`, `EX/MEM`) are squashed to bubbles, `pc_redirect` prioritizes `TRAP_VECTOR` over `redirect_ex` and stalls, and any older instruction already in `MEM/WB` retires cleanly.
* **Branch Predictor (`rtl/branch_predictor.sv`, `rtl/if_stage.sv`, `rtl/core_top.sv`):**
  * **Organization:** 64-entry direct-mapped combined BHT + tagged BTB (`ENTRIES = 64`), indexed by `PC[7:2]` (`IDX = 6`) with full upper tag `PC[31:8]` (`TAG = 24`) to prevent false aliasing with non-branch instructions. Each entry stores `valid_q`, `tag_q`, 32-bit `target_q`, and a 2-bit saturating counter `count_q` (reset to `2'b01`, weakly not-taken; MSB `count_q[1]` predicts taken for `2'b10`/`2'b11`).
  * **Prediction & Update:** In `IF`, a valid tag match with `count_q[1] == 1` drives `pred_taken = 1` and redirects `if_stage` to `pred_target` with 0-cycle penalty. In `EX`, valid un-trapped, un-stalled conditional branches (`branch_in_ex && !trap_mem && !mem_stall`) update the table: a miss allocates the entry (`2'b10` if taken, `2'b01` if not taken), while a hit saturates `+1` on taken or `-1` on not-taken. Compiling with `STATIC=1` (`+define+STATIC_PRED`) forces `pred_taken = 1'b0` for direct static vs. dynamic comparison.
  * **Misprediction Recovery:** `pred_taken` and `pred_target` travel through `IF/ID` and `ID/EX` (cleared on flush/bubble). In `EX`, `actual_next_pc` is compared against `predicted_next_pc`; any mismatch asserts `redirect_ex`, flushing `IF/ID` and `ID/EX` (2-cycle penalty) and redirecting `IF` to `actual_next_pc` (target on false not-taken, or `idex_pc_q + 4` on false taken).

### 2.2 Verification Testbenches, Test Cases & CPI Comparison
| Test File (`.s`) | Target Scenario (Branch / Exception / Shadow) | Expected Behavior | Status (PASS/FAIL) |
| :--- | :--- | :--- | :---: |
| `tb/programs/sample_branch.s` | Loop branch (`BNE`) | `mem[4] == 15`, 14 retirements, matches `golden_model.py` | PASS |
| `tb/programs/loop.s` | 10-iteration tight `BNE` loop | `x1 == 10`, 12 retirements; Dynamic cuts mispredicts `9 → 2` | PASS |
| `tb/programs/my_branch.s` | Basic taken `BEQ` | Skips `x3 = 99`, writes `x4 = 7`, matches `golden_model.py` | PASS |
| `tb/programs/phase2_branch_nops.s` | All 6 RV32I branches (taken & not-taken) + 5-iter `BNE` loop | All branch ops verified; `mem[8] == 5`; matches `golden_model.py` | PASS |
| `tb/programs/phase2_ecall.s` | `ECALL` (`mcause = 11`) + younger `addi`/`sw`/`ebreak` flush | Older `x3 = 30` retires; younger slots flushed; handler sets `mem[0] = 1` | PASS |
| `tb/programs/phase2_illegal.s` | Unknown opcode (`0xffffffff`) + invalid branch `funct3=010` (`mcause = 2`) | Both traps redirect to `0x100` (`traps = 2`); no wrong-path writes | PASS |
| `tb/programs/phase2_misaligned.s` | Aligned `sw`/`sb`/`sh`/`lbu`/`lhu` + misaligned `lw`/`lh` (`4`) & `sw`/`sh` (`6`) | 4 traps taken; `dmem.we` suppressed on `sw`/`sh`; `mem[4]` & `mem[8]` intact | PASS |
| `tb/programs/phase2_instr_misaligned.s` | `JALR` to misaligned target `0x22` (`mcause = 0`) | `JALR` link `x5 = 0x14` retires; word at `0x20` not executed; traps to `0x100` | PASS |
| `tb/programs/phase2_branch_shadow.s` | Shadow illegal/`ECALL`/misaligned `sw`/speculative `lw` + MEM-trap vs. EX-branch | 0 shadow traps; MEM `ECALL` overrides EX `BEQ` (`traps = 1`, `branches = 4`) | PASS |
| `tb/programs/trap_ecall.s`, `trap_illegal.s`, `trap_load.s`, `trap_store.s` | Single-trap redirect smoke tests (`ebreak` at `0x100`) | Each traps with matching `cause` (`11, 2, 4, 6`) and no wrong-path writes | PASS |

**Static (Always Not-Taken) vs. Dynamic (2-Bit Predictor) Comparison:**

| Benchmark | Predictor Type | Total Cycles | Retired Instrs | CPI | Misprediction Rate (%) |
| :--- | :--- | :---: | :---: | :---: | :---: |
| `tb/programs/loop.s` *(10-iter loop, 0 mem ops)* | Static Not-Taken (`STATIC=1`) | 45 | 23 | 1.957 | 90.00% (9 / 10) |
| `tb/programs/loop.s` *(10-iter loop, 0 mem ops)* | Dynamic 2-Bit + BTB | 31 | 23 | 1.348 | 20.00% (2 / 10) |
| `tb/programs/sample_branch.s` *(5-iter loop + 1 `sw`)* | Static Not-Taken (`STATIC=1`) | 51 | 20 | 2.550 | 80.00% (4 / 5) |
| `tb/programs/sample_branch.s` *(5-iter loop + 1 `sw`)* | Dynamic 2-Bit + BTB | 47 | 20 | 2.350 | 40.00% (2 / 5) |
| `tb/programs/phase2_branch_nops.s` *(all 6 branches + 5-iter loop)* | Static Not-Taken (`STATIC=1`) | 92 | 49 | 1.878 | 58.82% (10 / 17) |
| `tb/programs/phase2_branch_nops.s` *(all 6 branches + 5-iter loop)* | Dynamic 2-Bit + BTB | 88 | 49 | 1.796 | 47.06% (8 / 17) |

*(Note: On `loop.s`, upgrading from Static Not-Taken to the 2-bit BHT + BTB reduces total cycles by **31.1%** (`45 → 31`) and cuts misprediction rate from `90%` to `20%`—only the first cold miss and the final loop-exit mispredict remain.)*

**Phase 2 Verification Waveforms (captured directly in GTKWave from Verilator `dump.vcd`):**

*Branch-shadow squash (`0x40` speculative misaligned `lw` flushed by `redirect_ex`) and simultaneous MEM `ECALL` (`0x64`, `trap_mem = 1`) overriding EX `BEQ` (`0x68`, `redirect_ex = 1`) → `if_pc = 0x100`, `mepc_q = 0x64`, `mcause_q = 0x0B`:*

![Branch-Shadow Squash and MEM-Trap vs. EX-Branch Priority Waveform](waveforms/phase2_branch_shadow.png)

*Misaligned store (`sw` at `0x44`, `addr = 0x06`, `store_misaligned_mem = 1`, `trap_mem = 1`) suppressing `dmem.we = 0` and updating `mepc_q = 0x44`, `mcause_q = 0x06`, followed by the handler's aligned `sw` at `0x110` asserting `dmem.we = 1`:*

![Misaligned Store Trap and DMEM Write-Enable Suppression Waveform](waveforms/phase2_misaligned_store.png)

### 2.3 Explicit AI Usage (Phase 2)
* **Tool(s) Used:** Antigravity (Gemini).
* **Prompts / Questions Asked:**
  * "Implement Phase 2 `ECALL` exception with trap vector `0x100` in the MEM stage."
  * "Add the remaining Phase 2 exceptions: illegal instruction, misaligned load/store, and misaligned instruction fetch."
  * "Write tests for all exceptions."
* **AI Output Summary:**
  * Listed Phase 2 dependencies so exceptions could be built without editing Phase 1 or Phase 3.
  * Added MEM-stage exception handling in `rtl/core_top.sv` (`TRAP_VECTOR = 32'h0000_0100`, `mepc_q`, `mcause_q`) for all five exceptions, including IF-stage misaligned-PC detection (`NOP` injection), pipeline flush, `trap_mem > redirect_ex > stall` priority, `dmem.we` and forwarding suppression, and predictor update gating.
  * Wrote five directed tests (`phase2_ecall.s`, `phase2_illegal.s`, `phase2_misaligned.s`, `phase2_instr_misaligned.s`, `phase2_branch_shadow.s`) with a trap handler at `0x100`.
* **Verification & Corrections:**
  * Verified every branch and exception test in both Dynamic and `STATIC=1` modes against `sw/golden_model.py` (`--trap-vector 0x100`) in Verilator 5 with `-Wall` (zero warnings) and manually inspected & captured `dump.vcd` waveforms in GTKWave:
    * Confirmed `golden_model.py` commits `JALR`'s link register before raising instruction-address-misaligned on the misaligned target PC (`0x22`), and verified that forcing `ifid_instr_q` to `NOP` prevents executing the aliased word at `0x20` and avoids spurious BTB hits on `pc[31:2]`.
    * Verified `phase2_branch_shadow.s`: confirmed a dynamic BTB hit speculatively fetching a misaligned `lw` at `0x40` is squashed on mispredict recovery without trapping (`traps = 1` total), and that `ECALL` at `0x64` in MEM overrides a simultaneous taken `BEQ` at `0x68` in EX without polluting BHT/BTB counters (`branches = 4`).
    * Caught a `Makefile` rebuild gotcha when toggling `STATIC=1` (`make clean` required between builds), and added `TRAP_VECTOR ?= 0x100` (`--trap-vector $(TRAP_VECTOR)`) to `Makefile` so all 26 tests—including the 5 handler-executing exception tests—pass under plain `make test`.

---

## 3. Phase 3: Memory Hierarchy (Caches & TLB)

### 3.1 Design Summary
* **Cache (`rtl/cache.sv`):** Organization (direct-mapped vs. 2-way, block size, number of sets, replacement/write policy, backing memory latency).
* **TLB (`rtl/tlb.sv`):** Number of entries, page size, replacement policy, and page-table walk mechanism (hardware walker vs. software-managed).

### 3.2 Verification Testbenches, Test Cases & Hit-Rate Measurements
| Test File / Trace | Access Pattern (Spatial / Temporal / Conflict) | Cache Hit Rate (%) | TLB Hit Rate (%) | CPI Impact |
| :--- | :--- | :---: | :---: | :---: |
| | | | | |

* Include waveform screenshots showing a cache miss stall (`resp_ready == 0`) followed by line fill and hit, and a TLB hit vs. miss.

### 3.3 Explicit AI Usage (Phase 3)
* **Tool(s) Used:**
* **Prompts / Questions Asked:** (e.g., generating memory-access stimulus/traces or debugging cache FSMs)
* **AI Output Summary:**
* **Verification & Corrections:** How you verified the stimulus locality distribution and cache/TLB correctness.

---

## 4. Bonus: Assertions & Functional Coverage (Optional)

### 4.1 Pipeline Invariants & Assertions
Added **10 clocked, Verilator-compatible immediate assertions** (`assert (...) else $error(...)`, active automatically via `--assert` in `Makefile` and wrapped in `` `ifndef SYNTHESIS `` inside `rtl/core_top.sv`):

| ID | Pipeline Invariant | Signal Check (`rtl/core_top.sv`, on `posedge clk` when `rst_n`) | Verified Result |
| :---: | :--- | :--- | :---: |
| **A1** | **No double-retirement / strict in-order retirement** | Assigns a monotonic 64-bit sequence ID per dispatched instruction (`ifid_seq_q → … → memwb_seq_q`); on `memwb_valid_q`, asserts `memwb_seq_q > last_retire_seq_q` | 0 failures |
| **A2** | **`mem_stall` retirement bubble** | `prev_mem_stall_q` implies `!memwb_valid_q` (stalled memory ops never commit twice or leak stale data) | 0 failures |
| **A3** | **No invalid `EX/MEM` forwarding** | `fwd_a_sel == 2'b01` or `fwd_b_sel == 2'b01` implies `exmem_valid_q && exmem_ctrl_q.reg_write && !trap_mem && (exmem_rd_addr_q != 0)` | 0 failures |
| **A4** | **No invalid `MEM/WB` forwarding & never into `x0`** | `fwd_*_sel == 2'b10` implies `memwb_valid_q && memwb_ctrl_q.reg_write && (memwb_rd_addr_q != 0)`; `idex_rs*_addr_q == 0` implies `fwd_*_sel == 2'b00` | 0 failures |
| **A5** | **Hardwired `x0 == 0`** | Whenever `id_rs1_addr == 0` or `id_rs2_addr == 0`, asserts `id_rs*_data == 32'd0` | 0 failures |
| **A6** | **Bounded 1-cycle trap redirect & full flush** | `prev_trap_mem_q` implies `if_pc == TRAP_VECTOR` (`0x100`) and `!ifid_valid_q && !idex_valid_q && !exmem_valid_q && !memwb_valid_q` | 0 failures |
| **A7** | **No side effects or stalls on trap** | `trap_mem` implies `!mem_stage_inst.dmem_inst.we && !mem_stall` (misaligned stores never corrupt `dmem` or trigger cache/TLB stalls) | 0 failures |
| **A8** | **Clean predictor update & `EX` redirect recovery** | `branch_predictor_inst.update_en` never asserts during `trap_mem`, `mem_stall`, or non-branch/invalid slots; un-stalled `prev_redirect_ex_q` (without trap) flushes `IF/ID` + `ID/EX` and sets `if_pc == prev_redirect_pc_q` | 0 failures |
| **A9** | **No unresolved load-use hazard** | When `EX/MEM` holds a valid load (`rd != 0`) and `ID/EX` is valid, asserts `idex_rs1_addr_q != exmem_rd_addr_q && idex_rs2_addr_q != exmem_rd_addr_q` | 0 failures |
| **A10** | **Forwarding priority (`EX/MEM` over `MEM/WB`)** | When `ID/EX` is valid and `EX/MEM` holds a valid, non-trapping, non-`x0` writer matching `idex_rs1_addr_q` or `idex_rs2_addr_q`, asserts `fwd_a_sel == 2'b01` / `fwd_b_sel == 2'b01` | 0 failures |

All 10 assertions passed with **0 errors** across all 26 repository tests in both Dynamic and `STATIC=1` modes, and were verified via bug-injection mutation testing (including reversed `EX/MEM` vs. `MEM/WB` priority caught by `A10`).

*GTKWave verification of **A1** (`memwb_seq_q` strictly increasing `18 → 19 → 21 → 23 → 24 → 26 → 30`, skipping squashed slots), **A6** (`prev_trap_mem_q = 1` aligned with `if_pc = 0x100`), and coverage counters (`cov_shadow_squash = 2`, `cov_trap_ecall` & `cov_trap_beats_br` incrementing `0 → 1`):*

![Bonus Assertions and Coverage Waveform](waveforms/bonus_assertions_cov.png)

### 4.2 Functional Coverage Results
Enabled `--coverage` in `Makefile` (with `make coverage` running all 26 `.s` tests, merging `coverage.dat`, and invoking `verilator_coverage --annotate coverage_report --annotate-min 1 --write-info coverage.info coverage.dat` directly with no external scripts, and `tb/tb_core.sv` dumping `coverage.dat` on simulation exit) and added **27 functional coverage points** (each implemented with a native SystemVerilog `cover (1)` hook plus clocked counters reporting `COV_HAZ`, `COV_BR`, `COV_EXC`, and `COV_MEM`). Aggregated across the **26 repository `.s` tests** (Dynamic mode): **27 / 27 (100.0%) coverage points hit**:

| Category | Coverage Point | Hits (26 Tests) | Status |
| :--- | :--- | :---: | :---: |
| **Hazards (7/7)** | `COV_HAZ.exmem_a` (`EX/MEM → rs1` forward) | 109 | HIT |
| | `COV_HAZ.exmem_b` (`EX/MEM → rs2` forward) | 7 | HIT |
| | `COV_HAZ.memwb_a` (`MEM/WB → rs1` forward) | 47 | HIT |
| | `COV_HAZ.memwb_b` (`MEM/WB → rs2` forward) | 68 | HIT |
| | `COV_HAZ.prio` (`EX/MEM` overrides `MEM/WB` on same `rd`) | 9 | HIT |
| | `COV_HAZ.lu_stall` (1-cycle load-use stall) | 53 | HIT |
| | `COV_HAZ.wb_id` (`WB → ID` regfile bypass) | 30 | HIT |
| **Branches & Jumps (6/6)** | `COV_BR.taken` (taken conditional branch committed) | 91 | HIT |
| | `COV_BR.nt` (not-taken conditional branch committed) | 21 | HIT |
| | `COV_BR.pred_hit` (correct branch prediction) | 79 | HIT |
| | `COV_BR.misp_nt` (mispredict: predicted NT, actually taken) | 21 | HIT |
| | `COV_BR.misp_t` (mispredict: predicted T, actually NT) | 12 | HIT |
| | `COV_BR.jump` (`JAL` / `JALR` committed) | 3 | HIT |
| **Exceptions (7/7)** | `COV_EXC.imis` (instruction address misaligned, `mcause=0`) | 1 | HIT |
| | `COV_EXC.ill` (illegal instruction, `mcause=2`) | 3 | HIT |
| | `COV_EXC.lmis` (load address misaligned, `mcause=4`) | 3 | HIT |
| | `COV_EXC.smis` (store address misaligned, `mcause=6`) | 3 | HIT |
| | `COV_EXC.ecall` (`ECALL`, `mcause=11`) | 3 | HIT |
| | `COV_EXC.trap_gt_br` (`MEM` trap overrides `EX` branch redirect) | 1 | HIT |
| | `COV_EXC.shadow_sq` (illegal/`ECALL` squashed in branch shadow) | 2 | HIT |
| **Cache & TLB (7/7)** | `COV_MEM.c_hit` (D-cache hit) | 75 | HIT |
| | `COV_MEM.c_miss` (D-cache miss) | 45 | HIT |
| | `COV_MEM.c_wt` (write-through commit to `dmem`) | 26 | HIT |
| | `COV_MEM.t_hit` (D-TLB hit) | 101 | HIT |
| | `COV_MEM.t_miss` (D-TLB miss / page walk) | 19 | HIT |
| | `COV_MEM.stall_cyc` (total `mem_stall` cycles) | 720 | HIT |
| | `COV_MEM.stall_fwd` (WB-forwarded operand latched during `mem_stall`) | 10 | HIT |

*(Cross-check: `taken + nt = 91 + 21 = 112 == pred_hit + misp_nt + misp_t = 79 + 21 + 12 = 112`, and `c_hit + c_miss = 75 + 45 = 120 == t_hit + t_miss = 101 + 19 = 120`.)*

**Native Verilator `--coverage` Report (via `make coverage` across all 26 repo tests):**
* **SystemVerilog `cover` user coverage (`tb`):** **27 / 27 (100.0%)**
* **RTL branch coverage:** **83 / 88 (94.3%)**
* **RTL line coverage:** **162 / 199 (81.4%)** *(remaining lines are assertion `$error` branches, defensive `default:` clauses, and unused ALU opcodes/higher-address paths not exercised by the 26 directed tests)*
* **RTL toggle coverage:** **3,185 / 5,255 (60.6%)**
* **Overall `verilator_coverage` summary:** **787 / 944 (83.0%)**

![Verilator Coverage and Assertion Summary Across All 26 Tests](waveforms/bonus_coverage.png)

### 4.3 Explicit AI Usage (Bonus)
* **Tool(s) Used:** Antigravity (Gemini)
* **Prompts / Questions Asked:**
  * "Implement the bonus phase: Verilator assertions for pipeline invariants and functional coverage."
  * "Add the required `--coverage` flag and `coverage` target to the `Makefile`."
* **AI Output Summary:**
  * Added 10 Verilator-compatible assertions (`A1–A10`) and 64-bit sequence IDs inside an `` `ifndef SYNTHESIS `` block in `rtl/core_top.sv` (covering retirement order, `mem_stall` bubbles, forwarding legality and priority, `x0`, traps, predictor updates, and load-use hazards).
  * Added 27 functional coverage points in `tb/tb_core.sv` (each with a SystemVerilog `cover (1)` hook and clocked counter) printing `COV_HAZ`, `COV_BR`, `COV_EXC`, and `COV_MEM` at the end of simulation.
  * Added `--coverage` and a self-contained `coverage` target (runs all 26 `.s` tests, merges `coverage.dat`, and runs `verilator_coverage --annotate-min 1`) to `Makefile`, updated `clean` and `.gitignore`, and added `coveragep()->write("coverage.dat")` in `tb/tb_core.sv` (under `VERILATOR`) for Verilator 5 `--binary` mode.
* **Verification & Corrections:** Fixed an initial Verilator `BLKANDNBLK` compile error in `tb/tb_core.sv` by converting `cov_*++` blocking increments to non-blocking `cov_* <= cov_* + 1` inside `always_ff`, fixed `PROCASSINIT` compatibility for newer Verilator versions (5.046) by moving `clk`/`rst_n`/`cycle_count` initialization into `initial`, added `A10` after mutation testing caught a forwarding-priority assertion gap, verified zero assertion failures and zero `-Wall` warnings across all 26 tests in both Dynamic and `STATIC=1` modes, added `--annotate-min 1` to `make coverage`, and manually ran & captured both the merged `verilator_coverage` output and GTKWave waveform.
