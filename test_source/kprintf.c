/* kprintf.c */
#include <stdarg.h>
#include "soc_reg.h"
#include "util.h"
#include "kprintf.h"

void put_char(char c)
{
    DEV_WRITE(CTRL_BASE + CTRL_OUT, (uint8_t)c);
}

void put_str(const char *s)
{
    if (s == 0)
        s = "(null)";
    while (*s)
        put_char(*s++);
}

/* print 'val' in hex with at least 'min_digits' digits */
static void put_hex_n(uint32_t val, int min_digits)
{
    static const char digits[] = "0123456789abcdef";
    int shift;
    int started = 0;

    for (shift = 28; shift >= 0; shift -= 4) {
        uint32_t nib = (val >> shift) & 0xf;
        if (nib != 0 || started || shift < min_digits * 4) {
            put_char(digits[nib]);
            started = 1;
        }
    }
}

void put_hex(uint32_t val)
{
    put_hex_n(val, 1);
}

/* %d fix: "val % 10" yields the LOWEST digit first, so printing each digit
 * as it is produced gives reversed output (49 -> "94").
 * Store the digits into buf from the END toward the front, then print
 * buf from the first stored digit forward -> correct order.            */
void put_dec(int32_t val)
{
    char buf[10];                 /* 2^31 = 2147483648 : 10 digits      */
    int  i = sizeof(buf);
    uint32_t u;

    if (val < 0) {
        put_char('-');
        u = 0u - (uint32_t)val;   /* also correct for INT32_MIN         */
    } else {
        u = (uint32_t)val;
    }

    do {
        buf[--i] = (char)('0' + (u % 10));
        u /= 10;
    } while (u != 0);

    while (i < (int)sizeof(buf))
        put_char(buf[i++]);
}

void kprintf(const char *fmt, ...)
{
    va_list ap;
    va_start(ap, fmt);

    for (; *fmt; fmt++) {
        if (*fmt != '%') {
            put_char(*fmt);
            continue;
        }
        fmt++;
        switch (*fmt) {
        case 's': put_str(va_arg(ap, const char *));          break;
        case 'c': put_char((char)va_arg(ap, int));            break;
        case 'd': put_dec(va_arg(ap, int32_t));               break;
        case 'x': put_hex(va_arg(ap, uint32_t));              break;
        case 'p':
            put_str("0x");
            put_hex_n((uint32_t)(uintptr_t)va_arg(ap, void *), 8);
            break;
        case '%': put_char('%');                              break;
        case '\0':                    /* lone '%' at end of string */
            put_char('%');
            fmt--;
            break;
        default:                      /* unknown: echo it as-is    */
            put_char('%');
            put_char(*fmt);
            break;
        }
    }

    va_end(ap);
}
