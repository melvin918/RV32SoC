# console_test.S : console MMIO + bus response-select check
#   expect: prints "A\n", x11 = 12345678, x12 = 12340a78, [HALT]
.globl _start
_start:
  li t0, 0x00200004      # CHAR_OUT
  li t1, 0x00100000      # a RAM word
  li t2, 0x12345678
  sw t2, 0(t1)
  li a0, 'A'
  sb a0, 0(t0)           # store to console
  lw a1, 0(t1)           # RAM load right after   -> a1(x11) = 12345678
  li a0, '\n'
  sb a0, 0(t0)           # store to console
  sb a0, 1(t1)           # RAM byte store right after (read-modify-write)
  lw a2, 0(t1)           #                         -> a2(x12) = 12340a78
  li t3, 0x00200008      # SIM_CTRL
  li a3, 1
  sw a3, 0(t3)           # request halt
1: j 1b
