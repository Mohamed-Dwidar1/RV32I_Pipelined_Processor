# ============================================================
# phase3_conflict.s — Phase 3: Direct-Mapped Conflict Thrashing
# Alternates between 0x000 and 0x100 (256 B apart = 16 sets * 16 B,
# both mapping to Set 0 with different tags, both in Page 0):
#   - Every access evicts the other -> 0 hits, 20 misses (0% cache hit rate)
#   - Both addresses share VPN 0    -> 1 TLB miss, 19 hits (95% TLB hit rate)
#   - Verifies write-through persistence across evictions: sum x5 = 9 * 33 = 297
# Run with:
#   make test PROGRAM=tb/programs/phase3_conflict.s
# ============================================================
    addi x10, x0, 0         # addr A = 0x000 (Set 0, Tag 0, VPN 0)
    addi x11, x0, 0x100     # addr B = 0x100 (Set 0, Tag 1, VPN 0)
    addi x1,  x0, 11        # val A = 11
    addi x2,  x0, 22        # val B = 22
    addi x6,  x0, 9         # loop iterations = 9
    addi x5,  x0, 0         # sum = 0
    sw   x1,  0(x10)        # cold miss + write-through (dmem[0x000] = 11)
    sw   x2,  0(x11)        # conflict miss -> evicts 0x000, dmem[0x100] = 22
loop:
    lw   x3,  0(x10)        # conflict miss -> reloads 11 from dmem[0x000]
    lw   x4,  0(x11)        # conflict miss -> reloads 22 from dmem[0x100]
    add  x5,  x5, x3
    add  x5,  x5, x4
    addi x6,  x6, -1
    bne  x6,  x0, loop
    ebreak
