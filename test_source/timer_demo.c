/* timer_demo.c : periodic timer interrupt in C (run by "make timer")
 *   main computes a sum all the time; every TICK_PERIOD clocks the CLINT
 *   interrupts it and trap_handler prints one line. At the end main checks
 *   that its own result was not disturbed.
 */
#include <stdint.h>
#include "csr.h"
#include "kprintf.h"
#include "soc_reg.h"
#include "util.h"

#define TICK_PERIOD  5000u
#define TICK_COUNT   5u

/* volatile: changed by the handler, main must re-read it every time */
static volatile uint32_t g_ticks;
static uint64_t g_next;                      /* time of the next interrupt */

static uint64_t mtime_read(void)
{
    uint32_t hi, lo;

    do {                                     /* lo may carry into hi between the two reads */
        hi = DEV_READ(CLINT_BASE + CLINT_MTIME_HI);
        lo = DEV_READ(CLINT_BASE + CLINT_MTIME_LO);
    } while (hi != DEV_READ(CLINT_BASE + CLINT_MTIME_HI));
    return ((uint64_t)hi << 32) | lo;
}

static void mtimecmp_write(uint64_t t)
{
    /* hi = max first: no false interrupt while only one half is updated */
    DEV_WRITE(CLINT_BASE + CLINT_MTIMECMP_HI, 0xffffffffu);
    DEV_WRITE(CLINT_BASE + CLINT_MTIMECMP_LO, (uint32_t)t);
    DEV_WRITE(CLINT_BASE + CLINT_MTIMECMP_HI, (uint32_t)(t >> 32));
}

/* interrupt("machine"): GCC saves every register it uses and returns with mret
 * aligned(4)          : mtvec[1:0] must be 00                                 */
__attribute__((interrupt("machine"), aligned(4)))
static void trap_handler(void)
{
    uint32_t cause = csr_read(mcause);

    if (cause != MCAUSE_TIMER) {             /* anything else is a bug here */
        kprintf("[trap] unexpected: mcause = %x, mepc = %x, mtval = %x\n",
                cause, csr_read(mepc), csr_read(mtval));
        sim_halt();
    }

    g_ticks++;
    kprintf("[tick %d] mtime = %d, mcause = %x, mepc = %x\n",
            (int32_t)g_ticks, (int32_t)mtime_read(), cause, csr_read(mepc));

    /* moving mtimecmp into the future also turns the interrupt line off */
    g_next += TICK_PERIOD;
    mtimecmp_write(g_next);
}

int main(void)
{
    uint32_t n = 0;
    uint32_t sum = 0;

    kprintf("timer demo: %d ticks, one every %d clocks\n",
            (int32_t)TICK_COUNT, (int32_t)TICK_PERIOD);

    csr_write(mtvec, (uint32_t)trap_handler);        /* 1. where to jump        */
    g_next = mtime_read() + TICK_PERIOD;
    mtimecmp_write(g_next);                          /* 2. when to interrupt    */
    csr_set(mie, MIE_MTIE);                          /* 3. allow the timer      */
    csr_set(mstatus, MSTATUS_MIE);                   /* 4. global switch, last  */

    while (g_ticks < TICK_COUNT) {                   /* normal work, interrupted at any point */
        sum += n;
        n++;
    }

    csr_clear(mstatus, MSTATUS_MIE);

    /* 0 + 1 + ... + (n-1) = n(n-1)/2 */
    kprintf("main: n = %d, sum = %d\n", (int32_t)n, (int32_t)sum);
    if ((g_ticks == TICK_COUNT) && (sum == n * (n - 1) / 2))
        kprintf("PASS\n");
    else
        kprintf("FAIL\n");

    sim_halt();
}
