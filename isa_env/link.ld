/* Minimal linker script for riscv-tests on this SoC
 * - memory starts at 0x0 (MEM_OFFSET), 2MB (MEM_SIZE)
 * - no .tohost section (no ecall / host interface)
 */
OUTPUT_ARCH( "riscv" )
ENTRY(_start)

SECTIONS
{
  . = 0x0;
  .text.init : { *(.text.init) }   /* _start, from RVTEST_CODE_BEGIN */
  .text      : { *(.text) }
  . = ALIGN(0x100);
  .data      : { *(.data) }        /* test data for load/store tests */
  .bss       : { *(.bss) }
  _end = .;
}
