#!/usr/bin/env bash
# Run the official riscv-tests rv32mi (M-mode trap / csr) tests on the Verilator model.
# Usage: ./run_isa_mi.sh              -> all tests
#        ./run_isa_mi.sh illegal csr  -> only these tests
# The official env/p/riscv_test.h is used as is, except that the result goes to
# x26 (done) / x27 (pass) instead of tohost.

RT=riscv-tests
OUT=isa_build/mi
SIM=${SIM:-./obj_dir/Vsoc_top}
GCC=riscv64-unknown-elf-gcc
OBJCOPY=riscv64-unknown-elf-objcopy
OBJDUMP=riscv64-unknown-elf-objdump
CFLAGS="-march=rv32im_zicsr_zifencei -mabi=ilp32 -static -nostdlib -nostartfiles \
        -Wl,--no-warn-rwx-segments -T isa_env/link.ld -I$OUT/env/p -I$RT/isa/macros/scalar"

# not run by default: optional features this M-mode only CPU does not have
#   pmpaddr    : PMP registers (the test itself is only valid when PMP exists)
#   breakpoint : debug trigger registers (tselect / tdata1)
SKIP="pmpaddr breakpoint"

[ -x "$SIM" ] || { echo "simulator $SIM not found, run 'make build_sim' first"; exit 1; }
mkdir -p "$OUT/env/p"
cp $RT/env/encoding.h "$OUT/env/"
sed 's/^        sw TESTNUM, tohost, t5; .*\\$/        li x27, 0; addi t5, TESTNUM, -1; bnez t5, 99f; li x27, 1; 99: li x26, 1; \\/;
     s/^        sw zero, tohost + 4, t5; .*\\$/        \\/' \
    $RT/env/p/riscv_test.h > "$OUT/env/p/riscv_test.h"
grep -q "li x26, 1" "$OUT/env/p/riscv_test.h" || { echo "env patch failed"; exit 1; }

if [ $# -gt 0 ]; then tests="$*"; else 
    tests=""
    for f in $RT/isa/rv32mi/*.S; do
        name=$(basename "$f" .S)
        case " $SKIP " in *" $name "*) continue ;; esac
        tests="$tests $name"
    done
fi

pass=0; total=0; failed=""
for name in $tests; do
    total=$((total + 1))
    elf=$OUT/$name.elf
    if ! $GCC $CFLAGS -o "$elf" "$RT/isa/rv32mi/$name.S" 2> "$OUT/$name.log"; then
        printf "rv32mi %-18s [COMPILE ERROR] see %s\n" "$name" "$OUT/$name.log"
        failed="$failed $name"; continue
    fi
    $OBJCOPY -O binary "$elf" "$OUT/$name.bin"
    $OBJDUMP -d "$elf" > "$OUT/$name.dump"
    $SIM "$OUT/$name.bin" > "$OUT/$name.out"
    if [ $? -eq 0 ]; then
        pass=$((pass + 1))
        printf "rv32mi %-18s %s\n" "$name" "$(tail -1 "$OUT/$name.out")"
    else
        # official encoding: gp = (test number << 1) | 1, or | 1337 for a trap without handler
        gp=$(sed -n 's/.*x03 = \([0-9a-f]*\).*/\1/p' "$OUT/$name.out")
        case "$(tail -1 "$OUT/$name.out")" in
            *TIMEOUT*) result="[TIMEOUT]" ;;
            *)         result="[FAIL] test case $((0x$gp >> 1))" ;;
        esac
        printf "rv32mi %-18s %s\n" "$name" "$result"
        failed="$failed $name"
    fi
done
echo "----------------------------------------"
echo "PASS $pass / $total"
[ $# -gt 0 ] || echo "skipped (not supported): $SKIP"
[ -z "$failed" ] || { echo "FAILED:$failed"; exit 1; }
