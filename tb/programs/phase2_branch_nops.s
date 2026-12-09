    addi x1, x0, -1
    addi x2, x0, 1
    addi x4, x0, 0
    addi x5, x0, 5
    nop
    nop
    nop
    beq x2, x2, t0
    addi x31, x0, 1
t0:
    beq x1, x2, bad
    bne x1, x2, t1
    addi x31, x0, 1
t1:
    bne x2, x2, bad
    blt x1, x2, t2
    addi x31, x0, 1
t2:
    blt x2, x1, bad
    bge x2, x1, t3
    addi x31, x0, 1
t3:
    bge x1, x2, bad
    bltu x2, x1, t4
    addi x31, x0, 1
t4:
    bltu x1, x2, bad
    bgeu x1, x2, t5
    addi x31, x0, 1
t5:
    bgeu x2, x1, bad
    nop
    nop
    nop
loop:
    addi x4, x4, 1
    nop
    nop
    nop
    bne x4, x5, loop
    sw x4, 8(x0)
    ebreak
bad:
    addi x30, x0, 1
    ebreak
