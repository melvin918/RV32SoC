`include "defines.v"

module dpram #(
  parameter RAM_SIZE = 1,
  parameter RAM_ADDR_WIDTH = 1
  )
  (
    
    input wire clk_i,
    input wire rst_i,
    
    // instruction port 
    input wire inst_ce_i,
    input wire [`ADDR_WIDTH-1:0] pc_i,

    output reg [`DATA_WIDTH-1:0] inst_o,

    // data port 
    input wire we_i,                               // 1 = write, 0 = read
    input wire [`ADDR_WIDTH-1:0] addr_i,
    input wire [`DATA_WIDTH-1:0] w_data_i,         // write_data if we = 1

    output reg [`DATA_WIDTH-1:0] r_data_o          // read_data if we = 0

  );

  reg [7:0] mem [0:RAM_SIZE-1];
  wire [RAM_ADDR_WIDTH-1:0] addr4;
  assign addr4 = {addr_i[RAM_ADDR_WIDTH-1:2], 2'b0};    

  wire [RAM_ADDR_WIDTH-1:0] rom_addr4;
  assign rom_addr4 = {pc_i[RAM_ADDR_WIDTH-1:2], 2'b0};  
  
  always @(posedge clk_i) begin
    if ((rst_i == 1'b0) && (we_i == `WRITE_EN)) begin
      mem[addr4] <= w_data_i[31:24];
      mem[addr4+1] <= w_data_i[23:16];
      mem[addr4+2] <= w_data_i[15:8];
      mem[addr4+3] <= w_data_i[7:0];
    end
    else begin 
    end
  end

	always @ (*) begin
		if (rst_i == 1'b1)
			r_data_o = `ZERO;
	  else 
		  r_data_o =  {mem[addr4], mem[addr4+1], mem[addr4+2], mem[addr4+3]};
	end		

  always @(*) begin
    if (inst_ce_i == 1'b0)
      inst_o = `ZERO;
    else
      inst_o = {mem[rom_addr4], mem[rom_addr4+1], mem[rom_addr4+2], mem[rom_addr4+3]};
    end

    task writeByte;
      /*verilator public*/
      input integer byte_addr;
      input [7:0] val;
      
      begin 
        mem[byte_addr[RAM_ADDR_WIDTH-1:0]] = val;
      end
    endtask
  

endmodule

