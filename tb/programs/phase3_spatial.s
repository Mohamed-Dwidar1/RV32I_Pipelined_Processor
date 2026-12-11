# ============================================================
# phase3_spatial.s — Phase 3: Spatial Locality Benchmark
# Streams sequentially across 32 consecutive words (0x00..0x7c,
# 8 cache lines of 16 bytes / 4 words each, all inside VPN 0):
#   - 1 cold miss per 4-word line -> 8 misses, 24 hits (75% cache hit rate)
#   - All accesses in page 0      -> 1 TLB miss, 31 hits (96.9% TLB hit rate)
# Run with:
#   make test PROGRAM=tb/programs/phase3_spatial.s
# ============================================================
    addi x1, x0, 0          # ptr = 0x00
    addi x2, x0, 128        # end = 0x80 (32 words = 8 lines)
    addi x4, x0, 0          # checksum = 0
loop:
    lw   x3, 0(x1)          # sequential word load (miss on +0, hit on +4/+8/+12)
    add  x4, x4, x3
    addi x1, x1, 4          # ptr += 4
    bne  x1, x2, loop
    ebreak
