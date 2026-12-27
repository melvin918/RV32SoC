/* uart_test.c : UART through the bus and the PLIC (run by "make uart")
 *   tb.cpp wires tx back to rx, so the program receives what it sends.
 */
#include <stdint.h>
#include "csr.h"
#include "kprintf.h"
#include "soc_reg.h"
#include "util.h"

#define PLIC(reg)   (PLIC_BASE + (reg))
#define UART(reg)   (UART_BASE + (reg))
#define MTIME()     DEV_READ(CLINT_BASE + CLINT_MTIME_LO)
#define STATUS()    DEV_READ(UART(UART_STATUS))

#define BIT_CLK 32u                          /* one bit; a frame is 10 bits */

static const char g_msg[] = "Hello, UART!";
#define MSG_LEN (sizeof(g_msg) - 1u)

static volatile uint32_t g_sent;
static volatile uint32_t g_received;
static volatile uint32_t g_irqs;
static volatile char g_buf[MSG_LEN + 1u];
static uint32_t g_errors;

__attribute__((interrupt("machine"), aligned(4)))
static void trap_handler(void)
{
    uint32_t id, status;

    if (csr_read(mcause) != MCAUSE_EXTERNAL) {
        kprintf("[trap] unexpected: mcause = %x, mepc = %x\n", csr_read(mcause), csr_read(mepc));
        sim_halt();
    }

    id = DEV_READ(PLIC(PLIC_CLAIM));
    if (id != IRQ_UART) {
        kprintf("[trap] unexpected plic id %d\n", (int32_t)id);
        sim_halt();
    }

    g_irqs++;
    status = STATUS();
    if (status & UART_ST_RX_VALID) {
        char c = (char)DEV_READ(UART(UART_DATA));    /* also clears RX_VALID */
        if (g_received < MSG_LEN)
            g_buf[g_received] = c;
        g_received++;
    }
    if ((status & UART_ST_TX_READY) && (DEV_READ(UART(UART_IE)) & UART_IE_TX)) {
        if (g_sent < MSG_LEN)
            DEV_WRITE(UART(UART_DATA), g_msg[g_sent++]);
        else
            DEV_WRITE(UART(UART_IE), UART_IE_RX);    /* nothing left: tx irq off */
    }
    DEV_WRITE(PLIC(PLIC_CLAIM), id);
}

static void check(const char *name, uint32_t got, uint32_t expect)
{
    if (got == expect) {
        kprintf("ok   %s\n", name);
    } else {
        kprintf("FAIL %s: got %d, expect %d\n", name, (int32_t)got, (int32_t)expect);
        g_errors++;
    }
}

static void send(uint32_t c)
{
    while ((STATUS() & UART_ST_TX_READY) == 0)
        ;
    DEV_WRITE(UART(UART_DATA), c);
}

static void wait_clk(uint32_t clk)
{
    uint32_t start = MTIME();

    while (MTIME() - start < clk)
        ;
}

int main(void)
{
    uint32_t d, i, same;

    check("DIV after reset = 115200 baud", DEV_READ(UART(UART_DIV)), 867);
    DEV_WRITE(UART(UART_DIV), BIT_CLK - 1u);

    /* 1. polling */
    d = MTIME();
    send('A');
    while ((STATUS() & UART_ST_RX_VALID) == 0)
        ;
    d = MTIME() - d;
    check("one byte takes about 9.5 bits", (d >= 9u * BIT_CLK) && (d < 11u * BIT_CLK), 1);
    check("received 'A'", DEV_READ(UART(UART_DATA)), 'A');
    check("reading DATA clears RX_VALID", STATUS() & UART_ST_RX_VALID, 0);

    /* 2. nobody reads: the first byte is kept, the second one is lost */
    send('1');
    send('2');
    wait_clk(22u * BIT_CLK);
    check("overrun", STATUS(), UART_ST_OVERRUN | UART_ST_RX_VALID | UART_ST_TX_READY);
    check("the old byte is kept", DEV_READ(UART(UART_DATA)), '1');
    DEV_WRITE(UART(UART_STATUS), UART_ST_OVERRUN);
    check("overrun cleared", STATUS(), UART_ST_TX_READY);

    /* 3. a string, sent and received by interrupts only */
    DEV_WRITE(PLIC(PLIC_PRIORITY(IRQ_UART)), 1);
    DEV_WRITE(PLIC(PLIC_ENABLE), 1u << IRQ_UART);
    DEV_WRITE(PLIC(PLIC_THRESHOLD), 0);
    csr_write(mtvec, (uint32_t)trap_handler);
    csr_set(mie, MIE_MEIE);
    csr_set(mstatus, MSTATUS_MIE);
    DEV_WRITE(UART(UART_IE), UART_IE_TX | UART_IE_RX);
    wait_clk((MSG_LEN + 2u) * 10u * BIT_CLK);

    check("all bytes received", g_received, MSG_LEN);
    same = 1;
    for (i = 0; i < MSG_LEN; i++)
        if (g_buf[i] != g_msg[i])
            same = 0;
    check("same string", same, 1);
    check("no error flags", STATUS(), UART_ST_TX_READY);

    /* 4. idle: no more interrupts */
    d = g_irqs;
    wait_clk(20u * BIT_CLK);
    check("idle: no more interrupts", g_irqs, d);

    kprintf("received: %s\n", (const char *)g_buf);
    kprintf(g_errors == 0 ? "PASS\n" : "FAIL\n");
    sim_halt();
}
