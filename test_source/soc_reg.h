/* soc_reg.h : SoC memory map / MMIO register offsets
 *   0x0000_0000 ~ 0x001F_FFFF : RAM (2 MiB, dpram data_ram0, I+D unified)
 *   0x0020_0000 ~ 0x002F_FFFF : console (only offsets 0x4 / 0x8 decoded)
 *   0x0200_0000 ~ 0x0200_FFFF : CLINT (msip / mtimecmp / mtime)
 */
#ifndef SOC_REG_H
#define SOC_REG_H

#define RAM_BASE   0x00000000u
#define RAM_SIZE   0x00200000u

#define CTRL_BASE  0x00200000u   /* console base                         */
#define CTRL_OUT   0x4u          /* write: wdata[7:0] -> 1 char           */
#define CTRL_CTRL  0x8u          /* write: wdata[0]=1 -> halt simulation  */

#define CLINT_BASE         0x02000000u
#define CLINT_MSIP         0x0000u   /* bit 0 = machine software interrupt    */
#define CLINT_MTIMECMP_LO  0x4000u
#define CLINT_MTIMECMP_HI  0x4004u
#define CLINT_MTIME_LO     0xBFF8u   /* +1 every clk                          */
#define CLINT_MTIME_HI     0xBFFCu

#endif
