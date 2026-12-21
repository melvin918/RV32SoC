# clint_test.S : CLINT access through the bus (no interrupt taken yet)
#   gp(x3) = current case; x27 = 1 pass, x26 = 1 done
.globl _start
_start:
  li s0, 0x02000000      # msip
  li s1, 0x02004000      # mtimecmp lo / hi
  li s2, 0x0200BFF8      # mtime lo / hi
  li s3, 0x00100000      # RAM scratch
  li s10, 0
  li s11, 0

  # 1: msip keeps only bit 0
  li gp, 1
  li t0, -1
  sw t0, 0(s0)
  lw t1, 0(s0)
  li t2, 1
  bne t1, t2, fail
  sw x0, 0(s0)
  lw t1, 0(s0)
  bnez t1, fail

  # 2: mtimecmp lo / hi are independent
  li gp, 2
  li t0, 0x12345678
  li t1, 0x0ABCDEF0
  sw t0, 0(s1)
  sw t1, 4(s1)
  lw t2, 0(s1)
  lw t3, 4(s1)
  bne t2, t0, fail
  bne t3, t1, fail

  # 3: sb is read-modify-write, needs a combinational read
  li gp, 3
  li t0, 0xAA
  sb t0, 1(s1)
  lw t1, 0(s1)
  li t2, 0x1234AA78
  bne t1, t2, fail

  # 4: mtime +1 per clk (9 instructions apart)
  li gp, 4
  lw t0, 0(s2)
  .rept 8
  nop
  .endr
  lw t1, 0(s2)
  sub t1, t1, t0
  li t2, 9
  bne t1, t2, fail

  # 5: stores to RAM / msip / mtimecmp do not pause mtime
  li gp, 5
  lw t0, 0(s2)
  .rept 4
  sw x0, 0(s3)
  .endr
  sw x0, 0(s0)
  sw x0, 0(s0)
  sw x0, 0(s1)
  sw x0, 4(s1)
  lw t1, 0(s2)
  sub t1, t1, t0
  bne t1, t2, fail

  # 6: mtime is writable, carry goes lo -> hi
  li gp, 6
  li t0, -4
  sw x0, 4(s2)
  sw t0, 0(s2)
  .rept 8
  nop
  .endr
  lw t1, 4(s2)
  li t2, 1
  bne t1, t2, fail

  # 7: CLINT accesses do not alias RAM offset 0
  li gp, 7
  lw t0, 0(x0)
  li t1, 1
  sw t1, 0(s0)
  lw t2, 0(x0)
  sw x0, 0(s0)
  bne t0, t2, fail

  li s11, 1              # pass
fail:
  li s10, 1              # done
1: j 1b
