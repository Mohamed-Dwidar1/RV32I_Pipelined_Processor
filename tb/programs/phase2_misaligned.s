# ============================================================
# phase2_misaligned.s — Phase 2 Exception #3: Misaligned Load/Store
# Verifies:
#   - Aligned word/half/byte accesses (including odd-addr sb/lbu) succeed
#   - Trap #1 (0x2c): misaligned lw (addr=2)  -> mcause = 4, rd not written
#   - Trap #2 (0x38): misaligned lh (addr=1)  -> mcause = 4, rd not written
#   - Trap #3 (0x44): misaligned sw (addr=6)  -> mcause = 6, dmem untouched
#   - Trap #4 (0x50): misaligned sh (addr=5)  -> mcause = 6, dmem untouched
#   - Final loads of mem[4] and mem[8] prove misaligned stores did not corrupt dmem
# Run with:
#   make build && python3 sw/run_test.py tb/programs/phase2_misaligned.s --trap-vector 0x100
# ============================================================
    addi x5, x0, 0x55      # 0x00: sentinel word for mem[4]
    addi x6, x0, 0x77      # 0x04: bad value for misaligned stores
    addi x1, x0, 1         # 0x08: trap count 1
    addi x2, x0, 2         # 0x0c: trap count 2
    addi x3, x0, 3         # 0x10: trap count 3
    addi x10, x0, 0        # 0x14: trap counter = 0
    sw   x5, 4(x0)         # 0x18: aligned sw -> mem[4..7] = 0x00000055
    sb   x1, 9(x0)         # 0x1c: odd-addr byte store (legal!) -> mem[9] = 1
    sh   x2, 10(x0)        # 0x20: even-addr half store (legal!) -> mem[10..11] = 2
    lbu  x11, 9(x0)        # 0x24: odd-addr byte load (legal!) -> x11 = 1
    lhu  x12, 10(x0)       # 0x28: even-addr half load (legal!) -> x12 = 2

    lw   x20, 2(x0)        # 0x2c: TRAP #1 misaligned lw (addr=2) -> mcause = 4
    addi x31, x0, 99       # 0x30: in EX -> flushed
    ebreak                 # 0x34: fallback

test2:
    lh   x21, 1(x0)        # 0x38: TRAP #2 misaligned lh (addr=1) -> mcause = 4
    addi x30, x0, 88       # 0x3c: in EX -> flushed
    ebreak                 # 0x40: fallback

test3:
    sw   x6, 6(x0)         # 0x44: TRAP #3 misaligned sw (addr=6) -> mcause = 6
    addi x29, x0, 77       # 0x48: in EX -> flushed
    ebreak                 # 0x4c: fallback

test4:
    sh   x6, 5(x0)         # 0x50: TRAP #4 misaligned sh (addr=5) -> mcause = 6
    addi x28, x0, 66       # 0x54: in EX -> flushed
    ebreak                 # 0x58: fallback

    # Pad 41 NOPs (0x5c .. 0xfc) so trap_handler lands at 0x100 (word 64)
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
    beq  x10, x1, test2    # 0x114: after trap #1 -> test2 (misaligned lh)
    beq  x10, x2, test3    # 0x118: after trap #2 -> test3 (misaligned sw)
    beq  x10, x3, test4    # 0x11c: after trap #3 -> test4 (misaligned sh)
    lw   x22, 4(x0)        # 0x120: check mem[4..7] == 0x00000055 (uncorrupted)
    lw   x23, 8(x0)        # 0x124: check mem[8..11] == 0x00020100 (uncorrupted)
    ebreak                 # 0x128: clean halt
