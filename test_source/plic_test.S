# plic_test.S : external interrupts through the PLIC (run by `make plic`)
#   source 1 = gpio : s9(x25) bit 1 drives pin 0 (tb.cpp --ext-irq)
#   source 2 = timer: one shot with PERIOD = 0, fires when CTRL = 7 is written
#   source 3 = uart : IE = 1 -> "ready to send" interrupt, fires at once
#   source 4 = i2c  : IE = 1, a STOP command -> DONE interrupt
#   gp(x3) = current case; x27 = 1 pass, x26 = 1 done
#   handler: s4 = last mcause, tp = trap count, a6 = log (4 bits per trap)
#     log value: 1 ~ 4 = external source id, 0xA = software, 0xB = timer
#define NOP4  nop; nop; nop; nop
#define NOP16 NOP4; NOP4; NOP4; NOP4
#define CHECK(n, reg, val)  li gp, n; li t2, val; bne reg, t2, fail

.globl _start
_start:
  li s0, 0x02000000      # msip
  li s1, 0x02004000      # mtimecmp
  li s2, 0x0200BFF8      # mtime
  li s3, 0x0C000000      # plic priority
  li s6, 0x0C002000      # plic enable
  li s7, 0x0C200000      # plic threshold, +4 claim
  li s9, 0
  li s10, 0
  li s11, 0
  li tp, 0
  li a6, 0
  li a7, 0               # timer hits on the claim load
  la t0, handler
  csrw mtvec, t0
  li t0, 0x10000000      # gpio pin 0: high level interrupt (TYPE = 0 after reset)
  li t1, 1
  sw t1, 12(t0)          # IE
  li s5, 0x10001000      # timer
  sw x0, 8(s5)           # PERIOD

  # 1: registers through the bus
  li t0, 3
  sw t0, 4(s3)
  li t0, 5
  sw t0, 8(s3)
  li t0, 3
  sw t0, 12(s3)
  li t0, -1
  sw t0, 0(s6)
  lw a0, 8(s3)
  CHECK(1, a0, 5)
  lw a0, 0(s6)
  CHECK(1, a0, 0x1E)
  lw a0, 0(s3)
  CHECK(1, a0, 0)

  # 2: one source, once
  li t0, 0x888
  csrw mie, t0
  csrsi mstatus, 8
  li t0, 0x10002008      # source 3: uart ready to send, fires at once
  li t1, 1
  sw t1, 0(t0)
  NOP16
  NOP16
  CHECK(2, tp, 1)
  CHECK(2, a6, 3)
  CHECK(2, s4, 0x8000000B)

  # 3: three together: priority 5 first, then equal priority -> small id
  li tp, 0
  li a6, 0
  csrci mstatus, 8       # all three are pending before the cpu looks
  li t0, 7
  sw t0, 0(s5)           # source 2: one shot timer, fires at once
  li t0, 0x10002008      # source 3
  li t1, 1
  sw t1, 0(t0)
  li s9, 0x2             # source 1
  NOP16
  csrsi mstatus, 8
  NOP16
  NOP16
  NOP16
  NOP16
  NOP16
  CHECK(3, tp, 3)
  CHECK(3, a6, 0x213)

  # 4: priority must be > threshold; lowering it lets the irq through
  li tp, 0
  li a6, 0
  li t0, 3
  sw t0, 0(s7)
  li s9, 0x2             # source 1, priority 3
  NOP16
  CHECK(4, tp, 0)
  sw x0, 0(s7)
  NOP16
  NOP16
  CHECK(4, a6, 1)

  # 5: disabled source, and priority 0 source (4), stay silent
  li tp, 0
  li t0, 0x1C
  sw t0, 0(s6)
  li t0, 0x10003000      # source 4 (priority 0): i2c, DONE after a STOP command
  li t1, 3
  sw t1, 16(t0)          # DIV
  li t1, 1
  sw t1, 12(t0)          # IE
  li t1, 2
  sw t1, 4(t0)           # CMD = STOP
  li s9, 0x2             # source 1 (disabled)
  NOP16
  NOP16
  CHECK(5, tp, 0)
  li t0, 0x0C001000      # source 4 is pending, only its priority keeps it quiet
  lw t0, 0(t0)
  andi t0, t0, 0x10
  CHECK(5, t0, 0x10)
  li s9, 0
  csrci mstatus, 8
  NOP4                   # pin 0 is low now: clear the latched gpio IP
  li t0, 0x10000010
  li t1, 1
  sw t1, 0(t0)
  li t0, 0x10003000      # i2c: clear DONE
  li t1, 4
  sw t1, 8(t0)
  li t0, 0x1E            # drain what is still pending in the plic
  sw t0, 0(s6)
  li t0, 1
  sw t0, 16(s3)
5:
  lw t0, 4(s7)
  sw t0, 4(s7)
  bnez t0, 5b

  # 6: cpu priority: external > software > timer
  li tp, 0
  li a6, 0
  li t0, 1
  sw t0, 0(s0)
  sw t0, 0(s1)
  li t0, 7
  sw t0, 0(s5)           # source 2: one shot timer, fires at once
  NOP4
  csrsi mstatus, 8
  NOP16
  NOP16
  NOP16
  NOP16
  CHECK(6, a6, 0x2AB)

  # 7: polled claim swept by a timer interrupt: a claim load that is killed
  #    must not take the interrupt out of the plic
  li t0, 0x80
  csrw mie, t0           # timer only
  li s8, 1
sweep:
  li tp, 0
  li t0, 7
  sw t0, 0(s5)           # source 2: one shot timer, fires at once
  NOP4
  lw t0, 0(s2)
  add t0, t0, s8
  sw t0, 0(s1)
  NOP4
claim_pc:
  lw a0, 4(s7)
  NOP4
7:
  beqz tp, 7b
  li gp, 7
  li t2, 2
  bne a0, t2, fail
  li t2, 1
  bne tp, t2, fail
  li t0, 1
  sw t0, 16(s5)          # clear the timer IP
  sw a0, 4(s7)
  addi s8, s8, 1
  li t2, 24
  bne s8, t2, sweep
  li gp, 8               # 8: the sweep really hit the claim load
  beqz a7, fail

  li s11, 1              # pass
fail:
  li s10, 1              # done
1: j 1b

  .align 2
handler:
  csrr s4, mcause
  addi tp, tp, 1
  slli a6, a6, 4
  andi t5, s4, 15
  li t6, 11
  beq t5, t6, h_external
  li t6, 3
  beq t5, t6, h_software
  sw x0, 0(s1)           # timer off
  ori a6, a6, 0xB
  csrr t5, mepc
  la t6, claim_pc
  bne t5, t6, 1f
  addi a7, a7, 1
1:
  mret
h_software:
  sw x0, 0(s0)
  ori a6, a6, 0xA
  mret
h_external:
  lw t5, 4(s7)           # claim
  or a6, a6, t5
  li t6, 1
  sll t6, t6, t5
  not t6, t6
  and s9, s9, t6         # serve the device: its line goes low
  NOP4
  li t6, 1
  bne t5, t6, 2f
  li t6, 0x10000010      # source 1: clear the gpio IP before complete
  sw t5, 0(t6)
2:
  li t6, 2
  bne t5, t6, 3f
  li t6, 1
  sw t6, 16(s5)          # source 2: clear the timer IP before complete
3:
  li t6, 3
  bne t5, t6, 4f
  li t6, 0x10002008      # source 3: uart IE = 0 before complete
  sw x0, 0(t6)
4:
  sw t5, 4(s7)           # complete
  mret
