/* gptimer_test.c : general purpose timer through the bus and the PLIC (run by "make gptimer")
 *   one handler serves two devices: the timer (source 2) and the GPIO (source 1).
 *   tb.cpp wires pin 0 (output) to pin 4 (input).
 */
#include <stdint.h>
#include "csr.h"
#include "kprintf.h"
#include "soc_reg.h"
#include "util.h"

#define GPIO(reg)   (GPIO_BASE + (reg))
#define PLIC(reg)   (PLIC_BASE + (reg))
#define TIMER(reg)  (TIMER_BASE + (reg))
#define MTIME()     DEV_READ(CLINT_BASE + CLINT_MTIME_LO)

#define TICKS 10u

static volatile uint32_t g_ticks;
static volatile uint32_t g_edges;
static volatile uint32_t g_stamp[TICKS];     /* mtime of every timer interrupt */
static volatile uint32_t g_blink;            /* 1 = toggle pin 0 on every tick */
static uint32_t g_errors;

__attribute__((interrupt("machine"), aligned(4)))
static void trap_handler(void)
{
    uint32_t now = MTIME();
    uint32_t id;

    if (csr_read(mcause) != MCAUSE_EXTERNAL) {
        kprintf("[trap] unexpected: mcause = %x, mepc = %x\n", csr_read(mcause), csr_read(mepc));
        sim_halt();
    }

    id = DEV_READ(PLIC(PLIC_CLAIM));
    switch (id) {
    case IRQ_TIMER:
        DEV_WRITE(TIMER(TIMER_IP), 1);       /* the period goes on by itself */
        if (g_ticks < TICKS)
            g_stamp[g_ticks] = now;
        g_ticks++;
        if (g_blink)
            DEV_WRITE(GPIO(GPIO_OUT), DEV_READ(GPIO(GPIO_OUT)) ^ 1u);
        break;
    case IRQ_GPIO:
        DEV_WRITE(GPIO(GPIO_IP), 0x10);
        g_edges++;
        break;
    default:
        kprintf("[trap] unexpected plic id %d\n", (int32_t)id);
        sim_halt();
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

static void timer_start(uint32_t prescale, uint32_t period, uint32_t ctrl)
{
    DEV_WRITE(TIMER(TIMER_CTRL), 0);
    DEV_WRITE(TIMER(TIMER_PRESCALE), prescale);
    DEV_WRITE(TIMER(TIMER_PERIOD), period);
    DEV_WRITE(TIMER(TIMER_COUNT), 0);
    DEV_WRITE(TIMER(TIMER_IP), 1);
    g_ticks = 0;
    DEV_WRITE(TIMER(TIMER_CTRL), ctrl);
}

static void wait_clk(uint32_t clk)
{
    uint32_t start = MTIME();

    while (MTIME() - start < clk)
        ;
}

int main(void)
{
    uint32_t d;

    /* 1. polling, no interrupt: PRESCALE makes it 4 times slower */
    d = MTIME();
    timer_start(3, 249, TIMER_CTRL_EN | TIMER_CTRL_ONESHOT);
    while (DEV_READ(TIMER(TIMER_IP)) == 0)
        ;
    d = MTIME() - d;
    check("one shot after 4 * 250 clk", (d >= 1000) && (d < 1100), 1);
    check("one shot stopped itself", DEV_READ(TIMER(TIMER_CTRL)), TIMER_CTRL_ONESHOT);

    /* 2. periodic interrupts */
    DEV_WRITE(PLIC(PLIC_PRIORITY(IRQ_TIMER)), 2);
    DEV_WRITE(PLIC(PLIC_PRIORITY(IRQ_GPIO)), 1);
    DEV_WRITE(PLIC(PLIC_ENABLE), (1u << IRQ_TIMER) | (1u << IRQ_GPIO));
    DEV_WRITE(PLIC(PLIC_THRESHOLD), 0);
    csr_write(mtvec, (uint32_t)trap_handler);
    csr_set(mie, MIE_MEIE);
    csr_set(mstatus, MSTATUS_MIE);

    timer_start(0, 499, TIMER_CTRL_EN | TIMER_CTRL_IE);
    while (g_ticks < TICKS)
        ;
    DEV_WRITE(TIMER(TIMER_CTRL), 0);
    d = g_stamp[TICKS - 1] - g_stamp[0];     /* 9 periods, only the entry delay may differ */
    check("9 periods = 4500 clk, no drift", (d >= 4480) && (d <= 4520), 1);

    /* 3. stopped */
    d = g_ticks;
    wait_clk(1500);
    check("stopped: no more ticks", g_ticks, d);

    /* 4. one shot interrupt */
    timer_start(0, 99, TIMER_CTRL_EN | TIMER_CTRL_IE | TIMER_CTRL_ONESHOT);
    wait_clk(1000);
    check("one shot: one interrupt", g_ticks, 1);

    /* 5. timer blinks pin 0, every rising edge on pin 4 is a gpio interrupt */
    DEV_WRITE(GPIO(GPIO_DIR), 0x01);
    DEV_WRITE(GPIO(GPIO_TYPE), 0x10);
    DEV_WRITE(GPIO(GPIO_IP), 0xFF);
    DEV_WRITE(GPIO(GPIO_IE), 0x10);
    g_blink = 1;
    timer_start(0, 499, TIMER_CTRL_EN | TIMER_CTRL_IE);
    while (g_ticks < 6)
        ;
    DEV_WRITE(TIMER(TIMER_CTRL), 0);
    wait_clk(200);
    check("6 toggles = 3 rising edges", g_edges, 3);

    kprintf(g_errors == 0 ? "PASS\n" : "FAIL\n");
    sim_halt();
}
