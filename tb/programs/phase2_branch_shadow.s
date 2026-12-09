# ============================================================
# phase2_branch_shadow.s — Phase 2 Corner Cases: Branch Shadow & Priority
# Verifies:
#   - Case 1 (0x18): Illegal instr (.word 0xffffffff) in taken-branch shadow -> squashed, NO trap
#   - Case 2 (0x24): ECALL + misaligned sw in taken-branch shadow -> squashed, NO trap
#   - Case 3 (0x30): Dynamic predictor predicts TAKEN into a misaligned lw, branch is NOT taken
#                    -> speculative misaligned lw squashed on mispredict recovery, NO trap
#   - Case 4 (0x64): Real ECALL in MEM on same cycle as taken branch in EX
#                    -> older MEM exception beats younger EX branch (traps=1, jumps to 0x100)
# Run with:
#   make build && python3 sw/run_test.py tb/programs/phase2_branch_shadow.s --trap-vector 0x100
# ============================================================
    addi x1, x0, 1         # 0x00: x1 = 1
    addi x2, x0, 2         # 0x04: x2 = 2
    addi x4, x0, 0         # 0x08: Case 3 visit flag (0 = visit 1, 1 = visit 2)
    addi x6, x0, 0         # 0x0c: Case 3 load addr (0 on visit 1, 2 on visit 2)
    nop                    # 0x10
    nop                    # 0x14

    # Case 1: Illegal instruction in taken-branch shadow
    beq  x1, x1, case2     # 0x18: TAKEN -> flushes 0x1c & 0x20
    .word 0xffffffff       # 0x1c: shadow illegal -> MUST be squashed
    addi x31, x0, 99       # 0x20: shadow ALU -> MUST be squashed

case2:
    # Case 2: ECALL + misaligned store in taken-branch shadow
    bne  x1, x2, case3_entry # 0x24: TAKEN -> flushes 0x28 & 0x2c
    ecall                  # 0x28: shadow ECALL -> MUST be squashed
    sw   x1, 2(x0)         # 0x2c: shadow misaligned sw -> MUST be squashed

case3_entry:
    # Case 3: Speculative misaligned lw in mispredicted-taken dynamic branch shadow
    beq  x4, x0, case3_load # 0x30: Visit 1 TAKEN (trains BHT=2'b10, BTB->0x40);
                            #       Visit 2 PREDICTED TAKEN, actually NOT TAKEN -> squashes lw!
    addi x7, x0, 7         # 0x34: reached on Visit 2 after mispredict recovery
    jal  x0, case4         # 0x38: proceed to Case 4
    ebreak                 # 0x3c: shadow of jal -> flushed

case3_load:
    lw   x8, 0(x6)         # 0x40: Visit 1 aligned (addr=0); Visit 2 speculative misaligned (addr=2) -> squashed!
    addi x4, x0, 1         # 0x44: mark Visit 2
    addi x6, x0, 2         # 0x48: make x6 misaligned for Visit 2 speculative fetch
    nop                    # 0x4c
    nop                    # 0x50
    nop                    # 0x54
    jal  x0, case3_entry   # 0x58: jump back to 0x30 for Visit 2
    ebreak                 # 0x5c: shadow of jal -> flushed

case4:
    # Case 4: Older MEM exception (ECALL) vs. younger EX taken branch
    addi x9, x0, 9         # 0x60: immediately precedes ECALL -> must retire
    ecall                  # 0x64: ONLY real trap (traps=1, mcause=11, mepc=0x64)
    beq  x1, x1, wrong_path # 0x68: in EX on trap cycle -> overridden & squashed!
    ebreak                 # 0x6c: fallback

wrong_path:
    addi x30, x0, 88       # 0x70: MUST NEVER execute
    ebreak                 # 0x74: MUST NEVER execute

    # Pad 34 NOPs (0x78 .. 0xfc) so trap_handler lands at 0x100 (word 64)
    nop
    nop
    nop
    nop
    nop
    nop
    nop
    nop
    nop
    nop
    nop
    nop
    nop
    nop
    nop
    nop
    nop
    nop
    nop
    nop
    nop
    nop
    nop
    nop
    nop
    nop
    nop
    nop
    nop
    nop
    nop
    nop
    nop
    nop

trap_handler:              # 0x100 (word 64)
    addi x10, x0, 1        # 0x100: handler entered for Case 4 ONLY
    nop                    # 0x104
    nop                    # 0x108
    nop                    # 0x10c
    sw   x10, 0(x0)        # 0x110: mem[0] = 1
    ebreak                 # 0x114: clean halt
