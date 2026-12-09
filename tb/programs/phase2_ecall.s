# ============================================================
# phase2_ecall.s — Phase 2 Exception #1: ECALL
# Verifies:
#   - Older instructions (including immediately before ecall) retire
#   - ECALL traps in MEM (mepc = 0x0000000c, mcause = 11)
#   - Younger instructions in EX/ID/IF after ECALL are flushed
#   - PC redirects precisely to TRAP_VECTOR = 0x00000100
# Run with:
#   make build && python3 sw/run_test.py tb/programs/phase2_ecall.s --trap-vector 0x100
# ============================================================
    addi x1, x0, 10        # 0x00: older instr -> must retire
    addi x2, x0, 20        # 0x04: older instr -> must retire
    addi x3, x0, 30        # 0x08: in WB on trap cycle -> must retire
    ecall                  # 0x0c: traps in MEM -> redirect to 0x100
    addi x31, x0, 99       # 0x10: in EX on trap cycle -> must be flushed
    sw   x1, 4(x0)         # 0x14: in ID on trap cycle -> must be flushed
    addi x30, x0, 88       # 0x18: in IF on trap cycle -> must be flushed
    ebreak                 # 0x1c: fallback halt if redirect fails

    # Pad 56 NOPs (0x20 .. 0xfc) so trap_handler lands at 0x100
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
    addi x10, x0, 1        # 0x100: handler entered
    nop                    # 0x104
    nop                    # 0x108
    nop                    # 0x10c
    sw   x10, 0(x0)        # 0x110: mem[0] = 1
    ebreak                 # 0x114: clean halt
