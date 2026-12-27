/* gpio_test.c : GPIO through the bus and the PLIC (run by "make gpio")
 *   tb.cpp wires pin 0 ~ 3 to pin 4 ~ 7:
 *   pin 0 ~ 3 are outputs (press the "button"), pin 4 ~ 7 are inputs.
 */
#include <stdint.h>
#include "csr.h"
#include "kprintf.h"
#include "soc_reg.h"
#include "util.h"

#define GPIO(reg)  (GPIO_BASE + (reg))
#define PLIC(reg)  (PLIC_BASE + (reg))

static volatile uint32_t g_irqs;             /* number of interrupts           */
static volatile uint32_t g_pins;             /* IP value seen by the last one  */
static volatile uint32_t g_id;               /* id claimed by the last one     */
static uint32_t g_errors;

/* order: claim -> clear the device -> complete */
__attribute__((interrupt("machine"), aligned(4)))
static void trap_handler(void)
{
    uint32_t cause = csr_read(mcause);

    if (cause != MCAUSE_EXTERNAL) {
        kprintf("[trap] unexpected: mcause = %x, mepc = %x\n", cause, csr_read(mepc));
        sim_halt();
    }

    g_id = DEV_READ(PLIC(PLIC_CLAIM));
    g_pins = DEV_READ(GPIO(GPIO_IP)) & DEV_READ(GPIO(GPIO_IE));
    g_irqs++;

    DEV_WRITE(GPIO(GPIO_OUT), 0);            /* release the buttons: a high level must go away first */
    (void)DEV_READ(GPIO(GPIO_IN));           /* give the 2-FF synchronizer time    */
    (void)DEV_READ(GPIO(GPIO_IN));
    (void)DEV_READ(GPIO(GPIO_IN));
    DEV_WRITE(GPIO(GPIO_IP), g_pins);
    DEV_WRITE(PLIC(PLIC_CLAIM), g_id);
}

static void check(const char *name, uint32_t got, uint32_t expect)
{
    if (got == expect) {
        kprintf("ok   %s\n", name);
    } else {
        kprintf("FAIL %s: got %x, expect %x\n", name, got, expect);
        g_errors++;
    }
}

static void delay(void)
{
    for (volatile int i = 0; i < 10; i++)
        ;
}

static void press(uint32_t pins)
{
    DEV_WRITE(GPIO(GPIO_OUT), pins);
    delay();
}

int main(void)
{
    /* 1. input / output */
    DEV_WRITE(GPIO(GPIO_DIR), 0x0F);
    press(0x05);
    check("DIR", DEV_READ(GPIO(GPIO_DIR)), 0x0F);
    check("OUT", DEV_READ(GPIO(GPIO_OUT)), 0x05);
    check("IN follows the wires", DEV_READ(GPIO(GPIO_IN)), 0x55);
    press(0x00);
    check("IN low again", DEV_READ(GPIO(GPIO_IN)), 0x00);

    /* 2. set up: pin 4, 5 rising edge, pin 6 high level, pin 7 not enabled */
    DEV_WRITE(GPIO(GPIO_TYPE), 0x30);
    DEV_WRITE(GPIO(GPIO_IP), 0xFF);          /* drop events recorded before */
    DEV_WRITE(GPIO(GPIO_IE), 0x70);
    DEV_WRITE(PLIC(PLIC_PRIORITY(IRQ_GPIO)), 1);
    DEV_WRITE(PLIC(PLIC_ENABLE), 1u << IRQ_GPIO);
    DEV_WRITE(PLIC(PLIC_THRESHOLD), 0);
    csr_write(mtvec, (uint32_t)trap_handler);
    csr_set(mie, MIE_MEIE);
    csr_set(mstatus, MSTATUS_MIE);
    delay();
    check("no interrupt yet", g_irqs, 0);

    /* 3. rising edge */
    press(0x01);
    check("edge: one interrupt", g_irqs, 1);
    check("edge: plic id", g_id, IRQ_GPIO);
    check("edge: pin 4", g_pins, 0x10);
    press(0x01);
    check("edge: second press", g_irqs, 2);

    /* 4. two pins in the same clock: one interrupt, both bits */
    press(0x03);
    check("two pins: one interrupt", g_irqs, 3);
    check("two pins: pin 4, 5", g_pins, 0x30);

    /* 5. high level */
    press(0x04);
    check("level: one interrupt", g_irqs, 4);
    check("level: pin 6", g_pins, 0x40);

    /* 6. pin 7 is not enabled: recorded, but silent */
    press(0x08);
    check("not enabled: silent", g_irqs, 4);
    check("not enabled: recorded", DEV_READ(GPIO(GPIO_IP)) & 0x80, 0x80);

    kprintf(g_errors == 0 ? "PASS\n" : "FAIL\n");
    sim_halt();
}
