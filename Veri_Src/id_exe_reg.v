`include "defines.v"

module id_exe_reg (
    input wire clk_i,
    input wire rst_i,

    //from pipe_ctrl
    input wire [5:0] stall_i,
    input wire flush_jump_i,

    //from id
    input wire [`DATA_WIDTH-1:0] inst_i,
    input wire [`ADDR_WIDTH-1:0] inst_addr_i,
    input wire [`RDATA_WIDTH-1:0] op1_i,  
    input wire [`RDATA_WIDTH-1:0] op2_i,  
    input wire reg_we_i,
    input wire [`RADDR_WIDTH-1:0] reg_waddr_i,
    
    input wire csr_we_i,
    input wire [`CSR_ADDR_WIDTH-1:0] csr_addr_i,

    input wire [`DATA_WIDTH-1:0] exception_i,
    input wire [`DATA_WIDTH-1:0] exception_val_i,

    input wire inst_valid_i,
    input wire pred_taken_i,
    input wire [`ADDR_WIDTH-1:0] pred_target_i,

    //to exe
    output reg [`DATA_WIDTH-1:0] inst_o,
    output reg [`ADDR_WIDTH-1:0] inst_addr_o,
    output reg [`RDATA_WIDTH-1:0] op1_o,  
    output reg [`RDATA_WIDTH-1:0] op2_o,
    output reg reg_we_o,
    output reg [`RADDR_WIDTH-1:0] reg_waddr_o,

    output reg csr_we_o,
    output reg [`CSR_ADDR_WIDTH-1:0] csr_addr_o,

    output reg [`DATA_WIDTH-1:0] exception_o,
    output reg [`DATA_WIDTH-1:0] exception_val_o,

    output reg inst_valid_o,
    output reg pred_taken_o,
    output reg [`ADDR_WIDTH-1:0] pred_target_o,

    output reg inst_is_load_o,
    output reg [`RADDR_WIDTH-1:0] rd_o
);
    wire[6:0] opcode = inst_i[6:0];

    always @(posedge clk_i) begin
        if (rst_i == 1'b1) begin
            inst_o <= `NOP;
            inst_addr_o <= `ZERO;
            op1_o <= `ZERO;
            op2_o <= `ZERO;
            reg_we_o <= `WRITE_DISABLE;
            reg_waddr_o <= `ZERO_REG; 
            inst_is_load_o <= 1'b0;
            rd_o <= `ZERO_REG;
            csr_we_o <= `WRITE_DISABLE;
            csr_addr_o <= {`CSR_ADDR_WIDTH{1'b0}};
            exception_o <= `ZERO;
            exception_val_o <= `ZERO;
            inst_valid_o <= 1'b0;
            pred_taken_o <= 1'b0;
            pred_target_o <= `ZERO;
        end
        else if ((stall_i[2] == `STOP) && (stall_i[3] == `STOP)) begin
            inst_o <= inst_o;
            inst_addr_o <= inst_addr_o;
            op1_o <= op1_o;
            op2_o <= op2_o;
            reg_we_o <= reg_we_o;
            reg_waddr_o <= reg_waddr_o;
            inst_is_load_o <= inst_is_load_o;
            rd_o <= rd_o;
            csr_we_o <= csr_we_o;
            csr_addr_o <= csr_addr_o;
            exception_o <= exception_o;
            exception_val_o <= exception_val_o;
            inst_valid_o <= inst_valid_o;
            pred_taken_o <= pred_taken_o;
            pred_target_o <= pred_target_o;
        end
        else if ((stall_i[2] == `STOP) && (stall_i[3] == `NOSTOP)) begin
            inst_o <= `NOP;
            inst_addr_o <= `ZERO;
            op1_o <= `ZERO;
            op2_o <= `ZERO;
            reg_we_o <= `WRITE_DISABLE;
            reg_waddr_o <= `ZERO_REG; 
            inst_is_load_o <= 1'b0;
            rd_o <= `ZERO_REG;
            csr_we_o <= `WRITE_DISABLE;
            csr_addr_o <= {`CSR_ADDR_WIDTH{1'b0}};
            exception_o <= `ZERO;
            exception_val_o <= `ZERO;
            inst_valid_o <= 1'b0;
            pred_taken_o <= 1'b0;
            pred_target_o <= `ZERO;
        end
        else if (flush_jump_i == 1'b1) begin
            inst_o <= `NOP;
            inst_addr_o <= `ZERO;
            op1_o <= `ZERO;
            op2_o <= `ZERO;
            reg_we_o <= `WRITE_DISABLE;
            reg_waddr_o <= `ZERO_REG; 
            inst_is_load_o <= 1'b0;
            rd_o <= `ZERO_REG;
            csr_we_o <= `WRITE_DISABLE;
            csr_addr_o <= {`CSR_ADDR_WIDTH{1'b0}};
            exception_o <= `ZERO;
            exception_val_o <= `ZERO;
            inst_valid_o <= 1'b0;
            pred_taken_o <= 1'b0;
            pred_target_o <= `ZERO;
        end
        else begin 
            inst_o <= inst_i;
            inst_addr_o <= inst_addr_i;
            op1_o <= op1_i;
            op2_o <= op2_i;
            reg_we_o <= reg_we_i;
            reg_waddr_o <= reg_waddr_i; 
            inst_is_load_o <= (opcode == `INST_L_TYPE);
            rd_o <= inst_i[11:7];
            csr_we_o <= csr_we_i;
            csr_addr_o <= csr_addr_i;
            exception_o <= exception_i;
            exception_val_o <= exception_val_i;
            inst_valid_o <= inst_valid_i;
            pred_taken_o <= pred_taken_i;
            pred_target_o <= pred_target_i;

        end
    end    
endmodule
