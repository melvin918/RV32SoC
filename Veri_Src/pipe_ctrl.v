`include "defines.v"

module pipe_ctrl (

    input wire rst_i,
    
    //from soc_top (instruction not ready: icache miss or slow memory)
    input wire stall_if_i,

    //from soc_top (load / store in MEM not finished: dcache miss or slow memory)
    input wire stall_mem_i,

    //flush from id
    input wire stall_id_i,  // load hazard

    //flush from exe
    input wire stall_exe_i, // jump hazard


    input wire jump_en_i,   // flush if Jump
    input wire [`ADDR_WIDTH-1:0] jump_addr_i,   // flush if Jump

    //from interrupt_ctrl (inst in MEM, older than EXE / ID: wins over jump and stall)
    input wire trap_flush_i,
    input wire [`ADDR_WIDTH-1:0] trap_new_pc_i,

    /* ---signals to other stages of the pipeline  ----*/
    output reg [5:0] stall_o, // 5 bits each represent pc, IF_ID, ID_EXE, EXE_MEM, MEM_WB
    output reg flush_jump_o,
    output reg [`ADDR_WIDTH-1:0] new_pc_o //change pc

);

    always @(*) begin
        if (rst_i == 1'b1)
            stall_o = 6'b000000;

        // trap / mret : the stalled inst is flushed anyway
        else if (trap_flush_i == 1'b1)
            stall_o = 6'b000000;

        // freeze everything. MEM is the oldest one waiting, so it comes before ID / EXE
        else if (stall_mem_i == 1'b1)
            stall_o = 6'b111111;

        // stall pc, IF_ID, ID_EXE,
        else if (stall_id_i == 1'b1) 
            stall_o = 6'b000111;     

        // stall pc, IF_ID, ID_EXE, EXE_MEM
        else if (stall_exe_i == 1'b1) 
            stall_o = 6'b001111;     

        // stall pc, IF_ID gets a bubble. Last: when ID is held too, IF_ID must hold, not bubble
        else if (stall_if_i == 1'b1)
            stall_o = 6'b000011;

        else
            stall_o = 6'b000000;
    end

        always @(*) begin
        if (rst_i == 1'b1) begin
            flush_jump_o = 1'b0;
            new_pc_o = `ZERO;
        end
        else if (trap_flush_i == 1'b1) begin
            flush_jump_o = 1'b1;
            new_pc_o = trap_new_pc_i;
        end
        else if (jump_en_i == 1'b1) begin
            flush_jump_o = 1'b1;
            new_pc_o = jump_addr_i;
        end
        else begin
            flush_jump_o = 1'b0;
            new_pc_o = `ZERO;
        end
    end

endmodule


