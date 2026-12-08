# ============================================================
# phase2_instr_misaligned.s — Phase 2 Exception #4: Fetch Misaligned
# Verifies:
#   - jalr to misaligned target 0x22 retires (x5 = 0x14)
#   - Fetch at PC=0x22 traps in MEM (mepc = 0x22, mcause = 0)
#   - Instruction stored at word 0x20 (same imem word) does NOT execute
#   - PC redirects cleanly to TRAP_VECTOR = 0x100
# Run with:
#   make build && python3 sw/run_test.py tb/programs/phase2_instr_misaligned.s --trap-vector 0x100
# ============================================================
    addi x1, x0, 0x22      # 0x00: misaligned jump target (addr % 4 == 2)
    addi x2, x0, 10        # 0x04: older instr -> must retire
    nop                    # 0x08
    nop                    # 0x0c
    jalr x5, x1, 0         # 0x10: writes x5 = 0x14 (retires), jumps to 0x22
    addi x31, x0, 99       # 0x14: shadow of jalr -> flushed
    ebreak                 # 0x18: fallback
    nop                    # 0x1c
    addi x30, x0, 88       # 0x20: same word as 0x22 -> MUST NOT execute!
    addi x29, x0, 77       # 0x24: next word -> MUST NOT execute!

    # Pad 54 NOPs (0x28 .. 0xfc) so trap_handler lands at 0x100 (word 64)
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
