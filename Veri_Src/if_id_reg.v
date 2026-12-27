`include "defines.v"

module if_id_reg(
    input wire clk_i,
    input wire rst_i,

    input wire [5:0] stall_i,
    input wire flush_jump_i,

    input wire [`DATA_WIDTH-1:0] inst_i,
    input wire [`ADDR_WIDTH-1:0] inst_addr_i,
    input wire inst_valid_i,
    input wire pred_taken_i,
    input wire [`ADDR_WIDTH-1:0] pred_target_i,

    output reg [`DATA_WIDTH-1:0] inst_o,
    output reg [`ADDR_WIDTH-1:0] inst_addr_o,
    output reg inst_valid_o,
    output reg pred_taken_o,
    output reg [`ADDR_WIDTH-1:0] pred_target_o
);

    always @(posedge clk_i) begin
        if (rst_i == 1'b1) begin
            inst_addr_o <= 32'b0;
            inst_o <= `NOP;
            inst_valid_o <= 1'b0;
            pred_taken_o <= 1'b0;
            pred_target_o <= `ZERO;
        end
        else if ((stall_i[1] == `STOP) && (stall_i[2] == `STOP)) begin
            inst_addr_o <= inst_addr_o;
            inst_o <= inst_o;
            inst_valid_o <= inst_valid_o;
            pred_taken_o <= pred_taken_o;
            pred_target_o <= pred_target_o;
        end
        else if ((stall_i[1] == `STOP) && (stall_i[2] == `NOSTOP)) begin
            inst_addr_o <= 32'b0;
            inst_o <= `NOP;
            inst_valid_o <= 1'b0;
            pred_taken_o <= 1'b0;
            pred_target_o <= `ZERO;
        end
        else if (flush_jump_i == 1'b1) begin
            inst_addr_o <= 32'b0;
            inst_o <= `NOP;
            inst_valid_o <= 1'b0;
            pred_taken_o <= 1'b0;
            pred_target_o <= `ZERO;
        end
        else begin 
            inst_addr_o <= inst_addr_i;
            inst_o <= inst_i;
            inst_valid_o <= inst_valid_i;
            pred_taken_o <= pred_taken_i;
            pred_target_o <= pred_target_i;
        end
    end   
endmodule
