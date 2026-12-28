/* bootrom_start.S : first code after reset when REBOOT_ADDR = 0x2000_0000 */
    .section .text.init, "ax", @progbits
    .globl _rom_start
_rom_start:
    la   sp, __rom_stack_top
    call rom_main                /* returns 1 = all checks passed */
    beqz a0, 1f

    csrw mtvec, zero             /* hand over with the reset value */
    fence.i
    jr   zero                    /* main program: boot.S at RAM address 0 */

1:  li   t0, 0x00200008          /* failed: stop the simulation */
    li   t1, 1
    sw   t1, 0(t0)
2:  j    2b

/* void try_store(uint32_t addr, int size, struct trap_info *t)
 *   one store of 1 / 2 / 4 bytes; every trap is written to t and the store is skipped */
    .text
    .globl try_store
try_store:
    la   t0, 9f
    csrw mtvec, t0
    sw   zero, 0(a2)
    li   t1, 0x5A5A5A5A
    li   t2, 2
    blt  a1, t2, 1f
    beq  a1, t2, 2f
    la   t3, 4f
    sw   t3, 16(a2)
4:  sw   t1, 0(a0)
    ret
2:  la   t3, 5f
    sw   t3, 16(a2)
5:  sh   t1, 0(a0)
    ret
1:  la   t3, 6f
    sw   t3, 16(a2)
6:  sb   t1, 0(a0)
    ret

    .balign 4
9:  lw   t0, 0(a2)
    addi t0, t0, 1
    sw   t0, 0(a2)
    csrr t0, mcause
    sw   t0, 4(a2)
    csrr t0, mtval
    sw   t0, 8(a2)
    csrr t0, mepc
    sw   t0, 12(a2)
    addi t0, t0, 4
    csrw mepc, t0
    mret
