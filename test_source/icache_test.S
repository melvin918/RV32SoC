# icache_test.S : I-cache inside the SoC (run by `make icache`, also passes without cache)
#   gp(x3) = current case; x27 = 1 pass, x26 = 1 done
#   code 4096 bytes apart shares one cache line slot, so "ping" and "pong" evict each other
.globl _start
_start:
  li x26, 0
  li x27, 0
  la t0, handler
  csrw mtvec, t0

  # 1: miss bubbles are not counted as instructions (straight line)
  li gp, 1
  csrr t0, minstret
  .rept 40
  nop
  .endr
  csrr t1, minstret
  sub t1, t1, t0
  li t2, 41
  bne t1, t2, fail

  # 2: two lines that evict each other, 50 rounds, 6 insts per round
  li gp, 2
  li a0, 0
  li a1, 50
  li a2, 0
  csrr t0, minstret
  j ping
back:
  csrr t1, minstret
  sub t1, t1, t0
  li t2, 302             # first csrr + j ping + 50 * 6
  bne t1, t2, fail
  li t2, 150
  bne a2, t2, fail

  # 3: new code + fence.i, 20 times. The old line is in the cache
  li gp, 3
  li s0, 20
  la s1, patch
  li s2, 0x00000513      # addi a0, x0, 0  (imm = bits 31:20)
1:
  slli t0, s0, 20
  or t0, t0, s2
  sw t0, 0(s1)
  fence.i
  jal ra, patch
  bne a0, s0, fail
  addi s0, s0, -1
  bnez s0, 1b

  # 4: timer interrupt at every clk offset while each jump misses:
  #    nothing lost, nothing done twice, mepc is right
  li gp, 4
  li s3, 0x02004000      # mtimecmp
  li s4, 0x0200BFF8      # mtime
  li t0, -1
  sw t0, 4(s3)
  li t0, 0x80
  csrw mie, t0
  li s5, 0               # offset
2:
  li a0, 0
  li a1, 6
  li a2, 0
  li s6, 0               # interrupts seen
  csrsi mstatus, 8
  lw t0, 0(s4)
  add t0, t0, s5
  sw t0, 0(s3)
  sw x0, 4(s3)           # armed
  la s7, 3f
  j ping2
3:
  li t2, 18
  bne a2, t2, fail
4: beqz s6, 4b           # short offsets come in the loop, long ones here
  csrci mstatus, 8
  li t2, 1
  bne s6, t2, fail
  addi s5, s5, 1
  li t2, 150
  bne s5, t2, 2b

  li x27, 1
fail:
  li x26, 1
1: j 1b

  .balign 4
handler:                 # once per interrupt: disarm
  csrr t3, mcause
  li t4, 0x80000007
  bne t3, t4, fail
  li t3, -1
  sw t3, 4(s3)
  addi s6, s6, 1
  mret

  .balign 16
patch:
  addi a0, x0, 0
  ret

  .balign 4096
ping:                    # 3 insts here, 3 in pong (the target is too far for bne)
  addi a0, a0, 1
  addi a2, a2, 1
  j pong
  .balign 64
ping2:
  addi a0, a0, 1
  addi a2, a2, 1
  j pong2

  .balign 4096
pong:
  addi a2, a2, 2
  beq a0, a1, 1f
  j ping
1:
  j back
  .balign 64
pong2:
  addi a2, a2, 2
  beq a0, a1, 1f
  j ping2
1:
  jr s7
