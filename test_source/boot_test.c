/* boot_test.c : sub-step 3 check for link.ld + boot.S (no util/kprintf yet)
 * expect on console:
 *   boot_test
 *   .rodata OK
 *   .data OK
 *   .bss OK
 *   stack OK
 *   DONE
 * then main returns -> boot.S writes SIM_CTRL -> [HALT]
 */

#define CONSOLE_CHAR_OUT  (*(volatile unsigned char *)0x00200004)

/* .rodata : string constants */
static const char banner[] = "boot_test\n";

/* .data / .sdata : initialised globals (value comes from the .bin image) */
int          data_word  = 0x12345678;
static int   data_small = 49;

/* .bss / .sbss : must be zero after boot.S */
static int   bss_word;
static int   bss_array[16];

static void put_char(char c)
{
    CONSOLE_CHAR_OUT = (unsigned char)c;
}

static void put_str(const char *s)
{
    while (*s)
        put_char(*s++);
}

static void report(const char *name, int ok)
{
    put_str(name);
    put_str(ok ? " OK\n" : " FAIL\n");
}

/* recursion: every level pushes ra / s0 onto the stack */
static unsigned int fact(unsigned int n)
{
    if (n <= 1)
        return 1;
    return n * fact(n - 1);
}

int main(void)
{
    int ok;

    /* 1. .rodata reachable */
    put_str(banner);
    report(".rodata", banner[0] == 'b' && banner[9] == '\n');

    /* 2. .data holds its initial value, and is writable */
    ok = (data_word == 0x12345678) && (data_small == 49);
    data_word += 1;
    ok = ok && (data_word == 0x12345679);
    report(".data", ok);

    /* 3. .bss cleared by boot.S */
    ok = (bss_word == 0);
    for (int i = 0; i < 16; i++)
        if (bss_array[i] != 0)
            ok = 0;
    bss_word = 5;
    ok = ok && (bss_word == 5);
    report(".bss", ok);

    /* 4. stack works (10! = 3628800) */
    report("stack", fact(10) == 3628800u);

    put_str("DONE\n");
    return 0;   /* back to boot.S -> sim_halt */
}
