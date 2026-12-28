`include "defines.v"


module soc_top #(
  parameter REBOOT_ADDR = 32'h0000_0000,       // first pc after reset, `ROM_BASE = boot rom
  parameter int ICACHE_EN = 0,                  // 1 = 4 KiB instruction cache
  parameter int IMEM_LATENCY = 0,              // extra clk before the RAM answers a fetch
  parameter int DCACHE_EN = 0,                  // 1 = 4 KiB write-back data cache
  parameter int DMEM_LATENCY = 0,              // extra clk before the RAM finishes a load / store
  parameter string BootFile = ""               // boot rom image, one 32-bit hex word per line
)(

  input logic clk_i,
  input logic rst_i,

  // gpio pins
  input logic [7:0] gpio_i,
  output logic [7:0] gpio_o,
  output logic [7:0] gpio_oe_o,

  // uart lines, 1 = idle
  input logic uart_rx_i,
  output logic uart_tx_o,

  // i2c lines, open drain : oe = 1 pulls the line to 0
  input logic i2c_scl_i,
  output logic i2c_scl_oe_o,
  input logic i2c_sda_i,
  output logic i2c_sda_oe_o,

  output logic halt_o

);
    
    localparam NrDevices = 9;
    localparam DevConsole = 1;
    localparam DevClint = 2;
    localparam DevPlic = 3;
    localparam DevGpio = 4;
    localparam DevTimer = 5;
    localparam DevUart = 6;
    localparam DevI2c = 7;
    localparam DevRom = 8;
    localparam NrIrqSources = 4;
    localparam NrGpioPins = 8;
    localparam NrHosts = 1;
    localparam HostCore = 0;
    localparam DevRam = 0;
    localparam MemSize = `MEM_SIZE;
    localparam MemAddrWidth = `PART_ADDR_WIDTH;

    // host
    logic host_req [NrHosts];
    logic [`ADDR_WIDTH-1:0] host_addr [NrHosts];
    logic host_we [NrHosts];
    logic [`DATA_WIDTH/8-1:0] host_be [NrHosts];
    logic [`DATA_WIDTH-1:0] host_wdata [NrHosts];

    logic host_gnt [NrHosts];
    logic host_rvalid [NrHosts];
    logic [`DATA_WIDTH-1:0] host_rdata [NrHosts];
    logic host_err [NrHosts];

    // device
    logic device_rvalid [NrDevices];
    logic [`DATA_WIDTH-1:0] device_rdata [NrDevices];
    logic device_err [NrDevices];

    logic device_req [NrDevices];
    logic [`ADDR_WIDTH-1:0] device_addr [NrDevices];
    logic device_we [NrDevices];
    logic [`DATA_WIDTH/8-1:0] device_be [NrDevices];
    logic [`DATA_WIDTH-1:0] device_wdata [NrDevices];

    logic [`ADDR_WIDTH-1:0] cfg_device_addr_base [NrDevices];
    logic [`ADDR_WIDTH-1:0] cfg_device_addr_mask [NrDevices];

    logic instr_ce;
    logic [`ADDR_WIDTH-1:0] instr_addr;
    logic [`DATA_WIDTH-1:0] instr_rdata;
    logic [`DATA_WIDTH-1:0] ram_instr_rdata;
    logic [`DATA_WIDTH-1:0] rom_instr_rdata;
    logic instr_sel_rom;                             // 1 = pc is in the boot rom
    logic instr_kill;
    logic instr_stall;
    logic icache_inval;
    logic ram_fetch;                                 // IF wants an instruction from RAM

    // instruction side of the RAM (icache or IF -> mem_delay -> dpram)
    logic imem_req;
    logic [`ADDR_WIDTH-1:0] imem_addr;
    logic imem_rvalid;
    logic [`DATA_WIDTH-1:0] imem_rdata;

    // data side (core -> dcache or directly -> bus)
    logic data_req;
    logic data_we;
    logic [`DATA_WIDTH/8-1:0] data_be;
    logic [`ADDR_WIDTH-1:0] data_addr;
    logic [`DATA_WIDTH-1:0] data_wdata;
    logic [`DATA_WIDTH-1:0] data_rdata;
    logic data_err;
    logic data_stall;
    logic dcache_clean;
    logic dcache_clean_done;

    assign cfg_device_addr_base [DevRam] = `MEM_OFFSET;      
    assign cfg_device_addr_mask [DevRam] = ~(MemSize - 1);   
    assign cfg_device_addr_base [DevConsole] = 32'h0020_0000;
    assign cfg_device_addr_mask [DevConsole] = ~32'h000F_FFFF;
    assign cfg_device_addr_base [DevClint] = 32'h0200_0000;
    assign cfg_device_addr_mask [DevClint] = ~32'h0000_FFFF;
    assign cfg_device_addr_base [DevPlic] = 32'h0C00_0000;
    assign cfg_device_addr_mask [DevPlic] = ~32'h03FF_FFFF;
    assign cfg_device_addr_base [DevGpio] = 32'h1000_0000;
    assign cfg_device_addr_mask [DevGpio] = ~32'h0000_0FFF;
    assign cfg_device_addr_base [DevTimer] = 32'h1000_1000;
    assign cfg_device_addr_mask [DevTimer] = ~32'h0000_0FFF;
    assign cfg_device_addr_base [DevUart] = 32'h1000_2000;
    assign cfg_device_addr_mask [DevUart] = ~32'h0000_0FFF;
    assign cfg_device_addr_base [DevI2c] = 32'h1000_3000;
    assign cfg_device_addr_mask [DevI2c] = ~32'h0000_0FFF;
    assign cfg_device_addr_base [DevRom] = `ROM_BASE;
    assign cfg_device_addr_mask [DevRom] = ~(`ROM_SIZE - 1);

    // instruction fetch does not use the bus : pick rom or ram by address
    assign instr_sel_rom = ((instr_addr & ~(`ROM_SIZE - 1)) == `ROM_BASE);
    assign instr_rdata = (instr_sel_rom == 1'b1) ? rom_instr_rdata : ram_instr_rdata;
    // the boot rom is not cached; a pc outside RAM is a fetch fault, nothing to read
    assign ram_fetch = instr_ce && !instr_kill && (instr_addr < `MEM_SIZE);

    generate
        if (ICACHE_EN != 0) begin : gen_icache
            icache icache0 (
                .clk_i (clk_i),
                .rst_i (rst_i),

                .req_i (ram_fetch),
                .addr_i (instr_addr),
                .inst_o (ram_instr_rdata),
                .stall_o (instr_stall),

                .inval_i (icache_inval),

                .mem_req_o (imem_req),
                .mem_addr_o (imem_addr),
                .mem_rvalid_i (imem_rvalid),
                .mem_rdata_i (imem_rdata)
            );
        end
        else begin : gen_no_icache
            assign imem_req = ram_fetch;
            assign imem_addr = instr_addr;
            assign ram_instr_rdata = imem_rdata;
            assign instr_stall = ram_fetch && !imem_rvalid;
        end
    endgenerate

    mem_delay #(
        .Latency (IMEM_LATENCY),
        .BurstBytes ((ICACHE_EN != 0) ? 16 : 4)
    ) imem_delay0 (
        .clk_i (clk_i),
        .rst_i (rst_i),
        .req_i (imem_req),
        .addr_i (imem_addr),
        .rvalid_o (imem_rvalid)
    );

    generate
        if (DCACHE_EN != 0) begin : gen_dcache
            dcache dcache0 (
                .clk_i (clk_i),
                .rst_i (rst_i),

                .req_i (data_req),
                .we_i (data_we),
                .be_i (data_be),
                .addr_i (data_addr),
                .wdata_i (data_wdata),
                .rdata_o (data_rdata),
                .err_o (data_err),
                .stall_o (data_stall),

                .clean_i (dcache_clean),
                .clean_done_o (dcache_clean_done),

                .mem_req_o (host_req [HostCore]),
                .mem_we_o (host_we [HostCore]),
                .mem_be_o (host_be [HostCore]),
                .mem_addr_o (host_addr [HostCore]),
                .mem_wdata_o (host_wdata [HostCore]),
                .mem_rvalid_i (host_rvalid [HostCore]),
                .mem_rdata_i (host_rdata [HostCore]),
                .mem_err_i (host_err [HostCore])
            );
        end
        else begin : gen_no_dcache
            assign host_req [HostCore] = data_req;
            assign host_we [HostCore] = data_we;
            assign host_be [HostCore] = data_be;
            assign host_addr [HostCore] = data_addr;
            assign host_wdata [HostCore] = data_wdata;
            assign data_rdata = host_rdata [HostCore];
            assign data_err = host_err [HostCore];
            // only the RAM can be slow, the other devices answer at once
            assign data_stall = device_req [DevRam] && !device_rvalid [DevRam];
            assign dcache_clean_done = 1'b1;
        end
    endgenerate

    mem_delay #(
        .Latency (DMEM_LATENCY),
        .BurstBytes ((DCACHE_EN != 0) ? 16 : 4),
        .Restart ((DCACHE_EN != 0) ? 0 : 1)
    ) dmem_delay0 (
        .clk_i (clk_i),
        .rst_i (rst_i),
        .req_i (device_req [DevRam]),
        .addr_i (device_addr [DevRam]),
        .rvalid_o (device_rvalid [DevRam])
    );

    // interrupt lines (clint / plic -> core_top -> csr)
    logic timer_irq;
    logic software_irq;
    logic external_irq;

    // device interrupt lines (device -> plic)
    logic gpio_irq;
    logic gptimer_irq;                               // timer_irq is the clint one
    logic uart_irq;
    logic i2c_irq;

    bus #(
        .NrDevices (NrDevices),
        .NrHosts (NrHosts),
        .DataWidth (`DATA_WIDTH),
        .AddressWidth (`ADDR_WIDTH)
    ) u_bus (
        .clk_i (clk_i),
        .rst_i (rst_i),

        .host_req_i (host_req),
        .host_gnt_o (host_gnt),
        .host_addr_i (host_addr),
        .host_be_i (host_be),
        .host_we_i (host_we),
        .host_wdata_i (host_wdata),
        .host_rvalid_o (host_rvalid),
        .host_rdata_o (host_rdata),
        .host_err_o (host_err),

        .device_req_o (device_req),
        .device_addr_o (device_addr),
        .device_we_o (device_we),
        .device_be_o (device_be),
        .device_wdata_o (device_wdata),
        .device_rvalid_i (device_rvalid),
        .device_rdata_i (device_rdata),
        .device_err_i (device_err),

        .cfg_device_addr_base (cfg_device_addr_base),
        .cfg_device_addr_mask (cfg_device_addr_mask)
    );

    core_top #(
        .REBOOT_ADDR (REBOOT_ADDR)
    ) u_core_top (
        .clk_i (clk_i),
        .rst_i (rst_i),

        .irq_timer_i (timer_irq),
        .irq_software_i (software_irq),
        .irq_external_i (external_irq),

        .instr_ce_o (instr_ce),
        .instr_addr_o (instr_addr),
        .instr_rdata_i (instr_rdata),
        .instr_stall_i (instr_stall),
        .data_stall_i (data_stall),
        .dcache_clean_o (dcache_clean),
        .dcache_clean_done_i (dcache_clean_done),
        .instr_kill_o (instr_kill),
        .icache_inval_o (icache_inval),

        .data_req_o (data_req),
        .data_we_o (data_we),
        .data_be_o (data_be),
        .data_addr_o (data_addr),
        .data_wdata_o (data_wdata),
        .data_rdata_i (data_rdata),
        .data_err_i (data_err)
    );

    dpram #(
        .RAM_SIZE (MemSize),
        .RAM_ADDR_WIDTH (MemAddrWidth)
    ) data_ram0 (
        .clk_i (clk_i),
        .rst_i (rst_i),

        .inst_ce_i (imem_req),
        .pc_i (imem_addr),
        .inst_o (imem_rdata),

        .we_i (device_rvalid [DevRam] & device_we [DevRam]),
        .addr_i (device_addr [DevRam]),
        .w_data_i (device_wdata [DevRam]),
        .r_data_o (device_rdata [DevRam])
    );

    console #(
        .LogName("./log/console.log")
    ) console0 (
        .clk_i (clk_i),
        .rst_i (rst_i),

        .req_i (device_req [DevConsole]),
        .we_i (device_we [DevConsole]),
        .be_i (device_be [DevConsole]),
        .addr_i (device_addr [DevConsole]),
        .wdata_i (device_wdata [DevConsole]),
        
        .rvalid_o (device_rvalid [DevConsole]),
        .rdata_o (device_rdata [DevConsole]),
        .err_o (device_err [DevConsole]),
        .halt_o (halt_o)
    );

    clint clint0 (
        .clk_i (clk_i),
        .rst_i (rst_i),

        .req_i (device_req [DevClint]),
        .we_i (device_we [DevClint]),
        .be_i (device_be [DevClint]),
        .addr_i (device_addr [DevClint]),
        .wdata_i (device_wdata [DevClint]),

        .rvalid_o (device_rvalid [DevClint]),
        .rdata_o (device_rdata [DevClint]),
        .err_o (device_err [DevClint]),

        .timer_irq_o (timer_irq),
        .software_irq_o (software_irq)
    );

    plic #(
        .NrSources (NrIrqSources)
    ) plic0 (
        .clk_i (clk_i),
        .rst_i (rst_i),

        .req_i (device_req [DevPlic]),
        .we_i (device_we [DevPlic]),
        .be_i (device_be [DevPlic]),
        .addr_i (device_addr [DevPlic]),
        .wdata_i (device_wdata [DevPlic]),

        .rvalid_o (device_rvalid [DevPlic]),
        .rdata_o (device_rdata [DevPlic]),
        .err_o (device_err [DevPlic]),

        .irq_src_i ({i2c_irq, uart_irq, gptimer_irq, gpio_irq}), // id 4, 3, 2, 1
        .irq_external_o (external_irq)
    );

    gpio #(
        .NrPins (NrGpioPins)
    ) gpio0 (
        .clk_i (clk_i),
        .rst_i (rst_i),

        .req_i (device_req [DevGpio]),
        .we_i (device_we [DevGpio]),
        .be_i (device_be [DevGpio]),
        .addr_i (device_addr [DevGpio]),
        .wdata_i (device_wdata [DevGpio]),

        .rvalid_o (device_rvalid [DevGpio]),
        .rdata_o (device_rdata [DevGpio]),
        .err_o (device_err [DevGpio]),

        .gpio_i (gpio_i),
        .gpio_o (gpio_o),
        .gpio_oe_o (gpio_oe_o),
        .irq_o (gpio_irq)
    );

    timer timer0 (
        .clk_i (clk_i),
        .rst_i (rst_i),

        .req_i (device_req [DevTimer]),
        .we_i (device_we [DevTimer]),
        .be_i (device_be [DevTimer]),
        .addr_i (device_addr [DevTimer]),
        .wdata_i (device_wdata [DevTimer]),

        .rvalid_o (device_rvalid [DevTimer]),
        .rdata_o (device_rdata [DevTimer]),
        .err_o (device_err [DevTimer]),

        .irq_o (gptimer_irq)
    );

    uart uart0 (
        .clk_i (clk_i),
        .rst_i (rst_i),

        .req_i (device_req [DevUart]),
        .we_i (device_we [DevUart]),
        .be_i (device_be [DevUart]),
        .addr_i (device_addr [DevUart]),
        .wdata_i (device_wdata [DevUart]),

        .rvalid_o (device_rvalid [DevUart]),
        .rdata_o (device_rdata [DevUart]),
        .err_o (device_err [DevUart]),

        .rx_i (uart_rx_i),
        .tx_o (uart_tx_o),
        .irq_o (uart_irq)
    );

    i2c i2c0 (
        .clk_i (clk_i),
        .rst_i (rst_i),

        .req_i (device_req [DevI2c]),
        .we_i (device_we [DevI2c]),
        .be_i (device_be [DevI2c]),
        .addr_i (device_addr [DevI2c]),
        .wdata_i (device_wdata [DevI2c]),

        .rvalid_o (device_rvalid [DevI2c]),
        .rdata_o (device_rdata [DevI2c]),
        .err_o (device_err [DevI2c]),

        .scl_i (i2c_scl_i),
        .scl_oe_o (i2c_scl_oe_o),
        .sda_i (i2c_sda_i),
        .sda_oe_o (i2c_sda_oe_o),
        .irq_o (i2c_irq)
    );

    boot_rom #(
        .SizeBytes (`ROM_SIZE),
        .InitFile (BootFile)
    ) boot_rom0 (
        .inst_ce_i (instr_ce && instr_sel_rom),
        .pc_i (instr_addr),
        .inst_o (rom_instr_rdata),

        .req_i (device_req [DevRom]),
        .we_i (device_we [DevRom]),
        .addr_i (device_addr [DevRom]),

        .rvalid_o (device_rvalid [DevRom]),
        .rdata_o (device_rdata [DevRom]),
        .err_o (device_err [DevRom])
    );

    assign device_err [DevRam] = 1'b0;

endmodule

