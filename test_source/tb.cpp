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
    tfp->dump(main_time);
    top->clk_i = 1;
    top->eval ();
    main_time += 5;
    tfp->dump(main_time);
 }

// board model: a driven pin shows its own output value,
// pin 4 ~ 7 are wired to pin 0 ~ 3, every other pin gets ext (default 0)
uint8_t gpio_pins(Vsoc_top *top, uint8_t ext) {
    uint8_t oe = top->gpio_oe_o;
    uint8_t driven = top->gpio_o & oe;
    uint8_t wire = driven << 4;
    return driven | ((wire | ext) & ~oe);
}

int main(int argc,char **argv) {

    Verilated::commandArgs(argc,argv);
    Verilated::traceEverOn(true); 

    if (argc < 2) {
        printf("Please provide riscv test elf file\n");
        return -1;
    }

    // --ext-irq : model external devices, bit 4 of x25 = interrupt line of source 4,
    //             bit 1 of x25 = gpio pin 0 (the gpio is source 1; source 2 = timer, 3 = uart)
    bool ext_irq = (argc > 2) && (string(argv[2]) == "--ext-irq");

    VerilatedVcdC* tfp = new VerilatedVcdC(); 

    Vsoc_top *top = new Vsoc_top("soc_top");
    top->trace(tfp, 0);
    tfp->open("wave.vcd"); 

    sim_mem_load_bin(top->soc_top->data_ram0, string(argv[1]));
    
    top->irq_src_i = 0;
    top->gpio_i = 0;
    top->uart_rx_i = 1;
    top->rst_i = 1;
    for (int i = 0 ; i < 5 ; i ++)
        one_cycle(top, tfp);

    top->rst_i = 0;    
    
    int cycles = 0;
    bool done   = false;
    bool halted = false;

    for (cycles = 0; cycles < MAX_SIM_CYCLE; cycles++) {
        one_cycle(top, tfp);
        uint32_t ext = ext_irq ? sim_regs_read(top->soc_top->u_core_top->regfile0, 25) : 0;
        top->irq_src_i = (ext >> 4) & 0x1;
        top->gpio_i = gpio_pins(top, (ext >> 1) & 0x1);
        top->uart_rx_i = top->uart_tx_o;     // board model: tx is wired back to rx
        if (top->halt_o) {
            halted = true;
            break;
        }
        if (sim_regs_read(top->soc_top->u_core_top->regfile0, 26) == 1) {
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
        printf("[HALT] software request, %d cycles\n", cycles);
        ret = 0;
    }
    else if (!done) {
        printf("[TIMEOUT] after %d cycles, gp = %u\n", cycles, gp);
        ret = 2;
    }
    else if (pass == 1) {
        printf("[PASS] %d cycles\n", cycles);
        ret = 0;
    } 
    else {
        printf("[FAIL] test case %u, %d cycles\n", gp, cycles);
        ret = 1;
    }

    top->final();
    tfp->close();
    delete top;
    return ret;
}
