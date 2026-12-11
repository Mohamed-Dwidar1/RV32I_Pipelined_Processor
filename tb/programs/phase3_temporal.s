# ============================================================
# phase3_temporal.s — Phase 3: Temporal Locality Benchmark
# Repeatedly loads the same word (0x0000) in a loop:
#   - 1 cold cache miss (sw) + 19 cache hits (lw) -> 95% cache hit rate
#   - 1 cold TLB miss (VPN 0) + 19 TLB hits       -> 95% TLB hit rate
#   - Final sum x4 = 19 * 7 = 133 (0x85)
# Run with:
#   make test PROGRAM=tb/programs/phase3_temporal.s
# ============================================================
    addi x1, x0, 7          # value = 7
    addi x2, x0, 19         # loop iterations = 19
    addi x4, x0, 0          # sum = 0
    sw   x1, 0(x0)          # cold miss (cache + TLB VPN 0), mem[0] = 7
loop:
    lw   x3, 0(x0)          # cache hit + TLB hit (19x)
    add  x4, x4, x3         # sum += 7
    addi x2, x2, -1         # i--
    bne  x2, x0, loop
    ebreak
