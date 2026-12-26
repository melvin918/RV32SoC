`include "defines.v"


module soc_top (

  input logic clk_i,
  input logic rst_i,

  // external interrupt sources (level), id 1 ~ 4
  input logic [4:1] irq_src_i,

  output logic halt_o

);
    
    localparam NrDevices = 4;
    localparam DevConsole = 1;
    localparam DevClint = 2;
    localparam DevPlic = 3;
    localparam NrIrqSources = 4;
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

    assign cfg_device_addr_base [DevRam] = `MEM_OFFSET;      
    assign cfg_device_addr_mask [DevRam] = ~(MemSize - 1);   
    assign cfg_device_addr_base [DevConsole] = 32'h0020_0000;
    assign cfg_device_addr_mask [DevConsole] = ~32'h000F_FFFF;
    assign cfg_device_addr_base [DevClint] = 32'h0200_0000;
    assign cfg_device_addr_mask [DevClint] = ~32'h0000_FFFF;
    assign cfg_device_addr_base [DevPlic] = 32'h0C00_0000;
    assign cfg_device_addr_mask [DevPlic] = ~32'h03FF_FFFF;

    // interrupt lines (clint / plic -> core_top -> csr)
    logic timer_irq;
    logic software_irq;
    logic external_irq;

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

    core_top u_core_top (
        .clk_i (clk_i),
        .rst_i (rst_i),

        .irq_timer_i (timer_irq),
        .irq_software_i (software_irq),
        .irq_external_i (external_irq),

        .instr_ce_o (instr_ce),
        .instr_addr_o (instr_addr),
        .instr_rdata_i (instr_rdata),

        .data_req_o (host_req [HostCore]),
        .data_we_o (host_we [HostCore]),
        .data_be_o (host_be [HostCore]),
        .data_addr_o (host_addr [HostCore]),
        .data_wdata_o (host_wdata [HostCore]),
        .data_rdata_i (host_rdata [HostCore]),
        .data_err_i (host_err [HostCore])
    );

    dpram #(
        .RAM_SIZE (MemSize),
        .RAM_ADDR_WIDTH (MemAddrWidth)
    ) data_ram0 (
        .clk_i (clk_i),
        .rst_i (rst_i),

        .inst_ce_i (instr_ce),
        .pc_i (instr_addr),
        .inst_o (instr_rdata),

        .we_i (device_req [DevRam] & device_we [DevRam]),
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

        .irq_src_i (irq_src_i),
        .irq_external_o (external_irq)
    );

    assign device_rvalid [DevRam] = device_req [DevRam];
    assign device_err [DevRam] = 1'b0;

endmodule

