/* soc_reg.h : SoC memory map / MMIO register offsets
 *   0x0000_0000 ~ 0x001F_FFFF : RAM (2 MiB, dpram data_ram0, I+D unified)
 *   0x0020_0000 ~ 0x002F_FFFF : console (only offsets 0x4 / 0x8 decoded)
 */
#ifndef SOC_REG_H
#define SOC_REG_H

#define RAM_BASE   0x00000000u
#define RAM_SIZE   0x00200000u

#define CTRL_BASE  0x00200000u   /* console base                         */
#define CTRL_OUT   0x4u          /* write: wdata[7:0] -> 1 char           */
#define CTRL_CTRL  0x8u          /* write: wdata[0]=1 -> halt simulation  */

#endif
