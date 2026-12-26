# csr_test.S : Zicsr (CSRRW/RS/RC/RWI/RSI/RCI) + CSR hazard check
#   pass : x26 = 1, x27 = 1
#   fail : x26 = 1, x27 = 0, gp(x3) = failing case number
#   (do not use x3 / x26 / x27 as temp registers)
#
#   case  1- 6 : (a) function of each instruction (nop-separated, no hazard)
#   case  7- 8 : (b) rs1 == x0 / uimm == 0 -> read only, value unchanged
#                    (csr_we == 0 itself is checked by tb_exe_system_type.v)
#   case  9-13 : (c) MEM->EXE forward (back-to-back) / WB->EXE bypass (1 gap)
#   case 14-16 : (d) write to read-only marchid then read right after -> 22
#   case 17-18 :     rd of csr inst forwarded to next inst / load-use stall on rs1
#   case 19-23 :     minstret counts retired insts only (no bubble / flushed inst), mcycle > minstret
#   case 28-33 :     mcycle / minstret writable, minstret exact (old insts in MEM / WB counted)
#   case 24-27 :     fixed bits of mstatus / mepc, mip read-only and driven by CLINT

#define NOP3  nop; nop; nop
#define CHECK(n, reg, val)  li gp, n; li t6, val; bne reg, t6, fail

