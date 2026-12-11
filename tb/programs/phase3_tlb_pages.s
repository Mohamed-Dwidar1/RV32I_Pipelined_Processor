# ============================================================
# phase3_tlb_pages.s — Phase 3: Multi-Page TLB Walk & Reuse
# Accesses 4 distinct 4 KB pages (VPN 0..3) mapped to 4 distinct
# cache sets (offsets +0x00, +0x10, +0x20, +0x30 -> Sets 0..3):
#   - Pass 1 (4 stores): 4 TLB misses (page walks) + 4 cold cache misses
#   - Passes 2..5 (16 loads): 16 TLB hits + 16 cache hits -> 80% hit rate for both
#   - Final sum x24 = 4 * (10 + 20 + 30 + 40) = 400 (0x190)
# Run with:
#   make test PROGRAM=tb/programs/phase3_tlb_pages.s
# ============================================================
    addi x10, x0, 0         # 0x0000 (VPN 0, Set 0)
    lui  x11, 1             # 0x1000
    addi x11, x11, 0x10     # 0x1010 (VPN 1, Set 1)
    lui  x12, 2             # 0x2000
    addi x12, x12, 0x20     # 0x2020 (VPN 2, Set 2)
    lui  x13, 3             # 0x3000
    addi x13, x13, 0x30     # 0x3030 (VPN 3, Set 3)

    addi x1,  x0, 10
    addi x2,  x0, 20
    addi x3,  x0, 30
    addi x4,  x0, 40

    # Pass 1: triggers 4 TLB page-table walks + 4 cold cache misses
    sw   x1,  0(x10)
    sw   x2,  0(x11)
    sw   x3,  0(x12)
    sw   x4,  0(x13)

    # Passes 2..5: 16 TLB hits + 16 cache hits across all 4 pages
    addi x5,  x0, 4         # 4 iterations
    addi x24, x0, 0         # sum = 0
loop:
    lw   x20, 0(x10)
    lw   x21, 0(x11)
    lw   x22, 0(x12)
    lw   x23, 0(x13)
    add  x24, x24, x20
    add  x24, x24, x21
    add  x24, x24, x22
    add  x24, x24, x23
    addi x5,  x5, -1
    bne  x5,  x0, loop
    ebreak
