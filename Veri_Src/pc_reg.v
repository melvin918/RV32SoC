`include "defines.v"

module pc_reg #(
    parameter REBOOT_ADDR = 32'h0000_0000      //first pc after reset
)(

    input wire clk_i,
    input wire rst_i,
    
    input wire [5:0] stall_i,
    input wire flush_jump_i,
    input wire [`ADDR_WIDTH-1:0] new_pc_i,

    //from branch_predict
    input wire pred_taken_i,
    input wire [`ADDR_WIDTH-1:0] pred_target_i,

    output reg [`ADDR_WIDTH-1:0] pc_o,
    output reg ce_o
    );

    always @(posedge clk_i) begin
        if (rst_i == 1'b1)
            ce_o <= 1'b0;
        else
            ce_o <= 1'b1;     
    end

    always @(posedge clk_i) begin
        if (ce_o == 1'b0)
            pc_o <= REBOOT_ADDR;
        else if (stall_i[0]==`STOP)
            pc_o <= pc_o;
        else if (flush_jump_i == 1'b1)
            pc_o <= new_pc_i;
        else if (pred_taken_i == 1'b1)
            pc_o <= pred_target_i;
        else
            pc_o <= pc_o + 4;     
    end

endmodule
