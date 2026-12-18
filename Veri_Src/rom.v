`include "defines.v"

// Read Only Memory
module rom (

  input wire clk_i,
  input wire ce_i,
  input wire [`ADDR_WIDTH-1:0] addr_i,      
  output reg [`DATA_WIDTH-1:0] inst_o

  );

  reg [7:0] mem[`MEM_SIZE-1:0];
  wire [`PART_ADDR_WIDTH-1:0] addr;

  assign addr = {addr_i[`PART_ADDR_WIDTH-1:2],2'b0};

  always @(posedge clk_i) begin
    if (ce_i == 1'b0)
        inst_o <= 32'b0;
    else
        inst_o <= {mem[addr], mem[addr+1], mem[addr+2], mem[addr+3]};
  end

  task writeByte;

  /*verilator public*/
      input integer byte_addr;
      input [7:0] val;
      begin
          reg [`ADDR_WIDTH-1:0] t_addr;
          t_addr = byte_addr - `MEM_OFFSET;
          if (byte_addr >= `MEM_OFFSET &&  byte_addr < `MEM_OFFSET + `MEM_SIZE) begin
              mem[t_addr[`PART_ADDR_WIDTH-1:0]] = val;
          end
      end
  endtask    
  
endmodule
