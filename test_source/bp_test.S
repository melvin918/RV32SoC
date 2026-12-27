# bp_test.S : branch prediction on the full SoC (run by `make bp`)
# x26 = done, x27 = pass, gp = case
.globl _start
_start:
    la t0, trap
    csrw mtvec, t0
# 1: loop result
    li gp, 1
    li a0, 0
    li a1, 100
1:  add a0, a0, a1
    addi a1, a1, -1
    bnez a1, 1b
    li t1, 5050
    bne a0, t1, fail
# 2: loop is fast: 100 rounds * 3 inst, few flushes
    li gp, 2
    li a1, 100
    csrr s0, mcycle
1:  addi a0, a0, 1
    addi a1, a1, -1
    bnez a1, 1b
    csrr s1, mcycle
    sub s1, s1, s0
    li t1, 320
    bgtu s1, t1, fail
# 3: jalr with a target that changes every time
    li gp, 3
    li a0, 0
    li a1, 20
    la s2, f1
    la s3, f2
1:  jalr ra, 0(s2)
    mv t0, s2
    mv s2, s3
    mv s3, t0
    addi a1, a1, -1
    bnez a1, 1b
    li t1, 110            # 10*1 + 10*10
    bne a0, t1, fail
# 4: function called from two places (ret target changes)
    li gp, 4
    li a0, 0
    li a1, 10
1:  call f1
    addi a0, a0, 100
    call f1
    addi a1, a1, -1
    bnez a1, 1b
    li t1, 1020
    bne a0, t1, fail
# 5: alternating branch
    li gp, 5
    li a0, 0
    li a1, 40
1:  andi t0, a1, 1
    beqz t0, 2f
    addi a0, a0, 1
2:  addi a1, a1, -1
    bnez a1, 1b
    li t1, 20
    bne a0, t1, fail
# 6: fence.i in a loop: inst right behind it is changed every round
    li gp, 6
    li a0, 0
    li a1, 10
    la s2, patch
    lw s3, 0(s2)          # addi a0,a0,1
    lw s4, tmpl           # addi a0,a0,16
1:  sw s4, 0(s2)
    fence.i
patch: addi a0, a0, 1
    mv t0, s3
    mv s3, s4
    mv s4, t0
    addi a1, a1, -1
    bnez a1, 1b
    li t1, 85
    bne a0, t1, fail
# 7: a trained branch replaced by a normal inst
    li gp, 7
    li a0, 0
    li a1, 6
    la s2, site
    lw s4, tmpl
1:  li t2, 2
    bne a1, t2, 3f
    sw s4, 0(s2)
    fence.i
3:
site: j 4f
    addi a0, a0, 1
4:  addi a1, a1, -1
    bnez a1, 1b
    li t1, 34             # last 2 rounds: 16 + 1
    bne a0, t1, fail
# 8: ecall right behind a trained branch / in a loop
    li gp, 8
    li a0, 0
    li s5, 0
    li a1, 10
1:  ecall
    j 2f
    li a0, 999
2:  lw t0, tmpl           # load-use before a branch
    beqz t0, fail
    addi a0, a0, 1
    addi a1, a1, -1
    bnez a1, 1b
    li t1, 10
    bne a0, t1, fail
    bne s5, t1, fail
# 9: minstret does not depend on prediction: 50 rounds * 2 + 2
    li gp, 9
    li a1, 50
    csrr s0, minstret
1:  addi a1, a1, -1
    bnez a1, 1b
    csrr s1, minstret
    sub s1, s1, s0
    li t1, 101
    bne s1, t1, fail
    li x27, 1
    li x26, 1
9:  j 9b
fail:
    li x27, 0
    li x26, 1
9:  j 9b
.balign 4
f1: addi a0, a0, 1
    ret
f2: addi a0, a0, 10
    ret
.balign 4
trap:
    addi s5, s5, 1
    csrr t3, mepc
    addi t3, t3, 4
    csrw mepc, t3
    mret
.balign 4
tmpl: addi a0, a0, 16
