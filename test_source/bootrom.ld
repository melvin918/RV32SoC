/* bootrom.ld : boot program in the boot ROM (0x2000_0000, 4 KiB)
 *   code and constants only: no .data / .bss, because the RAM already holds the main program.
 *   The stack is at the top of RAM; boot.S of the main program sets sp again.
 */
OUTPUT_ARCH("riscv")
ENTRY(_rom_start)

MEMORY
{
    ROM (rx)  : ORIGIN = 0x20000000, LENGTH = 0x1000
    RAM (rwx) : ORIGIN = 0x00000000, LENGTH = 0x00200000
}

SECTIONS
{
    .text : {
        *(.text.init)
        *(.text .text.*)
        *(.rodata .rodata.* .srodata .srodata.*)
        . = ALIGN(4);
    } > ROM

    .data : { *(.data .data.* .sdata .sdata.*) } > RAM
    .bss (NOLOAD) : { *(.bss .bss.* .sbss .sbss.* COMMON) } > RAM
    ASSERT(SIZEOF(.data) + SIZEOF(.bss) == 0, "boot ROM program must not have global variables")

    __rom_stack_top = ORIGIN(RAM) + LENGTH(RAM) - 16;

    /DISCARD/ : { *(.eh_frame .eh_frame_hdr .comment .note .note.*) }
}
