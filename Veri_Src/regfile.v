`include "defines.v"

module regfile (
    input wire rst_i,
    input wire clk_i,

    //from id read
    input wire re1_i,
    input wire [`RADDR_WIDTH-1:0] rs1addr_i,
    input wire re2_i,
    input wire [`RADDR_WIDTH-1:0] rs2addr_i,

    //from mem_wb_reg
    input wire we_i,
    input wire [`RADDR_WIDTH-1:0] waddr_i,
    input wire [`RDATA_WIDTH-1:0] wdata_i,

    //to id
    output reg [`RDATA_WIDTH-1:0] rs1data_o,
    output reg [`RDATA_WIDTH-1:0] rs2data_o
);

    reg [`RDATA_WIDTH-1:0] regs[0:`R_NUM-1];

    integer i;
    initial begin
        for (i=0;i<`R_NUM;i=i+1)
            regs[i] = 0;
    end

    always @(posedge clk_i) begin
        if (rst_i == 1'b1) begin
            for (i=0; i<`R_NUM; i=i+1)
                regs[i] <= 0;
        end
        else begin 
            if ((we_i == `WRITE_EN ) && (waddr_i != `ZERO_REG)) begin
                regs[waddr_i] <= wdata_i;
            end
        end
    end



    //read1
    always @(*) begin
        if (rs1addr_i == `ZERO_REG) 
            rs1data_o = `ZERO;

        else if ((we_i == `WRITE_EN) && (re1_i == `READ_EN) && (waddr_i == rs1addr_i)) 
            rs1data_o = wdata_i;

        else if (re1_i == `READ_EN)
            rs1data_o = regs[rs1addr_i];

        else 
            rs1data_o = `ZERO;
    end

    //read2
    always @(*) begin
        if (rs2addr_i == `ZERO_REG) 
            rs2data_o = `ZERO;

        else if ((we_i == `WRITE_EN) && (re2_i == `READ_EN) && (waddr_i == rs2addr_i)) 
            rs2data_o = wdata_i;

        else if (re2_i == `READ_EN)
            rs2data_o = regs[rs2addr_i];

        else 
            rs2data_o = `ZERO;
    end


    task readRegister;
        /*verilator public*/
        input integer raddr;
        output integer val;
        begin
            val = regs[raddr[4:0]];
        end
    endtask    

    
endmodule
