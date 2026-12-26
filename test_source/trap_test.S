# trap_test.S : ecall / mret, software + timer interrupt (run by `make trap`)
#   gp(x3) = current case; x27 = 1 pass, x26 = 1 done
#   handler results: s4 = mcause, s5 = mepc, s6 = mstatus, tp = trap count
#   t5 / t6 / s7 / s9 are used by the handler only
#define NOP4  nop; nop; nop; nop
#define CHECK(n, reg, val)  li gp, n; li t2, val; bne reg, t2, fail
#define CHECK_ADDR(n, reg, sym)  li gp, n; la t2, sym; bne reg, t2, fail

.globl _start
_start:
  li s0, 0x02000000      # msip
  li s1, 0x02004000      # mtimecmp lo / hi
  li s2, 0x0200BFF8      # mtime lo
  li s3, 0x00100000      # RAM scratch
  li s10, 0
  li s11, 0
  li tp, 0
  li a4, 0               # interrupts that hit sweep_sw
  li a5, 0               # 1 = a killed store wrote memory
  la t0, handler
  csrw mtvec, t0

  # 1: ecall with MIE = 1. older inst commits, younger does not run early
  li gp, 1
  li a0, 0
  csrsi mstatus, 8
  addi a0, a0, 1
ecall1:
  ecall
  addi a0, a0, 2
  CHECK(1, a0, 3)
  CHECK(1, tp, 1)
  CHECK(1, s4, 11)
  CHECK_ADDR(1, s5, ecall1)
  CHECK(1, s6, 0x1880)   # in handler : MPIE = 1, MIE = 0
  csrr t0, mstatus
  CHECK(1, t0, 0x1888)   # after mret : MIE restored

  # 2: ecall followed by a jump (trap must win over the jump in EXE)
  li tp, 0
ecall2:
  ecall
  j 1f
  j fail
1:
  CHECK(2, tp, 1)
  CHECK_ADDR(2, s5, ecall2)

  # 3: ecall followed by load-use (trap must win over the stall)
  li tp, 0
  li t0, 0x55
  sw t0, 0(s3)
ecall3:
  ecall
  lw t1, 0(s3)
  addi t1, t1, 1
  CHECK(3, tp, 1)
  CHECK(3, t1, 0x56)
  CHECK_ADDR(3, s5, ecall3)

  # 4: ecall with MIE = 0 still traps, MIE stays 0 after mret
  li tp, 0
  csrci mstatus, 8
  ecall
  CHECK(4, tp, 1)
  CHECK(4, s6, 0x1800)
  csrr t0, mstatus
  CHECK(4, t0, 0x1880)

  # 5: software interrupt waits for mie.MSIE and mstatus.MIE
  li tp, 0
  li t0, 1
  sw t0, 0(s0)
  csrsi mstatus, 8       # MIE = 1, MSIE = 0
  NOP4
  CHECK(5, tp, 0)
  csrci mstatus, 8
  csrsi mie, 8           # MIE = 0, MSIE = 1
  NOP4
  CHECK(5, tp, 0)
  csrsi mstatus, 8       # both on
  NOP4
  CHECK(5, tp, 1)
  CHECK(5, s4, 0x80000003)
  CHECK(5, s6, 0x1880)

  # 6: software before timer when both are pending
  csrci mstatus, 8
  li tp, 0
  li t0, 0x88
  csrw mie, t0
  li t0, 1
  sw t0, 0(s0)
  sw t0, 0(s1)
  la t0, first_cause
  sw x0, 0(t0)
  csrsi mstatus, 8
  NOP4
  NOP4
  CHECK(6, tp, 2)
  CHECK(6, s4, 0x80000007)
  la t0, first_cause
  lw t1, 0(t0)
  CHECK(6, t1, 0x80000003)

  # 7: timer interrupt swept over every pipeline position of a loop:
  #    each inst must take effect exactly once
  li s8, 1
sweep:
  li gp, 7
  li tp, 0
  li a0, 0
  li a3, 3
  li t1, 0
  sw x0, 0(s3)
  sw x0, 4(s1)
  lw t0, 0(s2)
  add t0, t0, s8
  sw t0, 0(s1)
sweep_loop:
  addi a0, a0, 1
  lw t1, 0(s3)
  addi t1, t1, 1         # load-use
sweep_sw:
  sw t1, 0(s3)
  csrw mscratch, a0
  csrr a2, mscratch
  bne a2, a0, fail
  beq x0, x0, 2f
  addi a0, a0, 100       # flushed
2:
  addi a0, a0, 1
  addi a3, a3, -1
  bnez a3, sweep_loop
3:
  beqz tp, 3b
  li t2, 1
  bne tp, t2, fail
  li t2, 6
  bne a0, t2, fail
  lw t0, 0(s3)
  li t2, 3
  bne t0, t2, fail
  li t2, 0x80000007
  bne s4, t2, fail
  addi s8, s8, 1
  li t2, 70
  bne s8, t2, sweep

  # 8: the sweep did hit the store, and the killed store wrote nothing
  li gp, 8
  beqz a4, fail
  bnez a5, fail

  li s11, 1              # pass
fail:
  li s10, 1              # done
1: j 1b

  .align 2
handler:
  csrr s4, mcause
  csrr s5, mepc
  csrr s6, mstatus
  lw s7, 0(s3)
  addi tp, tp, 1
  bltz s4, irq
  addi t5, s5, 4         # ecall : return to the next inst
  csrw mepc, t5
  mret
irq:
  la t5, first_cause
  lw t6, 0(t5)
  bnez t6, 1f
  sw s4, 0(t5)
1:
  la t5, sweep_sw
  bne s5, t5, 2f
  addi a4, a4, 1
  sub s9, t1, s7         # memory must still hold the old value (t1 - 1)
  li t6, 1
  beq s9, t6, 2f
  li a5, 1
2:
  andi t5, s4, 15
  li t6, 3
  beq t5, t6, 3f
  sw x0, 0(s1)           # timer : mtimecmp = 0 turns the line off
  sw x0, 4(s1)
  mret
3:
  sw x0, 0(s0)           # software : clear msip
  mret

  .align 2
first_cause:
  .word 0
