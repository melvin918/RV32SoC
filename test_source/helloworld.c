/* helloworld.c : kprintf integration test
 * expected console output (see Makefile "make hello"):
 *   Hello, World!
 *   %s : RISC-V SoC
 *   %c : R V 3 2
 *   %d : 0 7 49 12345 -2024 2147483647 -2147483648
 *   %x : 0 31 deadbeef ffffffff
 *   %p : 0x........  (address of g_counter, compare with nm)
 *   put_str/put_hex : 1234abcd
 *   mul/div : 123 * 456 = 56088, 56088 / 7 = 8012, 56088 % 7 = 4
 *   %% literal, unknown %q
 *   PASS
 */
#include <stdint.h>
#include "kprintf.h"
#include "util.h"

int32_t g_counter = 49;              /* .data : checks %p and %d = 49 */

int main(void)
{
    volatile int32_t a = 123, b = 456, c = 7;   /* volatile: force mul/div/rem at run time */
    int32_t prod = a * b;

    kprintf("Hello, World!\n");
    kprintf("%%s : %s\n", "RISC-V SoC");
    kprintf("%%c : %c %c %c %c\n", 'R', 'V', '3', '2');
    kprintf("%%d : %d %d %d %d %d %d %d\n",
            0, 7, g_counter, 12345, -2024, 2147483647, (int32_t)0x80000000);
    kprintf("%%x : %x %x %x %x\n", 0, 0x31, 0xdeadbeef, 0xffffffff);
    kprintf("%%p : %p\n", (void *)&g_counter);

    put_str("put_str/put_hex : ");
    put_hex(0x1234abcd);
    put_char('\n');

    kprintf("mul/div : %d * %d = %d, %d / %d = %d, %d %% %d = %d\n",
            (int32_t)a, (int32_t)b, prod, prod, (int32_t)c, prod / c, prod, (int32_t)c, prod % c);
    kprintf("%% literal, unknown %q\n");
    kprintf("PASS\n");

    sim_halt();
}
