# except_test.S : every synchronous exception (run by `make trap`)
#   gp(x3) = current case; x27 = 1 pass, x26 = 1 done
#   handler results: s4 = mcause, s5 = mepc, s6 = mtval, tp = trap count
#   handler returns to s8 if s8 != 0 (bad pc cases), else to mepc + 4
#define EXPECT(n, cause, pc, tval) \
  li gp, n; li t2, 1; bne tp, t2, fail; \
  li t2, cause; bne s4, t2, fail; \
  la t2, pc; bne s5, t2, fail; \
  li t2, tval; bne s6, t2, fail; \
  li tp, 0
#define ILLEGAL(n, code)  7: .word code; EXPECT(n, 2, 7b, code)
#define LEGAL(n, code)    .word code; nop; nop; nop; li gp, n; bnez tp, fail

.globl _start
_start:
  li s10, 0
  li s11, 0
  li tp, 0
  li s8, 0
  li s3, 0x00100000      # RAM scratch
  la t0, handler
  csrw mtvec, t0

  # 1: ebreak / 2: ecall
1: ebreak
  EXPECT(1, 3, 1b, 0)
1: ecall
  EXPECT(2, 11, 1b, 0)

  # 3-16: illegal encodings, mtval = the instruction
  ILLEGAL(3, 0x00000000)
  ILLEGAL(4, 0xFFFFFFFF)
  ILLEGAL(5, 0x02001013)   # slli with funct7 != 0
  ILLEGAL(6, 0x40001033)   # sll with funct7 = 0100000
  ILLEGAL(7, 0x00003003)   # load funct3 = 011 (ld)
  ILLEGAL(8, 0x00003023)   # store funct3 = 011 (sd)
  ILLEGAL(9, 0x00002063)   # branch funct3 = 010
  ILLEGAL(10, 0x00001067)  # jalr funct3 = 001
  ILLEGAL(11, 0x000000F3)  # ecall with rd = x1
  ILLEGAL(12, 0x10200073)  # sret (no S-mode)
  ILLEGAL(13, 0x00004073)  # system funct3 = 100
  ILLEGAL(14, 0x7C0022F3)  # csrr t0, 0x7C0 (no such csr)
  ILLEGAL(15, 0xF1229073)  # csrw marchid, t0 (read-only)
  ILLEGAL(16, 0xC000D073)  # csrwi cycle, 1 (read-only)

  # 17: legal ones must not trap: fence, wfi, csrr marchid, csrr cycle
  LEGAL(17, 0x0FF0000F)
  LEGAL(17, 0x10500073)
  LEGAL(17, 0xF12022F3)
  LEGAL(17, 0xC00022F3)

  # 18: illegal inst writes no register (add-like word with rd = a0)
  li a0, 7
  .word 0x40001533         # sll a0,x0,x0 with bad funct7
  li gp, 18
  li t2, 7
  bne a0, t2, fail
  li tp, 0

  # 19-23: misaligned load, mtval = address, rd unchanged
  li t0, 0x11223344
  sw t0, 0(s3)
  sw t0, 4(s3)
  li a0, 7
1: lw a0, 1(s3)
  EXPECT(19, 4, 1b, 0x00100001)
1: lw a0, 2(s3)
  EXPECT(20, 4, 1b, 0x00100002)
1: lh a0, 1(s3)
  EXPECT(21, 4, 1b, 0x00100001)
1: lhu a0, 3(s3)
  EXPECT(22, 4, 1b, 0x00100003)
  li gp, 23
  li t2, 7
  bne a0, t2, fail
  lh a0, 2(s3)             # aligned: fine
  lb a0, 3(s3)
  bnez tp, fail

  # 24-26: misaligned store, memory unchanged
1: sw x0, 2(s3)
  EXPECT(24, 6, 1b, 0x00100002)
