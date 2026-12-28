#!/usr/bin/env bash
# Run riscv-tests (rv32ui + rv32um) on the Verilator model.
# Usage: ./run_isa.sh            -> run all tests
#        ./run_isa.sh add mulh   -> run only tests whose name matches

# ---------- (1) paths & tools ----------
RT=riscv-tests
ENV=isa_env
OUT=isa_build
SIM=${SIM:-./obj_dir/Vsoc_top}

GCC=riscv64-unknown-elf-gcc
OBJCOPY=riscv64-unknown-elf-objcopy
CFLAGS="-march=rv32im_zifencei -mabi=ilp32 -static -nostdlib -nostartfiles \
        -Wl,--no-warn-rwx-segments \
        -T $ENV/link.ld -I$ENV -I$RT/isa/macros/scalar"

# tests not supported by this CPU
#   ma_data : needs misaligned load / store in hardware, this CPU traps (cause 4 / 6)
SKIP="ma_data"

if [ ! -x "$SIM" ]; then
    echo "simulator $SIM not found, run 'make build_sim' first"
    exit 1
fi
mkdir -p "$OUT"

pass=0
total=0
failed=""

# ---------- (2) collect tests ----------
for src in $RT/isa/rv32ui/*.S $RT/isa/rv32um/*.S; do
    name=$(basename "$src" .S)
    suite=$(basename "$(dirname "$src")")

    case " $SKIP " in *" $name "*) continue ;; esac

    # optional name filter from command line
    if [ $# -gt 0 ]; then
        match=0
        for f in "$@"; do [ "$name" = "$f" ] && match=1; done
        [ $match -eq 0 ] && continue
    fi

    total=$((total + 1))
    elf=$OUT/$suite-$name.elf
    bin=$OUT/$suite-$name.bin

    # ---------- (3) compile .S -> .elf -> .bin ----------
    if ! $GCC $CFLAGS -o "$elf" "$src" 2> "$OUT/$suite-$name.log"; then
        printf "%-8s %-8s [COMPILE ERROR] see %s\n" "$suite" "$name" "$OUT/$suite-$name.log"
        failed="$failed $suite-$name"
        continue
    fi
    $OBJCOPY -O binary "$elf" "$bin"

    # ---------- (4) simulate, judge by exit code ----------
    output=$($SIM "$bin")
    rc=$?
    result=$(echo "$output" | tail -1)

    printf "%-8s %-8s %s\n" "$suite" "$name" "$result"
    if [ "$rc" -eq 0 ]; then
        pass=$((pass + 1))
    else
        failed="$failed $suite-$name"
    fi
done

# ---------- (5) summary ----------
echo "----------------------------------------"
echo "PASS $pass / $total"
if [ -n "$failed" ]; then
    echo "FAILED:$failed"
    exit 1
fi
exit 0
