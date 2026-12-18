/* util.h : MMIO access helpers */
#ifndef UTIL_H
#define UTIL_H

#include <stdint.h>

/* volatile: every DEV_WRITE must become a real sw on the bus.
 * Without it, GCC may merge / drop repeated stores to the same address
 * (e.g. printing "AA" would collapse to one store).                    */
#define DEV_WRITE(addr, val) (*((volatile uint32_t *)(addr)) = (uint32_t)(val))
#define DEV_READ(addr)       (*((volatile uint32_t *)(addr)))

void sim_halt(void) __attribute__((noreturn));

#endif
