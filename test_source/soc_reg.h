/* soc_reg.h : SoC memory map / MMIO register offsets
 *   0x0000_0000 ~ 0x001F_FFFF : RAM (2 MiB, dpram data_ram0, I+D unified)
 *   0x0020_0000 ~ 0x002F_FFFF : console (only offsets 0x4 / 0x8 decoded)
 *   0x0200_0000 ~ 0x0200_FFFF : CLINT (msip / mtimecmp / mtime)
 *   0x0C00_0000 ~ 0x0FFF_FFFF : PLIC (external interrupts, source 1 ~ 4)
 *   0x1000_0000 ~ 0x1000_0FFF : GPIO (8 pins, PLIC source 1)
 *   0x1000_1000 ~ 0x1000_1FFF : TIMER (general purpose, PLIC source 2)
 *   0x1000_2000 ~ 0x1000_2FFF : UART (8N1, PLIC source 3)
 *   0x1000_3000 ~ 0x1000_3FFF : I2C (single master, PLIC source 4)
 *   0x2000_0000 ~ 0x2000_0FFF : boot ROM (4 KiB, a store is an access fault)
 */
#ifndef SOC_REG_H
#define SOC_REG_H

#define RAM_BASE   0x00000000u
#define RAM_SIZE   0x00200000u

#define ROM_BASE   0x20000000u
#define ROM_SIZE   0x00001000u

#define CTRL_BASE  0x00200000u   /* console base                         */
#define CTRL_OUT   0x4u          /* write: wdata[7:0] -> 1 char           */
#define CTRL_CTRL  0x8u          /* write: wdata[0]=1 -> halt simulation  */

#define CLINT_BASE         0x02000000u
#define CLINT_MSIP         0x0000u   /* bit 0 = machine software interrupt    */
#define CLINT_MTIMECMP_LO  0x4000u
#define CLINT_MTIMECMP_HI  0x4004u
#define CLINT_MTIME_LO     0xBFF8u   /* +1 every clk                          */
#define CLINT_MTIME_HI     0xBFFCu

#define PLIC_BASE          0x0C000000u
#define PLIC_PRIORITY(id)  (4u * (id))   /* 0 ~ 7, 0 = never interrupts           */
#define PLIC_PENDING       0x001000u     /* bit id, read only                     */
#define PLIC_ENABLE        0x002000u     /* bit id                                */
#define PLIC_THRESHOLD     0x200000u     /* only priority > threshold interrupts  */
#define PLIC_CLAIM         0x200004u     /* read = claim id, write id = complete  */

#define GPIO_BASE          0x10000000u   /* bit n = pin n                     */
#define GPIO_DIR           0x00u         /* 1 = output, 0 = input             */
#define GPIO_OUT           0x04u
#define GPIO_IN            0x08u         /* read only                         */
#define GPIO_IE            0x0Cu         /* 1 = pin may interrupt             */
#define GPIO_IP            0x10u         /* write 1 to clear (32-bit write only) */
#define GPIO_TYPE          0x14u         /* 1 = rising edge, 0 = high level   */

#define TIMER_BASE         0x10001000u   /* interval = (PRESCALE + 1) * (PERIOD + 1) clk */
#define TIMER_CTRL         0x00u
#define TIMER_PRESCALE     0x04u         /* 16 bit                            */
#define TIMER_PERIOD       0x08u
#define TIMER_COUNT        0x0Cu
#define TIMER_IP           0x10u         /* write 1 to clear                  */
#define TIMER_CTRL_EN      0x1u
#define TIMER_CTRL_IE      0x2u
#define TIMER_CTRL_ONESHOT 0x4u          /* stop after one event              */

#define UART_BASE          0x10002000u
#define UART_DATA          0x00u         /* write = send, read = take the received byte */
#define UART_STATUS        0x04u
#define UART_IE            0x08u         /* bit 0 = ready to send, bit 1 = byte received */
#define UART_DIV           0x0Cu         /* one bit = DIV + 1 clk, 16 bit     */
#define UART_ST_TX_READY   0x01u
#define UART_ST_RX_VALID   0x02u
#define UART_ST_TX_BUSY    0x04u
#define UART_ST_OVERRUN    0x08u         /* write 1 to clear                  */
#define UART_ST_FRAME_ERR  0x10u         /* write 1 to clear                  */
#define UART_IE_TX         0x1u          /* turn off when nothing is left to send */
#define UART_IE_RX         0x2u

#define I2C_BASE           0x10003000u
#define I2C_DATA           0x00u         /* write = byte to send, read = received byte */
#define I2C_CMD            0x04u         /* write = start, ignored while busy */
#define I2C_STATUS         0x08u
#define I2C_IE             0x0Cu         /* bit 0 = interrupt when DONE       */
#define I2C_DIV            0x10u         /* 1/4 bit = DIV + 1 clk, 16 bit, at least 3 */
#define I2C_CMD_START      0x01u
#define I2C_CMD_STOP       0x02u
#define I2C_CMD_WRITE      0x04u
#define I2C_CMD_READ       0x08u
#define I2C_CMD_NACK       0x10u         /* with READ: this is the last byte  */
#define I2C_ST_BUSY        0x1u
#define I2C_ST_NACK        0x2u          /* nobody answered the last WRITE    */
#define I2C_ST_DONE        0x4u          /* write 1 to clear                  */

/* PLIC source id */
#define IRQ_GPIO           1u
#define IRQ_TIMER          2u
#define IRQ_UART           3u
#define IRQ_I2C            4u

#endif
