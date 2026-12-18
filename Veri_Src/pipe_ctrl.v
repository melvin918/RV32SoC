`include "defines.v"

module pipe_ctrl (

    input wire rst_i,
    
    //flush from id
    input wire stall_id_i,  // load hazard

    //flush from exe
    input wire stall_exe_i, // jump hazard


    input wire jump_en_i,   // flush if Jump
    input wire [`ADDR_WIDTH-1:0] jump_addr_i,   // flush if Jump

    /* ---signals to other stages of the pipeline  ----*/
    output reg [5:0] stall_o, // 5 bits each represent pc, IF_ID, ID_EXE, EXE_MEM, MEM_WB
    output reg flush_jump_o,
    output reg [`ADDR_WIDTH-1:0] new_pc_o //change pc

);

    always @(*) begin
        if (rst_i == 1'b1)
            stall_o = 6'b000000;

        // stall pc, IF_ID, ID_EXE,
        else if (stall_id_i == 1'b1) 
            stall_o = 6'b000111;     

        // stall pc, IF_ID, ID_EXE, EXE_MEM
        else if (stall_exe_i == 1'b1) 
            stall_o = 6'b001111;     

        else
            stall_o = 6'b000000;
    end

        always @(*) begin
        if (rst_i == 1'b1) begin
            flush_jump_o = 1'b0;
            new_pc_o = `ZERO;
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


