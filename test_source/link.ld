/* link.ld : single 2 MiB RAM at 0x0000_0000 (code + data + stack)
 *
 *   0x0000_0000  .text   (.text.init = boot.S first -> PC reset 0)
 *                .rodata
 *                .data / .sdata          <- end of .bin image
 *                .bss  / .sbss (NOLOAD, cleared by boot.S)
 *                ... free ...
 *   0x001F_FFF0  __stack_top (sp start, grows down)
 *   0x001F_FFFF  last RAM byte
 *   0x0020_0000  console MMIO  (never touched by the stack)
 */
OUTPUT_ARCH("riscv")
ENTRY(_start)

MEMORY
{
    RAM (rwx) : ORIGIN = 0x00000000, LENGTH = 0x00200000   /* 2 MiB */
}

STACK_SIZE = 0x4000;    /* 16 KiB reserved, checked by ASSERT below */

SECTIONS
{
    .text : {
        *(.text.init)
        *(.text .text.*)
    } > RAM

    .rodata : ALIGN(4) {
        *(.rodata .rodata.*)
        *(.srodata .srodata.*)
    } > RAM

    .data : ALIGN(4) {
        *(.data .data.*)
        __global_pointer$ = . + 0x800;
        *(.sdata .sdata.*)
        . = ALIGN(4);           /* .bin length stays a multiple of 4 */
    } > RAM

    .bss (NOLOAD) : ALIGN(4) {
        __bss_start = .;
        *(.sbss .sbss.*)
        *(.bss .bss.*)
        *(COMMON)
        . = ALIGN(4);
        __bss_end = .;
    } > RAM

    /* top of RAM minus 16: sp stays 16-byte aligned (ilp32 ABI) and
     * strictly below 0x0020_0000                                       */
    __stack_top = ORIGIN(RAM) + LENGTH(RAM) - 16;

    ASSERT(__bss_end + STACK_SIZE <= __stack_top, "RAM overflow: no room for stack")

    /DISCARD/ : { *(.eh_frame .eh_frame_hdr .comment .note .note.*) }
}
