.section .text
.globl _start
_start:
    li   x1, 0x80000000
    li   x2, -1
    li   x3, 3
    li   x4, -7
    mul    x5,  x3, x4
    mulh   x6,  x1, x1
    mulh   x7,  x1, x2
    mulhsu x8,  x1, x2
    mulhsu x9,  x2, x2
    mulhu  x10, x1, x2
    mulhu  x11, x2, x2
    mul    x12, x5, x5
    mulh   x13, x4, x3
    mulhsu x14, x3, x4
    mul    x15, x1, x2
end:
    j end