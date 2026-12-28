/* bootrom.c : program in the boot ROM (run by "make bootrom")
 *   print a message -> send / receive on the UART -> stores to the ROM must trap
 *   -> bootrom_start.S jumps to the main program in RAM.
 *   No global variables: they would overwrite the main program in RAM.
 */
#include <stdint.h>
#include "kprintf.h"
#include "soc_reg.h"
#include "util.h"

struct trap_info {               /* offsets are used in bootrom_start.S */
    uint32_t count, cause, tval, epc, store_pc;
};

void try_store(uint32_t addr, int size, struct trap_info *t);
int rom_main(void);

#define UART(reg)  DEV_READ(UART_BASE + (reg))

/* tb.cpp wires tx back to rx: what comes back was really sent */
static int uart_check(void)
{
    static const char msg[] = "boot rom";
    uint32_t old_div = UART(UART_DIV);
    int ok = 1;

    DEV_WRITE(UART_BASE + UART_DIV, 15);
    put_str("[boot] uart : ");
    for (const char *p = msg; *p; p++) {
        uint32_t wait = 0;
        DEV_WRITE(UART_BASE + UART_DATA, *p);
        while (!(UART(UART_STATUS) & UART_ST_RX_VALID) && ++wait < 1000u)
            ;
        char c = (char)UART(UART_DATA);
        put_char(c);
        if (wait >= 1000u || c != *p)
            ok = 0;
    }
    put_char('\n');
    while (UART(UART_STATUS) & UART_ST_TX_BUSY)
        ;
    DEV_WRITE(UART_BASE + UART_DIV, old_div);
    return ok;
}

static int store_check(uint32_t addr, int size)
{
    struct trap_info t;
    uint32_t rom_word = addr & ~3u;
    uint32_t ram_word = rom_word - ROM_BASE;     /* where a leaked write would land */
    uint32_t rom_old = DEV_READ(rom_word), ram_old = DEV_READ(ram_word);

    try_store(addr, size, &t);
    kprintf("[boot] store %d byte to %08x : mcause = %d, mtval = %08x\n",
            size, addr, (int32_t)t.cause, t.tval);
    return t.count == 1 && t.cause == 7 && t.tval == addr && t.epc == t.store_pc &&
           DEV_READ(rom_word) == rom_old && DEV_READ(ram_word) == ram_old;
}

int rom_main(void)
{
    int ok = 1;

    kprintf("[boot] running from ROM at %p\n", (void *)rom_main);
    ok &= uart_check();
    ok &= store_check(ROM_BASE, 4);
    ok &= store_check(ROM_BASE + 6, 2);
    ok &= store_check(ROM_BASE + ROM_SIZE - 1, 1);
    kprintf(ok ? "[boot] jump to RAM\n" : "[boot] FAIL\n");
    return ok;
}
