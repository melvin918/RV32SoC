#include <stdio.h>
#include <string>
#include <assert.h>
#include "Vsoc_top.h"
#include "Vsoc_top__Syms.h"
#include "Vsoc_top_dpram__R200000_RB15.h"
#include "verilated_vcd_c.h"


#define MAX_SIM_CYCLE 50000
vluint64_t main_time = 0; 

using namespace std;
void sim_mem_load_bin(Vsoc_top_dpram__R200000_RB15* rom, string filename);
uint32_t sim_regs_read(Vsoc_top_regfile* regs, uint32_t addr);

double sc_time_stamp() {
    return (main_time);
 }

 void one_cycle(Vsoc_top *top, VerilatedVcdC* tfp) {

    top->clk_i = 0;
    top->eval ();
    main_time += 5;
    if (tfp) tfp->dump(main_time);
    top->clk_i = 1;
    top->eval ();
    main_time += 5;
    if (tfp) tfp->dump(main_time);
 }

// board model: a driven pin shows its own output value,
// pin 4 ~ 7 are wired to pin 0 ~ 3, every other pin gets ext (default 0)
uint8_t gpio_pins(Vsoc_top *top, uint8_t ext) {
    uint8_t oe = top->gpio_oe_o;
    uint8_t driven = top->gpio_o & oe;
    uint8_t wire = driven << 4;
    return driven | ((wire | ext) & ~oe);
}

// board model: i2c memory chip, 256 bytes at address 0x50.
// the first byte written is the memory address, then data (write or read) goes on from there
struct I2cMem {
    uint8_t mem[256] = {};
    uint8_t shift = 0, ptr = 0;
    int bits = 0;                            // rising scl edges in this byte, 9 = ack done
    bool scl = true, sda = true;             // lines in the last clk
    bool active = false, selected = false, reading = false, is_addr = false, is_ptr = false;
    bool sda_oe = false;                     // the chip pulls sda to 0

    void step(bool new_scl, bool new_sda) {
        if (scl && new_scl && sda && !new_sda) {             // START
            active = true; is_addr = true; selected = false; reading = false; bits = 0;
        }
        else if (scl && new_scl && !sda && new_sda) {        // STOP
            active = false; selected = false; sda_oe = false;
        }
        else if (active && !scl && new_scl) {                // scl rises: read the line
            if (bits < 8)
                shift = (shift << 1) | new_sda;
            else if (reading && !is_addr && new_sda)
                selected = false;                            // master NACK: no more data
            bits++;
        }
        else if (active && scl && !new_scl)                  // scl falls: change the line
            fall();
        scl = new_scl;
        sda = new_sda;
    }

    void fall() {
        if (bits == 8) {                                     // ack bit
            if (is_addr) {
                selected = (shift >> 1) == 0x50;
                reading = shift & 1;
                is_ptr = !reading;
                sda_oe = selected;
            }
            else if (reading)
                sda_oe = false;                              // the master answers
            else {
                sda_oe = selected;
                if (selected && is_ptr) ptr = shift;
                else if (selected) mem[ptr++] = shift;
                is_ptr = false;
            }
            return;
        }
        if (bits == 9) {                                     // next byte
            bits = 0;
            is_addr = false;
            if (reading && selected) out = mem[ptr++];
        }
        sda_oe = reading && selected && !is_addr && !((out >> (7 - bits)) & 1);
    }
    uint8_t out = 0;
};

int main(int argc,char **argv) {

    Verilated::commandArgs(argc,argv);
    Verilated::traceEverOn(true); 

    if (argc < 2) {
        printf("Please provide riscv test elf file\n");
        return -1;
    }

    // --ext-irq : bit 1 of x25 drives gpio pin 0 (the gpio is PLIC source 1)
    // --max-cycles=N : timeout, default MAX_SIM_CYCLE
    // --no-trace     : no wave.vcd (long runs: the file would be many GB)
    // --halt-only    : C programs: stop only on halt. x26 = 1 (done) / x27 (pass) is
    //                  the assembly tests' rule, but the compiler uses x26 as it likes
    bool halt_only = false;
    bool ext_irq = false;
    bool trace = true;
    long long max_cycles = MAX_SIM_CYCLE;
    for (int i = 2; i < argc; i++) {
        string arg = argv[i];
        if (arg == "--ext-irq")
            ext_irq = true;
        else if (arg == "--halt-only")
            halt_only = true;
        else if (arg == "--no-trace")
            trace = false;
        else if (arg.rfind("--max-cycles=", 0) == 0)
            max_cycles = atoll(arg.c_str() + 13);
        else {
            printf("unknown option %s\n", argv[i]);
            return -1;
        }
    }

    VerilatedVcdC* tfp = new VerilatedVcdC(); 

    Vsoc_top *top = new Vsoc_top("soc_top");
    if (trace) {
        top->trace(tfp, 0);
        tfp->open("wave.vcd");
    }
    else {
        delete tfp;
        tfp = nullptr;
    }

    sim_mem_load_bin(top->soc_top->data_ram0, string(argv[1]));
    
    top->gpio_i = 0;
    top->uart_rx_i = 1;
    top->i2c_scl_i = 1;
    top->i2c_sda_i = 1;
    I2cMem i2c_mem;
    top->rst_i = 1;
    for (int i = 0 ; i < 5 ; i ++)
        one_cycle(top, tfp);

    top->rst_i = 0;    
    
    long long cycles = 0;
    bool done   = false;
    bool halted = false;

    for (cycles = 0; cycles < max_cycles; cycles++) {
        one_cycle(top, tfp);
        uint32_t ext = ext_irq ? sim_regs_read(top->soc_top->u_core_top->regfile0, 25) : 0;
        top->gpio_i = gpio_pins(top, (ext >> 1) & 0x1);
        top->uart_rx_i = top->uart_tx_o;     // board model: tx is wired back to rx
        // i2c: a line is 1 only when nobody pulls it to 0
        top->i2c_scl_i = !top->i2c_scl_oe_o;
        top->i2c_sda_i = !(top->i2c_sda_oe_o || i2c_mem.sda_oe);
        i2c_mem.step(top->i2c_scl_i, top->i2c_sda_i);
        if (top->halt_o) {
            halted = true;
            break;
        }
        if (!halt_only && sim_regs_read(top->soc_top->u_core_top->regfile0, 26) == 1) {
            done = true;
            break;
        }
    }
    
    for (int i=0; i<32;i++) {
        int x = sim_regs_read(top->soc_top->u_core_top->regfile0, i);        
        printf(" x%02d = %08x ", i, x);
        if (i%4==3) printf("\n");
    }

    uint32_t pass = sim_regs_read(top->soc_top->u_core_top->regfile0, 27);
    uint32_t gp   = sim_regs_read(top->soc_top->u_core_top->regfile0, 3);
    int ret;

    if (halted) {
        printf("[HALT] software request, %lld cycles\n", cycles);
        ret = 0;
    }
    else if (!done) {
        printf("[TIMEOUT] after %lld cycles, gp = %u\n", cycles, gp);
        ret = 2;
    }
    else if (pass == 1) {
        printf("[PASS] %lld cycles\n", cycles);
        ret = 0;
    } 
    else {
        printf("[FAIL] test case %u, %lld cycles\n", gp, cycles);
        ret = 1;
    }

    top->final();
    if (tfp) tfp->close();
    delete top;
    return ret;
}