1: sh x0, 3(s3)
  EXPECT(25, 6, 1b, 0x00100003)
  li gp, 26
  lw t1, 0(s3)
  li t2, 0x11223344
  bne t1, t2, fail

  # 27-29: address without a device; it must not alias to RAM
  li s9, 0x40100000
  li a0, 7
1: lw a0, 0(s9)
  EXPECT(27, 5, 1b, 0x40100000)
1: sw x0, 0(s9)
  EXPECT(28, 7, 1b, 0x40100000)
  li gp, 29
  li t2, 7
  bne a0, t2, fail
  lw t1, 0(s3)
  li t2, 0x11223344
  bne t1, t2, fail

  # 30: a bad address in an inst that is not load / store is no fault
  li gp, 30
  li t0, 0x40100001
  addi t0, t0, 0
  add t0, t0, t0
  nop
  nop
  bnez tp, fail

  # 31-33: jump to a misaligned target: mepc = the jump, rd unchanged
  la s7, target + 2
  li a0, 7
1: jalr a0, 0(s7)
  li gp, 31
  li t2, 1
  bne tp, t2, fail
  bnez s4, fail
  la t2, 1b
  bne s5, t2, fail
  bne s6, s7, fail
  li tp, 0
  li gp, 32
  li t2, 7
  bne a0, t2, fail
1: .word 0x00000163        # beq x0,x0,+2 (taken)
  li gp, 33
  li t2, 1
  bne tp, t2, fail
  bnez s4, fail
  la t2, 1b
  bne s5, t2, fail
  addi t2, t2, 2
  bne s6, t2, fail
  li tp, 0
  # 34: not taken: no trap
  .word 0x00001163         # bne x0,x0,+2
  nop
  nop
  nop
  li gp, 34
  bnez tp, fail

  # 35: jump outside RAM: mepc = mtval = the target
  la s8, 1f
  li t0, 0x00200000
  jr t0
1:
  li gp, 35
  li s8, 0
  li t2, 1
  bne tp, t2, fail
  bne s4, t2, fail
  bne s5, t0, fail
  bne s6, t0, fail
  li tp, 0

  # 36: illegal inst behind a taken branch is flushed, no trap
  beq x0, x0, 1f
  .word 0
  .word 0
1:
  nop
  nop
  li gp, 36
  bnez tp, fail

  # 37: two faults back to back: the older one first, both taken
  li a1, 0
  .word 0
  lw a0, 1(s3)
  nop
  li gp, 37
  li t2, 2
  bne tp, t2, fail
  li t2, 4
  bne s4, t2, fail

  # 38-40: the boot rom refuses sw / sh / sb, and nothing reaches RAM address 0
  li tp, 0
  lw s7, 0(x0)
  li s9, 0x20000000
1: sw x0, 0(s9)
  EXPECT(38, 7, 1b, 0x20000000)
1: sh x0, 2(s9)
  EXPECT(39, 7, 1b, 0x20000002)
1: sb x0, 1(s9)
  EXPECT(40, 7, 1b, 0x20000001)
  li gp, 41
  lw t1, 0(x0)
  bne t1, s7, fail

  # 42-43: one word before / after the boot rom is still a fetch fault
  li gp, 42
  li t0, 0x1FFFFFFC
  la s8, 1f
  jr t0
1:
  li t2, 1
  bne tp, t2, fail
  bne s4, t2, fail
  bne s5, t0, fail
  li tp, 0
  li gp, 43
  li t0, 0x20001000
  la s8, 1f
  jr t0
1:
  li s8, 0
  li t2, 1
  bne tp, t2, fail
  bne s4, t2, fail
  bne s5, t0, fail
  li tp, 0

  li s11, 1              # pass
fail:
  li s10, 1              # done
1: j 1b

  .align 2
target:
  j fail
  j fail

  .align 2
handler:
  csrr s4, mcause
  csrr s5, mepc
  csrr s6, mtval
  addi tp, tp, 1
  mv t5, s8
  bnez t5, 1f
  addi t5, s5, 4
1:
  csrw mepc, t5
  mret
