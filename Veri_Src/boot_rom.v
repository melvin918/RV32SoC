`include "defines.v"

module boot_rom #(
    parameter int SizeBytes = 4096,
    parameter string InitFile = ""
)(
    
    input logic inst_ce_i,
    input logic [`ADDR_WIDTH-1:0] pc_i,
    output logic [`DATA_WIDTH-1:0] inst_o,

    input logic req_i,
    input logic we_i,
    input logic [`ADDR_WIDTH-1:0] addr_i,
    
    output logic rvalid_o,
    output logic [`DATA_WIDTH-1:0] rdata_o,
    output logic err_o
);
    
    localparam int NrWords = SizeBytes / 4;
    localparam int IdxWidth = $clog2(NrWords);

    logic [`DATA_WIDTH-1:0] mem [NrWords];

    initial begin
        for (int i = 0; i < NrWords; i++)
            mem[i] = '0; 
        if (InitFile != "")
            $readmemh(InitFile, mem);
    end

    logic [IdxWidth-1:0] data_idx;
    assign data_idx = addr_i[IdxWidth+1:2];

    always_comb begin
        rdata_o = mem[data_idx];
    end

    logic [IdxWidth-1:0] inst_idx;
    assign inst_idx = pc_i[IdxWidth+1:2];

    always_comb begin
        if (inst_ce_i == 1'b0)
            inst_o = `ZERO;
        else
            inst_o = mem[inst_idx];
    end

    assign rvalid_o = req_i;
    assign err_o = we_i;

endmodule

