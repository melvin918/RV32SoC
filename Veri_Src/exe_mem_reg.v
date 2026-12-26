 `include "defines.v"

module exe_mem_reg (

    input wire clk_i,
    input wire rst_i,

    //from pipe_ctrl
    input wire [5:0] stall_i,

    //from interrupt_ctrl (trap / mret in MEM: flush the younger inst from EXE)
    input wire flush_i,

    //from exe
    input wire reg_we_i,
    input wire [`RADDR_WIDTH-1:0] reg_waddr_i,
    input wire [`RDATA_WIDTH-1:0] reg_wdata_i,

    input wire mem_we_i,
    input wire [`ADDR_WIDTH-1:0] mem_addr_i,
    input wire [`DATA_WIDTH-1:0] mem_data_i,
    input wire [3:0] mem_op_i,

    input wire csr_we_i,
    input wire [`CSR_ADDR_WIDTH-1:0] csr_waddr_i,
    input wire [`DATA_WIDTH-1:0] csr_wdata_i,

    input wire [`ADDR_WIDTH-1:0] inst_addr_i,
    input wire [`DATA_WIDTH-1:0] exception_i,
    input wire [`DATA_WIDTH-1:0] exception_val_i,

    input wire inst_valid_i,

    //to mem
    output reg reg_we_o,
    output reg [`RADDR_WIDTH-1:0] reg_waddr_o,
    output reg [`RDATA_WIDTH-1:0] reg_wdata_o,

    output reg mem_we_o,
    output reg [`ADDR_WIDTH-1:0] mem_addr_o,
    output reg [`DATA_WIDTH-1:0] mem_data_o,
    output reg [3:0] mem_op_o,
    
    output reg csr_we_o,
    output reg [`CSR_ADDR_WIDTH-1:0] csr_waddr_o,
    output reg [`DATA_WIDTH-1:0] csr_wdata_o,

    output reg [`ADDR_WIDTH-1:0] inst_addr_o,
    output reg [`DATA_WIDTH-1:0] exception_o,
    output reg [`DATA_WIDTH-1:0] exception_val_o,

    output reg inst_valid_o
);

    always @(posedge clk_i) begin
        if (rst_i == 1'b1) begin
            reg_we_o <= `WRITE_DISABLE;
            reg_waddr_o <= `ZERO_REG;
            reg_wdata_o <= `ZERO;
            mem_we_o <= `WRITE_DISABLE;
            mem_addr_o <= `ZERO;
            mem_data_o <= `ZERO;
            mem_op_o <= `MEM_NOP;
            csr_we_o <= `WRITE_DISABLE;
            csr_waddr_o <= {`CSR_ADDR_WIDTH{1'b0}};
            csr_wdata_o <= `ZERO;
            inst_addr_o <= `ZERO;
            exception_o <= `ZERO;
            exception_val_o <= `ZERO;
            inst_valid_o <= 1'b0;
        end
        else if ((stall_i[3] == `STOP) && (stall_i[4] == `STOP)) begin
            reg_we_o <= reg_we_o;
            reg_waddr_o <= reg_waddr_o;
            reg_wdata_o <= reg_wdata_o;
            mem_we_o <= mem_we_o;
            mem_addr_o <= mem_addr_o;
            mem_data_o <= mem_data_o;
            mem_op_o <= mem_op_o;
            csr_we_o <= csr_we_o;
            csr_waddr_o <= csr_waddr_o;
            csr_wdata_o <= csr_wdata_o;
            inst_addr_o <= inst_addr_o;
            exception_o <= exception_o;
            exception_val_o <= exception_val_o;
            inst_valid_o <= inst_valid_o;
        end
        else if ((stall_i[3] == `STOP) && (stall_i[4] == `NOSTOP)) begin
            reg_we_o <= `WRITE_DISABLE;
            reg_waddr_o <= `ZERO_REG;
            reg_wdata_o <= `ZERO;
            mem_we_o <= `WRITE_DISABLE;
            mem_addr_o <= `ZERO;
            mem_data_o <= `ZERO;
            mem_op_o <= `MEM_NOP;
            csr_we_o <= `WRITE_DISABLE;
            csr_waddr_o <= {`CSR_ADDR_WIDTH{1'b0}};
            csr_wdata_o <= `ZERO;
            inst_addr_o <= `ZERO;
            exception_o <= `ZERO;
            exception_val_o <= `ZERO;
            inst_valid_o <= 1'b0;
        end
        else if (flush_i == 1'b1) begin
            reg_we_o <= `WRITE_DISABLE;
            reg_waddr_o <= `ZERO_REG;
            reg_wdata_o <= `ZERO;
            mem_we_o <= `WRITE_DISABLE;
            mem_addr_o <= `ZERO;
            mem_data_o <= `ZERO;
            mem_op_o <= `MEM_NOP;
            csr_we_o <= `WRITE_DISABLE;
            csr_waddr_o <= {`CSR_ADDR_WIDTH{1'b0}};
            csr_wdata_o <= `ZERO;
            inst_addr_o <= `ZERO;
            exception_o <= `ZERO;
            exception_val_o <= `ZERO;
            inst_valid_o <= 1'b0;
        end
        else begin
            reg_we_o <= reg_we_i;
            reg_waddr_o <= reg_waddr_i;
            reg_wdata_o <= reg_wdata_i;
            mem_we_o <= mem_we_i;
            mem_addr_o <= mem_addr_i;
            mem_data_o <= mem_data_i;
            mem_op_o <= mem_op_i;
            csr_we_o <= csr_we_i;
            csr_waddr_o <= csr_waddr_i;
            csr_wdata_o <= csr_wdata_i;
            inst_addr_o <= inst_addr_i;
            exception_o <= exception_i;
            exception_val_o <= exception_val_i;
            inst_valid_o <= inst_valid_i;
        end
    end
    
endmodule
