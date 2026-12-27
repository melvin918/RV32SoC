/* i2c_test.c : I2C through the bus and the PLIC (run by "make i2c")
 *   tb.cpp has a memory chip (256 bytes) at address 0x50.
 */
#include <stdint.h>
#include "csr.h"
#include "kprintf.h"
#include "soc_reg.h"
#include "util.h"

#define PLIC(reg)   (PLIC_BASE + (reg))
#define I2C(reg)    (I2C_BASE + (reg))
#define MTIME()     DEV_READ(CLINT_BASE + CLINT_MTIME_LO)

#define ADDR_W(a)   ((a) << 1)               /* address byte: master writes */
#define ADDR_R(a)   (((a) << 1) | 1u)        /* address byte: master reads  */
#define CHIP        0x50u
#define LEN         4u

typedef struct {
    uint32_t cmd;
    uint32_t data;                           /* only used by WRITE */
} step_t;

/* write 4 bytes to 0x40, then read them back: every step is one DONE interrupt */
static const step_t g_steps[] = {
    { I2C_CMD_START | I2C_CMD_WRITE, ADDR_W(CHIP) },
    { I2C_CMD_WRITE, 0x40 },
    { I2C_CMD_WRITE, 0xDE },
    { I2C_CMD_WRITE, 0xAD },
    { I2C_CMD_WRITE, 0xBE },
    { I2C_CMD_WRITE | I2C_CMD_STOP, 0xEF },
    { I2C_CMD_START | I2C_CMD_WRITE, ADDR_W(CHIP) },
    { I2C_CMD_WRITE, 0x40 },
    { I2C_CMD_START | I2C_CMD_WRITE, ADDR_R(CHIP) },
    { I2C_CMD_READ, 0 },
    { I2C_CMD_READ, 0 },
    { I2C_CMD_READ, 0 },
    { I2C_CMD_READ | I2C_CMD_NACK | I2C_CMD_STOP, 0 },
};
#define STEPS (sizeof(g_steps) / sizeof(g_steps[0]))

static volatile uint32_t g_step;             /* step being executed */
static volatile uint32_t g_value;            /* bytes read, first one on top */
static volatile uint32_t g_nacks;
static volatile uint32_t g_irqs;
static uint32_t g_errors;

static void run_step(uint32_t i)
{
    if (g_steps[i].cmd & I2C_CMD_WRITE)
        DEV_WRITE(I2C(I2C_DATA), g_steps[i].data);
    DEV_WRITE(I2C(I2C_CMD), g_steps[i].cmd);
}

__attribute__((interrupt("machine"), aligned(4)))
static void trap_handler(void)
{
    uint32_t id;

    if (csr_read(mcause) != MCAUSE_EXTERNAL) {
        kprintf("[trap] unexpected: mcause = %x, mepc = %x\n", csr_read(mcause), csr_read(mepc));
        sim_halt();
    }
    id = DEV_READ(PLIC(PLIC_CLAIM));
    if (id != IRQ_I2C) {
        kprintf("[trap] unexpected plic id %d\n", (int32_t)id);
        sim_halt();
    }

    g_irqs++;
    DEV_WRITE(I2C(I2C_STATUS), I2C_ST_DONE);
    if (g_steps[g_step].cmd & I2C_CMD_READ)
        g_value = (g_value << 8) | DEV_READ(I2C(I2C_DATA));
    else if (DEV_READ(I2C(I2C_STATUS)) & I2C_ST_NACK)
        g_nacks++;
    g_step++;
    if (g_step < STEPS)
        run_step(g_step);
    DEV_WRITE(PLIC(PLIC_CLAIM), id);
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

static void i2c_cmd(uint32_t cmd)
{
    DEV_WRITE(I2C(I2C_CMD), cmd);
    while (DEV_READ(I2C(I2C_STATUS)) & I2C_ST_BUSY)
        ;
}

/* returns 1 when the chip answered */
static uint32_t i2c_write(uint32_t byte, uint32_t flags)
{
    DEV_WRITE(I2C(I2C_DATA), byte);
    i2c_cmd(I2C_CMD_WRITE | flags);
    return (DEV_READ(I2C(I2C_STATUS)) & I2C_ST_NACK) == 0;
}

static uint32_t i2c_read(uint32_t flags)
{
    i2c_cmd(I2C_CMD_READ | flags);
    return DEV_READ(I2C(I2C_DATA));
}

static void wait_clk(uint32_t clk)
{
    uint32_t start = MTIME();

    while (MTIME() - start < clk)
        ;
}

int main(void)
{
    static const uint8_t data[LEN] = { 0x12, 0x00, 0xFF, 0xA5 };
    uint32_t i, ok, found, addr;

    check("DIV after reset = 100 kHz", DEV_READ(I2C(I2C_DIV)), 249);
    DEV_WRITE(I2C(I2C_DIV), 3);              /* fast, to keep the simulation short */

    /* 1. who is on the bus? */
    found = 0;
    for (addr = 0x4E; addr <= 0x52; addr++)
        if (i2c_write(ADDR_W(addr), I2C_CMD_START | I2C_CMD_STOP))
            found = (found << 8) | addr;
    check("only 0x50 answers", found, CHIP);

    /* 2. polling: write 4 bytes from 0x10, read them back */
    ok = i2c_write(ADDR_W(CHIP), I2C_CMD_START);
    ok &= i2c_write(0x10, 0);
    for (i = 0; i < LEN; i++)
        ok &= i2c_write(data[i], (i == LEN - 1u) ? I2C_CMD_STOP : 0);
    check("write: every byte acked", ok, 1);

    ok = i2c_write(ADDR_W(CHIP), I2C_CMD_START);
    ok &= i2c_write(0x10, 0);
    ok &= i2c_write(ADDR_R(CHIP), I2C_CMD_START);
    check("read: address acked", ok, 1);
    for (i = 0; i < LEN; i++)
        check("read back", i2c_read((i == LEN - 1u) ? (I2C_CMD_NACK | I2C_CMD_STOP) : 0), data[i]);

    /* 3. the whole transfer by interrupts */
    DEV_WRITE(I2C(I2C_STATUS), I2C_ST_DONE);
    DEV_WRITE(PLIC(PLIC_PRIORITY(IRQ_I2C)), 1);
    DEV_WRITE(PLIC(PLIC_ENABLE), 1u << IRQ_I2C);
    DEV_WRITE(PLIC(PLIC_THRESHOLD), 0);
    csr_write(mtvec, (uint32_t)trap_handler);
    csr_set(mie, MIE_MEIE);
    csr_set(mstatus, MSTATUS_MIE);
    DEV_WRITE(I2C(I2C_IE), 1);
    run_step(0);
    wait_clk(STEPS * 400u);
    check("one interrupt per step", g_irqs, STEPS);
    check("no NACK", g_nacks, 0);
    check("read by interrupts", g_value, 0xDEADBEEFu);

    kprintf(g_errors == 0 ? "PASS\n" : "FAIL\n");
    sim_halt();
}