.section .text
.globl _start
_start:
    li   x26, 0
    li   x27, 0

    # ---------------- (a) function ----------------
    # 1: CSRRW  rd = old, csr = rs1
    li    t0, 0xF0
    csrrw x0, mscratch, t0
    NOP3
    li    t1, 0x0F
    csrrw a0, mscratch, t1
    NOP3
    CHECK(1, a0, 0xF0)
    csrrs a1, mscratch, x0
    CHECK(1, a1, 0x0F)

    # 2: CSRRS  rd = old, csr = old | rs1      (0x0F | 0xF0 = 0xFF)
    li    t1, 0xF0
    csrrs a0, mscratch, t1
    NOP3
    CHECK(2, a0, 0x0F)
    csrrs a1, mscratch, x0
    CHECK(2, a1, 0xFF)

    # 3: CSRRC  rd = old, csr = old & ~rs1     (0xFF & ~0x0F = 0xF0)
    li    t1, 0x0F
    csrrc a0, mscratch, t1
    NOP3
    CHECK(3, a0, 0xFF)
    csrrs a1, mscratch, x0
    CHECK(3, a1, 0xF0)

    # 4: CSRRWI rd = old, csr = uimm
    csrrwi a0, mscratch, 0x15
    NOP3
    CHECK(4, a0, 0xF0)
    csrrs a1, mscratch, x0
    CHECK(4, a1, 0x15)

    # 5: CSRRSI csr = old | uimm               (0x15 | 0x0A = 0x1F)
    csrrsi a0, mscratch, 0x0A
    NOP3
    CHECK(5, a0, 0x15)
    csrrs a1, mscratch, x0
    CHECK(5, a1, 0x1F)

    # 6: CSRRCI csr = old & ~uimm              (0x1F & ~0x05 = 0x1A)
    csrrci a0, mscratch, 0x05
    NOP3
    CHECK(6, a0, 0x1F)
    csrrs a1, mscratch, x0
    CHECK(6, a1, 0x1A)

    # ---------------- (b) read only forms ----------------
    # 7: CSRRS/CSRRC with rs1 = x0 : rd = csr, csr unchanged
    li    t0, 0x5A58
    csrrw x0, mtvec, t0
    NOP3
    csrrs a0, mtvec, x0
    csrrc a1, mtvec, x0
    NOP3
    csrrs a2, mtvec, x0
    CHECK(7, a0, 0x5A58)
    CHECK(7, a1, 0x5A58)
    CHECK(7, a2, 0x5A58)

    # 8: CSRRSI/CSRRCI with uimm = 0 : rd = csr, csr unchanged
    csrrsi a0, mtvec, 0
    csrrci a1, mtvec, 0
    NOP3
    csrrs a2, mtvec, x0
    CHECK(8, a0, 0x5A58)
    CHECK(8, a1, 0x5A58)
    CHECK(8, a2, 0x5A58)

    # ---------------- (c) csr data hazards ----------------
    # 9: MEM->EXE : write then read, back-to-back
    li    t0, 0x11
    li    t1, 0x22
    csrrw x0, mscratch, t0
    csrrw a0, mscratch, t1
    CHECK(9, a0, 0x11)

    # 10: WB->EXE : 1 instruction gap
    li    t0, 0x33
    csrrw x0, mscratch, t0
    nop
    csrrs a0, mscratch, x0
    CHECK(10, a0, 0x33)

    # 11: back-to-back read-modify-write chain (wdata from forwarded rdata)
    #     0x33 | 0x0C = 0x3F ; 0x3F & ~0x03 = 0x3C ; 0x3C | 0x40 = 0x7C
    li     t1, 0x40
    csrrsi x0, mscratch, 0x0C
    csrrci x0, mscratch, 0x03
    csrrs  a0, mscratch, t1
    csrrs  a1, mscratch, x0
    CHECK(11, a0, 0x3C)
    CHECK(11, a1, 0x7C)

    # 12: MEM and WB both hit same csr -> newest (MEM) wins
    csrrwi x0, mscratch, 1
    csrrwi x0, mscratch, 2
    csrrs  a0, mscratch, x0
    CHECK(12, a0, 2)

    # 13: different csr in MEM must not be forwarded
    li    t0, 0x77
    csrrw x0, mscratch, t0
    csrrs a0, mtvec, x0
    CHECK(13, a0, 0x5A58)

    # ---------------- (d) read-only csr ----------------
    # writing a read-only csr is an illegal inst: the handler counts and skips it
    la    t0, skip_inst
    csrrw x0, mtvec, t0
    li    t4, 0

    # 14: write marchid, read back-to-back -> still 22
    li    t0, 0x99
    csrrw x0, marchid, t0
    csrrs a0, marchid, x0
    CHECK(14, a0, 22)

    # 15: write marchid, read with 1 gap -> still 22, 2 traps so far
    csrrw x0, marchid, t0
    nop
    csrrs a0, marchid, x0
    CHECK(15, a0, 22)
    CHECK(15, t4, 2)

    # 16: immediate form on read-only misa (RV32IM -> 0x40001100)
    csrrwi a0, misa, 0x1F
    csrrs  a1, misa, x0
    li     t6, 0x40001100
    li     gp, 16
    bne    a0, t6, fail
    bne    a1, t6, fail

    # ---------------- gpr hazards around csr inst ----------------
    # 17: rd of csr inst used by the very next instruction
    li    t0, 0x100
    csrrw x0, mscratch, t0
    NOP3
    csrrs a0, mscratch, x0
    addi  a1, a0, 1
    CHECK(17, a1, 0x101)

    # 18: load-use on rs1 of CSRRS (needs stall)
    li    t2, 0x00100000
    li    t0, 0x0F00
    sw    t0, 0(t2)
    csrrwi x0, mscratch, 0
    lw    t1, 0(t2)
    csrrs x0, mscratch, t1
    NOP3
    csrrs a0, mscratch, x0
    CHECK(18, a0, 0x0F00)

    # ---------------- minstret / mcycle ----------------
    # read point = csrrs in EXE; it sees insts up to 3 before it retired.
    # NOP3 before every read point keeps the window aligned, so
    #   minstret delta = number of instructions from read A to read B (A included)
    #   mcycle   delta = that + bubble / flush cycles
    # 19: straight line + hand-written nop : every one counted
    NOP3
    csrrs s0, minstret, x0
    csrrs s1, mcycle, x0
    addi  t0, x0, 1
    nop
    addi  t0, t0, 1
    nop
    NOP3
    csrrs s2, minstret, x0          # A..B = 2 + 4 + 3 = 9
    csrrs s3, mcycle, x0
    sub   a0, s2, s0
    sub   a1, s3, s1
    CHECK(19, a0, 9)
    CHECK(19, a1, 9)                # no stall -> mcycle delta == minstret delta

    # 20: load-use stall : bubble not counted, mcycle +1
    li    t2, 0x00100000
    NOP3
    csrrs s0, minstret, x0
    csrrs s1, mcycle, x0
    lw    t1, 0(t2)
    addi  t3, t1, 1                 # depends on lw -> 1 bubble
    NOP3
    csrrs s2, minstret, x0          # A..B = 2 + 2 + 3 = 7
    csrrs s3, mcycle, x0
    sub   a0, s2, s0
    sub   a1, s3, s1
    CHECK(20, a0, 7)
    CHECK(20, a1, 8)

    # 21: taken branch : 2 flushed insts not counted, mcycle +2
    li    t5, 0
    NOP3
    csrrs s0, minstret, x0
    csrrs s1, mcycle, x0
    beq   x0, x0, 1f
    li    t5, 0xBAD                 # flushed
    li    t5, 0xBAD                 # flushed
1:
    NOP3
    csrrs s2, minstret, x0          # A..B = 2 + 1 + 3 = 6
    csrrs s3, mcycle, x0
    sub   a0, s2, s0
    sub   a1, s3, s1
    CHECK(21, t5, 0)
    CHECK(21, a0, 6)
    CHECK(21, a1, 8)

    # 22: jal : same 2-cycle flush
    NOP3
    csrrs s0, minstret, x0
    csrrs s1, mcycle, x0
    jal   x0, 2f
    li    t5, 0xBAD                 # flushed
    li    t5, 0xBAD                 # flushed
