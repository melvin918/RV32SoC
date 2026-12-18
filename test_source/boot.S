/* boot.S : reset entry (PC = 0 after rst_i)
 *   1. gp  = __global_pointer$  (for gp-relative .sdata/.sbss access)
 *   2. sp  = __stack_top        (from link.ld, inside RAM)
 *   3. clear .bss               (__bss_start .. __bss_end, word by word)
 *   4. call main
 *   5. main returned -> write 1 to SIM_CTRL (0x0020_0008) -> halt
 */
    .section .text.init, "ax", @progbits
    .globl _start
_start:
    .option push
    .option norelax          /* must not relax 'la gp' into 'addi gp, gp, ..' */
    la   gp, __global_pointer$
    .option pop

    la   sp, __stack_top

    la   t0, __bss_start
    la   t1, __bss_end
1:  bgeu t0, t1, 2f
    sw   zero, 0(t0)
    addi t0, t0, 4
    j    1b
2:
    call main

    li   t0, 0x00200008      /* CTRL_BASE + CTRL_CTRL */
    li   t1, 1
    sw   t1, 0(t0)
3:  j    3b
