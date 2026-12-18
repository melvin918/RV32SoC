/* util.c */
#include "soc_reg.h"
#include "util.h"

/* write 1 to SIM_CTRL -> console.sim_finish -> halt_o -> tb.cpp stops */
void sim_halt(void)
{
    DEV_WRITE(CTRL_BASE + CTRL_CTRL, 1);
    for (;;)
        ;   /* wait here until the testbench stops the clock */
}
