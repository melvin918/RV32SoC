/* kprintf.h : minimal formatted output to the console */
#ifndef KPRINTF_H
#define KPRINTF_H

#include <stdint.h>

void put_char(char c);
void put_str(const char *s);
void put_hex(uint32_t val);              /* lowercase, no leading zeros */
void put_dec(int32_t val);               /* signed decimal              */
void put_udec(uint32_t val);             /* unsigned decimal            */
void kprintf(const char *fmt, ...);      /* %s %c %d %u %x %0Nx %p %%, l is ignored */

#endif