2:
    NOP3
    csrrs s2, minstret, x0
    csrrs s3, mcycle, x0
    sub   a0, s2, s0
    sub   a1, s3, s1
    CHECK(22, t5, 0)
    CHECK(22, a0, 6)
    CHECK(22, a1, 8)

    # 23: whole program : minstret > 0 and mcycle > minstret
    csrrs a0, minstret, x0
    csrrs a1, mcycle, x0
    li    gp, 23
    beq   a0, x0, fail
    bgeu  a0, a1, fail

    # ---------------- fixed bits / read-only mip ----------------
    # 24: mstatus : MPP always 11, only MIE / MPIE writable (MEM fwd, WB bypass, stored)
    li    t0, -1
    csrrw x0, mstatus, t0
    csrrs a0, mstatus, x0
    csrrs a1, mstatus, x0
    NOP3
    csrrw a2, mstatus, x0
    csrrs a3, mstatus, x0
    CHECK(24, a0, 0x1888)
    CHECK(24, a1, 0x1888)
    CHECK(24, a2, 0x1888)
    CHECK(24, a3, 0x1800)

    # 25: mepc : always 4-byte aligned
    li    t0, 0x12345677
    csrrw x0, mepc, t0
    csrrs a0, mepc, x0
    csrrs a1, mepc, x0
    NOP3
    csrrs a2, mepc, x0
    CHECK(25, a0, 0x12345674)
    CHECK(25, a1, 0x12345674)
    CHECK(25, a2, 0x12345674)

    # 26: mip : software write ignored
    li    t0, -1
    csrrw x0, mip, t0
    csrrs a0, mip, x0
    csrrs a1, mip, x0
    NOP3
    csrrs a2, mip, x0
    CHECK(26, a0, 0)
    CHECK(26, a1, 0)
    CHECK(26, a2, 0)

    # 27: mip follows the CLINT lines (mie = 0, so no interrupt can be taken)
    li    t1, 0x02000000            # msip
    li    t2, 0x02004000            # mtimecmp
    li    t0, 1
    sw    t0, 0(t1)
    NOP3
    csrrs a0, mip, x0               # MSIP
    sw    t0, 0(t2)                 # mtimecmp = 1, already in the past
    NOP3
    csrrs a1, mip, x0               # MSIP + MTIP
    sw    x0, 0(t1)
    sw    x0, 0(t2)
    NOP3
    csrrs a2, mip, x0
    CHECK(27, a0, 0x008)
    CHECK(27, a1, 0x088)
    CHECK(27, a2, 0)

    # ---------------- writable / exact counters ----------------
    # 28: k insts between the write and the read -> minstret = k exactly
    csrrw x0, minstret, x0
    csrrs a0, minstret, x0          # k = 0
    csrrs a1, minstret, x0          # k = 1
    csrrs a2, minstret, x0
    csrrs a3, minstret, x0
    csrrs a4, minstret, x0
    CHECK(28, a0, 0)
    CHECK(28, a1, 1)
    CHECK(28, a2, 2)
    CHECK(28, a3, 3)
    CHECK(28, a4, 4)

    # 29: bubbles and flushed insts are not counted
    li    t2, 0x00100000
    csrrw x0, minstret, x0
    lw    t1, 0(t2)
    addi  t3, t1, 1                 # 1 bubble
    beq   x0, x0, 1f
    nop
    nop
1:
    csrrs a0, minstret, x0
    CHECK(29, a0, 3)

    # 30: an inst that traps does not retire, the 5 handler insts do
    csrrw x0, minstret, x0
    csrrw x0, marchid, x0
    csrrs a0, minstret, x0
    CHECK(30, a0, 5)

    # 31: carry into minstreth; instret / instreth show the same counter
    li    t0, -1
    li    t1, 7
    csrrw x0, minstreth, t1
    csrrw x0, minstret, t0
    csrrs a0, instret, x0           # right after the write (0xB02 -> 0xC02)
    csrrs a1, instret, x0
    csrrs a2, instreth, x0
    csrrs a3, minstreth, x0
    CHECK(31, a0, -1)
    CHECK(31, a1, 0)
    CHECK(31, a2, 8)
    CHECK(31, a3, 8)

    # 32: mcycle writable, visible at once, then keeps counting
    li    t0, 0x1000
    csrrw x0, mcycle, t0
    csrrs a0, mcycle, x0
    csrrw x0, mcycle, t0
    csrrs a1, cycle, x0
    csrrw x0, mcycle, t0
    nop
    csrrs a2, mcycle, x0
    csrrs a3, mcycle, x0
    csrrs a4, mcycle, x0
    csrrs a5, mcycle, x0
    CHECK(32, a0, 0x1000)
    CHECK(32, a1, 0x1000)
    CHECK(32, a2, 0x1000)
    sub   a5, a5, a4
    CHECK(32, a5, 1)

    # 33: carry into mcycleh
    li    t0, -2
    li    t1, 5
    csrrw x0, mcycleh, t1
    csrrw x0, mcycle, t0
    NOP3
    NOP3
    csrrs a0, mcycleh, x0
    csrrs a1, cycleh, x0
    CHECK(33, a0, 6)
    CHECK(33, a1, 6)

pass:
    li   x27, 1
fail:
    li   x26, 1
end:
    j end

    .align 2
skip_inst:
    csrrs t5, mepc, x0
    addi  t5, t5, 4
    csrrw x0, mepc, t5
    addi  t4, t4, 1
    mret
