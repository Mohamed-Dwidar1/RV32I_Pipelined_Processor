addi x1, x0, 100
addi x5, x0, 42
sw   x5, 0(x1)
lw   x5, 0(x1)
addi x2, x0, 5
add  x3, x5, x2
ebreak