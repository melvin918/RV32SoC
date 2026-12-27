/* csr.h : read / write CSRs from C (needs -march=..._zicsr)
 *   reg is a CSR name, e.g. csr_read(mcause), csr_set(mstatus, MSTATUS_MIE) */
#ifndef CSR_H
#define CSR_H

#include <stdint.h>

#define csr_read(reg) ({ uint32_t v_; \
    __asm__ volatile ("csrr %0, " #reg : "=r"(v_) : : "memory"); v_; })
#define csr_write(reg, val) \
    __asm__ volatile ("csrw " #reg ", %0" : : "r"((uint32_t)(val)) : "memory")
#define csr_set(reg, val) \
    __asm__ volatile ("csrs " #reg ", %0" : : "r"((uint32_t)(val)) : "memory")
#define csr_clear(reg, val) \
    __asm__ volatile ("csrc " #reg ", %0" : : "r"((uint32_t)(val)) : "memory")

#define MSTATUS_MIE   (1u << 3)      /* global interrupt enable            */
#define MIE_MTIE      (1u << 7)      /* timer interrupt enable             */
#define MIE_MEIE      (1u << 11)     /* external interrupt enable          */
#define MCAUSE_TIMER  0x80000007u    /* bit 31 = interrupt, 7 = timer      */
#define MCAUSE_EXTERNAL 0x8000000Bu  /* 11 = external (plic)               */

#endif
