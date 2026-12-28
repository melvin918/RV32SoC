# dcache_test.S : D-cache inside the SoC (run by `make dcache`, also passes without cache)
#   gp = case, x26 = done, x27 = pass. Addresses 4096 bytes apart share one line slot.
.globl _start
_start:
  li x26, 0
  li x27, 0
  la t0, handler
  csrw mtvec, t0
  li s0, 0x00100000      # A
  li s1, 0x00101000      # B, evicts A
  li s2, 0x00102000      # C, evicts both
  # 1: dirty lines survive eviction, byte / half stores merge
  li gp, 1
  li t0, 0x11223344
  sw t0, 0(s0)
  li t1, 0x55667788
  sw t1, 0(s1)
  li t2, 0xAA
  sb t2, 1(s0)
  li t2, 0xBBCC
  sh t2, 2(s1)
  lw t3, 0(s2)
  lw t4, 0(s0)
  li t5, 0x1122AA44
  bne t4, t5, fail
  lw t4, 0(s1)
  li t5, 0xBBCC7788
  bne t4, t5, fail
  # 2: load-use right after a miss, and a miss right after a taken branch
  li gp, 2
  lw t0, 0(s0)
  addi t0, t0, 1
  li t5, 0x1122AA45
  bne t0, t5, fail
  lw t0, 0(s1)
  beq x0, x0, 1f
  j fail
1: lw t1, 0(s0)
  add t0, t0, t1
  li t5, 0xCCEF21CC      # BBCC7788 + 1122AA44
  bne t0, t5, fail
  # 3: minstret counts every inst once although the pipeline freezes
  li gp, 3
  li a0, 20
  csrr t0, minstret
1: lw t1, 0(s0)
  sw a0, 4(s1)
  lw t1, 0(s2)
  addi a0, a0, -1
  bnez a0, 1b
  csrr t1, minstret
  sub t1, t1, t0
  li t2, 101
  bne t1, t2, fail
  # 4: MMIO is never cached: mtime moves on
  li gp, 4
  li s4, 0x0200BFF8
  lw t0, 0(s4)
  lw t1, 0(s4)
  beq t0, t1, fail
  # 5: timer interrupt at every offset around misses, write backs and a store:
  #    each round adds 1 to a counter in memory exactly once
  li gp, 5
  li s3, 0x02004000
  li t0, -1
  sw t0, 4(s3)
  li t0, 0x80
  csrw mie, t0
  sw x0, 8(s0)
  li s5, 0
2: li s6, 0
  lw t0, 0(s4)
  add t0, t0, s5
  sw t0, 0(s3)
  csrsi mstatus, 8
  sw x0, 4(s3)
  lw t0, 8(s0)           # dirty A <-> dirty B <-> dirty C
  addi t0, t0, 1
  sw t0, 8(s0)
  sw t0, 8(s1)
  sw t0, 8(s2)
  lw t1, 8(s1)
  bne t0, t1, fail
4: beqz s6, 4b
  csrci mstatus, 8
  li t2, 1
  bne s6, t2, fail
  addi s5, s5, 1
  lw t0, 8(s0)
  bne t0, s5, fail
  li t2, 200
  bne s5, t2, 2b
  # 6: fence.i makes new code visible (it is in a dirty line)
  li gp, 6
  li s0, 20
  la s1, patch
1: slli t0, s0, 20
  addi t0, t0, 0x513
  sw t0, 0(s1)
  fence.i
  jal ra, patch
  bne a0, s0, fail
  addi s0, s0, -1
  bnez s0, 1b
  li x27, 1
fail:
  li x26, 1
1: j 1b
  .balign 4
handler:                 # uses memory in the same slot (D evicts A / B / C)
  csrr t3, mcause
  li t4, 0x80000007
  bne t3, t4, fail
  li t3, -1
  sw t3, 4(s3)
  li t4, 0x00103000
  sw t3, 8(t4)
  addi s6, s6, 1
  mret
  .balign 16
patch:
  addi a0, x0, 0
  ret
