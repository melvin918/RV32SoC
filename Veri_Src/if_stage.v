`include "defines.v"

module if_stage #(
    parameter REBOOT_ADDR = 32'h0000_0000      //first pc after reset
)(

    input wire clk_i,
    input wire rst_i,
    input wire [`DATA_WIDTH-1:0] inst_i,
    
    //from pipe_ctrl
    input wire [5:0] stall_i,
    input wire flush_jump_i,
    input wire [`ADDR_WIDTH-1:0] new_pc_i,

    //from branch_predict
    input wire pred_taken_i,
    input wire [`ADDR_WIDTH-1:0] pred_target_i,

    output wire ce_o,
    output wire [`DATA_WIDTH-1:0] inst_o, 
    output wire [`ADDR_WIDTH-1:0] pc_o
    
    );
    
    assign inst_o = inst_i;

    pc_reg #(
        .REBOOT_ADDR(REBOOT_ADDR)
    ) pc_reg0(
        .clk_i(clk_i),
        .rst_i(rst_i),

        .stall_i(stall_i),
        .flush_jump_i(flush_jump_i),
        .new_pc_i(new_pc_i),
        .pred_taken_i(pred_taken_i),
        .pred_target_i(pred_target_i),
        
        // to rom
        .ce_o(ce_o),

        //to if_id
        .pc_o(pc_o)
    );
endmodule
