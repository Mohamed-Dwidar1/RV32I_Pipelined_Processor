# ============================================================
# phase2_illegal.s — Phase 2 Exception #2: Illegal Instruction
# Verifies:
#   - Trap #1 (0x0c): unknown opcode (.word 0xffffffff) -> mcause = 2
#   - Trap #2 (0x24): invalid branch funct3=010 (.word 0x00002063) -> mcause = 2
#   - Older instructions retire; younger instructions in EX/ID/IF are flushed
#   - PC redirects precisely to TRAP_VECTOR = 0x00000100 on each trap
# Run with:
#   make build && python3 sw/run_test.py tb/programs/phase2_illegal.s --trap-vector 0x100
# ============================================================
    addi x1, x0, 1         # 0x00: compare target for trap #1
    addi x2, x0, 2         # 0x04: value for flushed store
    addi x10, x0, 0        # 0x08: trap counter (in WB on trap #1 -> must retire)
    .word 0xffffffff       # 0x0c: Illegal #1 (unknown opcode) -> trap to 0x100
    addi x31, x0, 99       # 0x10: in EX -> must be flushed
    sw   x1, 12(x0)        # 0x14: in ID -> must be flushed
    addi x30, x0, 88       # 0x18: in IF -> must be flushed
    ebreak                 # 0x1c: fallback halt if trap #1 fails

test2:
    addi x3, x0, 33        # 0x20: in WB on trap #2 -> must retire
    .word 0x00002063       # 0x24: Illegal #2 (branch funct3=010) -> trap to 0x100
    addi x29, x0, 77       # 0x28: in EX -> must be flushed
    sw   x2, 16(x0)        # 0x2c: in ID -> must be flushed
    ebreak                 # 0x30: fallback halt if trap #2 fails

    # Pad 51 NOPs (0x34 .. 0xfc) so trap_handler lands at 0x100 (word 64)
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
    addi x10, x10, 1       # 0x100: trap_count++
    nop                    # 0x104
    nop                    # 0x108
    nop                    # 0x10c
    sw   x10, 0(x0)        # 0x110: mem[0] = trap_count
    beq  x10, x1, test2    # 0x114: after trap #1, run test2
    ebreak                 # 0x118: after trap #2, halt cleanly
