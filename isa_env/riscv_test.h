// Minimal riscv-tests environment for this SoC (RV32IM, no CSR / ecall)
//
// Result convention (checked by tb.cpp):
//   x26 = 1          -> test finished
//   x27 = 1 / 0      -> PASS / FAIL
//   gp  (x3)         -> number of the last test case (failing case on FAIL)

#ifndef _ENV_SOC_RISCV_TEST_H
#define _ENV_SOC_RISCV_TEST_H

//-----------------------------------------------------------------------
// Test-type macros: no special init needed (no FPU / vector / CSR)
//-----------------------------------------------------------------------
#define RVTEST_RV32U  .macro init; .endm
#define RVTEST_RV64U  RVTEST_RV32U
#define RVTEST_RV32M  RVTEST_RV32U
#define RVTEST_RV64M  RVTEST_RV32U

#define TESTNUM gp

//-----------------------------------------------------------------------
// Begin: entry point at address 0, clear result registers
//-----------------------------------------------------------------------
#define RVTEST_CODE_BEGIN       \
        .section .text.init;    \
        .align  4;              \
        .globl _start;          \
_start:                         \
        li TESTNUM, 0;          \
        li x26, 0;              \
        li x27, 0;              \
        init;

//-----------------------------------------------------------------------
// End: park the CPU
//-----------------------------------------------------------------------
#define RVTEST_CODE_END         \
1:      j 1b;

//-----------------------------------------------------------------------
// Pass / Fail: write x27 first, then x26 (tb stops on x26 == 1)
//-----------------------------------------------------------------------
#define RVTEST_PASS             \
        li x27, 1;              \
        li x26, 1;              \
1:      j 1b;

#define RVTEST_FAIL             \
        li x27, 0;              \
        li x26, 1;              \
1:      j 1b;

//-----------------------------------------------------------------------
// Data section: no tohost / fromhost
//-----------------------------------------------------------------------
#define EXTRA_DATA

#define RVTEST_DATA_BEGIN       \
        EXTRA_DATA              \
        .align 4; .global begin_signature; begin_signature:

#define RVTEST_DATA_END         \
        .align 4; .global end_signature; end_signature:

#endif
