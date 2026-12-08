# ============================================================
# phase0_basic.s — PHASE 0 STUB (Student-Written Smoke Test)
# ------------------------------------------------------------
# Phase 0 TODO:
#   Write a simple, hazard-free RV32I assembly program to
#   verify that the unmodified starter datapath (IF -> ID ->
#   EX -> MEM -> WB) works before implementing Phase 1.
#
# Guidelines:
#   - Space every producer and consumer by at least 3
#     independent instructions (or `nop`s) so no forwarding
#     or load-use stalling is needed.
#   - Exercise basic ALU ops (e.g., addi, add, sub, xor),
#     upper immediates (lui), and memory access (sw, lw).
#   - End the program with `ebreak` for a clean simulation halt.
#
# Run with:
#   make test PROGRAM=tb/programs/phase0_basic.s
# ============================================================

    # TODO: Write your hazard-free test program here

     addi x1, x0, 5
addi x2, x0, 10
nop
nop
nop
add x3, x1, x2
nop
nop
nop
sub x4, x3, x1
nop
nop
nop
xor x5, x4, x2
nop
nop
nop
lui x6, 1
nop
nop
nop
sw x5, 0(x0)
nop
nop
nop
lw x7, 0(x0)
nop
nop
nop
ebreak
