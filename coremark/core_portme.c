/*
Copyright 2018 Embedded Microprocessor Benchmark Consortium (EEMBC)

Licensed under the Apache License, Version 2.0 (the "License");
you may not use this file except in compliance with the License.
You may obtain a copy of the License at

    http://www.apache.org/licenses/LICENSE-2.0

Unless required by applicable law or agreed to in writing, software
distributed under the License is distributed on an "AS IS" BASIS,
WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
See the License for the specific language governing permissions and
limitations under the License.

Original Author: Shay Gal-on
*/
#include "coremark.h"
#include "core_portme.h"
#include "csr.h"

#if VALIDATION_RUN
volatile ee_s32 seed1_volatile = 0x3415;
volatile ee_s32 seed2_volatile = 0x3415;
volatile ee_s32 seed3_volatile = 0x66;
#endif
#if PERFORMANCE_RUN
volatile ee_s32 seed1_volatile = 0x0;
volatile ee_s32 seed2_volatile = 0x0;
volatile ee_s32 seed3_volatile = 0x66;
#endif
#if PROFILE_RUN
volatile ee_s32 seed1_volatile = 0x8;
volatile ee_s32 seed2_volatile = 0x8;
volatile ee_s32 seed3_volatile = 0x8;
#endif
volatile ee_s32 seed4_volatile = ITERATIONS;
volatile ee_s32 seed5_volatile = 0;

/* Simulation has no real clock frequency. core_main.c reports an error when a
 * run is shorter than 10 "seconds" (1e9 cycles at 100 MHz: too long to simulate),
 * so the seconds use a slow nominal clock. Only "Total time" and "Iterations/Sec"
 * depend on it; cycles, CPI and CoreMark/MHz do not.                           */
#ifndef SIM_CLOCK_HZ
#define SIM_CLOCK_HZ 10000u
#endif

typedef struct
{
    uint64_t cycle;
    uint64_t instret;
} counters_t;

static counters_t start_val, stop_val;

/* the high half is read twice: if it changed, the low half wrapped in between */
static uint64_t
read_mcycle(void)
{
    uint32_t hi, lo;
    do
    {
        hi = csr_read(mcycleh);
        lo = csr_read(mcycle);
    } while (hi != csr_read(mcycleh));
    return ((uint64_t)hi << 32) | lo;
}

static uint64_t
read_minstret(void)
{
    uint32_t hi, lo;
    do
    {
        hi = csr_read(minstreth);
        lo = csr_read(minstret);
    } while (hi != csr_read(minstreth));
    return ((uint64_t)hi << 32) | lo;
}

void
start_time(void)
{
    start_val.instret = read_minstret();
    start_val.cycle   = read_mcycle();
}

void
stop_time(void)
{
    stop_val.instret = read_minstret();
    stop_val.cycle   = read_mcycle();
}

CORE_TICKS
get_time(void)
{
    return stop_val.cycle - start_val.cycle;
}

secs_ret
time_in_secs(CORE_TICKS ticks)
{
    return (secs_ret)(ticks / SIM_CLOCK_HZ);
}

ee_u32 default_num_contexts = 1;

void
portable_init(core_portable *p, int *argc, char *argv[])
{
    (void)argc;
    (void)argv;
    p->portable_id = 1;
}

/* print num / den with 3 decimals (cut off, not rounded) */
static void
put_ratio(const char *name, uint64_t num, uint64_t den)
{
    uint32_t milli = (uint32_t)(num * 1000u / den);

    kprintf("%s%u.%u%u%u\n", name, milli / 1000u, milli / 100u % 10u,
            milli / 10u % 10u, milli % 10u);
}

/* called at the very end of main, after the official report */
void
portable_fini(core_portable *p)
{
    uint64_t cycles = stop_val.cycle - start_val.cycle;
    uint64_t insts  = stop_val.instret - start_val.instret;
    uint32_t iters  = (uint32_t)seed4_volatile;

    kprintf("---- SoC counters (timed part only) ----\n");
    kprintf("Total ticks          : %u\n", (uint32_t)cycles);
    kprintf("Total retired insts  : %u\n", (uint32_t)insts);
    put_ratio("CPI                  : ", cycles, insts);
    kprintf("Cycles / Iteration   : %u\n", (uint32_t)(cycles / iters));
    put_ratio("CoreMark / MHz       : ", (uint64_t)iters * 1000000u, cycles);
    kprintf("Note: seconds above use a nominal %u Hz clock (simulation);\n", SIM_CLOCK_HZ);
    kprintf("      this is not an official EEMBC score (10 s run rule).\n");
    p->portable_id = 0;
}
