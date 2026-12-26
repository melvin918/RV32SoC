`include "defines.v"

module mem_wb_reg (

    input wire clk_i,
    input wire rst_i,

    //from pipe_ctrl
    input wire [5:0] stall_i,

    //from interrupt_ctrl (trap: the inst in MEM must not commit)
    input wire flush_i,

    //from mem_
    input wire reg_we_i,
    input wire [`RADDR_WIDTH-1:0] reg_waddr_i,
    input wire [`RDATA_WIDTH-1:0] reg_wdata_i,

    input wire csr_we_i,
    input wire [`CSR_ADDR_WIDTH-1:0] csr_waddr_i,
    input wire [`DATA_WIDTH-1:0] csr_wdata_i,

    input wire inst_valid_i,
    
    //to regfile(wb)
    output reg reg_we_o,
    output reg [`RADDR_WIDTH-1:0] reg_waddr_o,
    output reg [`RDATA_WIDTH-1:0] reg_wdata_o,

    output reg csr_we_o,
    output reg [`CSR_ADDR_WIDTH-1:0] csr_waddr_o,
    output reg [`DATA_WIDTH-1:0] csr_wdata_o,

    output reg inst_valid_o

);

    always @(posedge clk_i) begin
        if (rst_i == 1'b1) begin
            reg_we_o <= `WRITE_DISABLE;
            reg_waddr_o <= `ZERO_REG;
            reg_wdata_o <= `ZERO;
            csr_we_o <= `WRITE_DISABLE;
            csr_waddr_o <= {`CSR_ADDR_WIDTH{1'b0}};
            csr_wdata_o <= `ZERO;
            inst_valid_o <= 1'b0;
        end
        else if ((stall_i[4] == `STOP) && (stall_i[5] == `STOP)) begin
            reg_we_o <= reg_we_o;
            reg_waddr_o <= reg_waddr_o;
            reg_wdata_o <= reg_wdata_o;
            csr_we_o <= csr_we_o;
            csr_waddr_o <= csr_waddr_o;
            csr_wdata_o <= csr_wdata_o;
            inst_valid_o <= inst_valid_o;
        end
        else if ((stall_i[4] == `STOP) && (stall_i[5] == `NOSTOP)) begin
            reg_we_o <= `WRITE_DISABLE;
            reg_waddr_o <= `ZERO_REG;
            reg_wdata_o <= `ZERO;
            csr_we_o <= `WRITE_DISABLE;
            csr_waddr_o <= {`CSR_ADDR_WIDTH{1'b0}};
            csr_wdata_o <= `ZERO;
            inst_valid_o <= 1'b0;
        end
        else if (flush_i == 1'b1) begin
            reg_we_o <= `WRITE_DISABLE;
            reg_waddr_o <= `ZERO_REG;
            reg_wdata_o <= `ZERO;
            csr_we_o <= `WRITE_DISABLE;
            csr_waddr_o <= {`CSR_ADDR_WIDTH{1'b0}};
            csr_wdata_o <= `ZERO;
            inst_valid_o <= 1'b0;
        end
        else begin
            reg_we_o <= reg_we_i;
            reg_waddr_o <= reg_waddr_i;
            reg_wdata_o <= reg_wdata_i;
            csr_we_o <= csr_we_i;
            csr_waddr_o <= csr_waddr_i;
            csr_wdata_o <= csr_wdata_i;
            inst_valid_o <= inst_valid_i;
        end  
    end
    
endmodule
