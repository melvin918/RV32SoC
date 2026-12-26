`include "defines.v"

module mem (

    input wire rst_i,

    //from exe_mem_reg
    input wire reg_we_i,
    input wire [`RADDR_WIDTH-1:0] reg_waddr_i,
    input wire [`RDATA_WIDTH-1:0] reg_wdata_i,

    input wire mem_we_i,
    input wire [`ADDR_WIDTH-1:0] mem_addr_i,
    input wire [`DATA_WIDTH-1:0] mem_data_i,
    input wire [3:0] mem_op_i,  //LB,LH,LW,LBU, LHU, SB, SH, SW, NONE

    input wire csr_we_i,
    input wire [`CSR_ADDR_WIDTH-1:0] csr_waddr_i,
    input wire [`DATA_WIDTH-1:0] csr_wdata_i,

    input wire [`ADDR_WIDTH-1:0] inst_addr_i,
    input wire [`DATA_WIDTH-1:0] exception_i,
    input wire [`DATA_WIDTH-1:0] exception_val_i,
    input wire inst_valid_i,

    //from ram
    input wire[`DATA_WIDTH-1:0] ram_data_i,
    input wire ram_err_i,   //no device at mem_addr_o
    //input wire dataReady_i,

    //to mem_wb_reg
    output reg reg_we_o,
    output reg [`RADDR_WIDTH-1:0] reg_waddr_o,
    output reg [`RDATA_WIDTH-1:0] reg_wdata_o,

    output reg csr_we_o,
    output reg [`CSR_ADDR_WIDTH-1:0] csr_waddr_o,
    output reg [`DATA_WIDTH-1:0] csr_wdata_o,

    //to ram
    output wire mem_req_o,
    output reg mem_we_o,
    output reg[`ADDR_WIDTH-1:0] mem_addr_o,
    output reg[`DATA_WIDTH-1:0] mem_data_o,

    //to interrupt_ctrl
    output wire [`ADDR_WIDTH-1:0] inst_addr_o,
    output reg [`DATA_WIDTH-1:0] exception_o,
    output reg [`DATA_WIDTH-1:0] exception_val_o,
    output wire inst_valid_o

);

    //trap info (exception only counts when the inst in MEM is valid)
    assign inst_addr_o = inst_addr_i;
    assign inst_valid_o = (rst_i == 1'b0) && (inst_valid_i == 1'b1);

    //load / store check
    wire is_load = (mem_op_i == `LB) || (mem_op_i == `LH) || (mem_op_i == `LW) || (mem_op_i == `LBU) || (mem_op_i == `LHU);
    wire is_store = (mem_op_i == `SB) || (mem_op_i == `SH) || (mem_op_i == `SW);
    wire is_half = (mem_op_i == `LH) || (mem_op_i == `LHU) || (mem_op_i == `SH);
    wire is_word = (mem_op_i == `LW) || (mem_op_i == `SW);
    wire misalign = ((is_half == 1'b1) && (mem_addr_i[0] != 1'b0)) || ((is_word == 1'b1) && (mem_addr_i[1:0] != 2'b00));

    assign mem_req_o = (inst_valid_o == 1'b1) && ((is_load == 1'b1) || (is_store == 1'b1));

    always @(*) begin
        exception_o = `ZERO;
        exception_val_o = `ZERO;
        if (inst_valid_o == 1'b1) begin
            exception_o = exception_i;
            exception_val_o = exception_val_i;
            if ((exception_i == `ZERO) && (mem_req_o == 1'b1) && ((misalign == 1'b1) || (ram_err_i == 1'b1))) begin
                exception_o[`EXC_LOAD_MISALIGN] = is_load && misalign;
                exception_o[`EXC_LOAD_FAULT] = is_load && !misalign;
                exception_o[`EXC_STORE_MISALIGN] = is_store && misalign;
                exception_o[`EXC_STORE_FAULT] = is_store && !misalign;
                exception_val_o = mem_addr_i;
            end
        end
    end

    wire [1:0] ram_addr_offset = mem_addr_i[1:0];

    always @(*) begin
        if (rst_i == 1'b1) begin
            reg_waddr_o = `ZERO_REG;
            reg_we_o = `WRITE_DISABLE;
            reg_wdata_o = `ZERO;
            mem_we_o = `WRITE_DISABLE;
            mem_addr_o = `ZERO;
            mem_data_o = `ZERO;
            csr_we_o = `WRITE_DISABLE;
            csr_waddr_o = {`CSR_ADDR_WIDTH{1'b0}};
            csr_wdata_o = `ZERO;
        end
        else begin
            reg_we_o = reg_we_i;
            reg_waddr_o = reg_waddr_i;
            reg_wdata_o = reg_wdata_i;
            mem_we_o = `WRITE_DISABLE;
            mem_addr_o = mem_addr_i;
            mem_data_o = `ZERO;
            csr_we_o = csr_we_i;
            csr_waddr_o = csr_waddr_i;
            csr_wdata_o = csr_wdata_i;

            case(mem_op_i)
                `LB: begin
                    case(ram_addr_offset)
                        2'b00:
                            reg_wdata_o = {{24{ram_data_i[7]}}, ram_data_i[7:0]};
                        2'b01:
                            reg_wdata_o = {{24{ram_data_i[15]}}, ram_data_i[15:8]};
                        2'b10:
                            reg_wdata_o = {{24{ram_data_i[23]}}, ram_data_i[23:16]};
                
                        default:
                            reg_wdata_o = {{24{ram_data_i[31]}}, ram_data_i[31:24]};
                    endcase
                end
                `LBU: begin
                    case(ram_addr_offset)
                        2'b00:
                            reg_wdata_o = {24'b0, ram_data_i[7:0]};
                        2'b01:
                            reg_wdata_o = {24'b0, ram_data_i[15:8]};
                        2'b10:
                            reg_wdata_o = {24'b0, ram_data_i[23:16]};
                        default:
                            reg_wdata_o = {24'b0, ram_data_i[31:24]};
                    endcase
                end
                `LH: begin
                    if (ram_addr_offset[1] == 1'b0)
                        reg_wdata_o = {{16{ram_data_i[15]}}, ram_data_i[15:0]};
                    else
                        reg_wdata_o = {{16{ram_data_i[31]}}, ram_data_i[31:16]};
                end
                `LHU: begin
                    if (ram_addr_offset[1] == 1'b0)
                        reg_wdata_o = {16'b0, ram_data_i[15:0]};
                    else
                        reg_wdata_o = {16'b0, ram_data_i[31:16]};
                end
                `LW: begin
                    reg_wdata_o = ram_data_i;
                end
                `SB: begin
                    mem_we_o = `WRITE_EN;
                    case(ram_addr_offset)
                        2'b00:
                            mem_data_o = {{{ram_data_i[31:8]}}, mem_data_i[7:0]};
                        2'b01:
                            mem_data_o = {{{ram_data_i[31:16]}}, mem_data_i[7:0], ram_data_i[7:0]};
                        2'b10:
                            mem_data_o = {{{ram_data_i[31:24]}}, mem_data_i[7:0], ram_data_i[15:0]};
                
                        default:
                            mem_data_o = {{{mem_data_i[7:0]}}, ram_data_i[23:0]};
                    endcase
                end
                `SH: begin
                    mem_we_o = `WRITE_EN;
                    if (ram_addr_offset[1] == 1'b0)
                        mem_data_o = {ram_data_i[31:16], mem_data_i[15:0]};
                    else
                        mem_data_o = {mem_data_i[15:0], ram_data_i[15:0]};
                end
                `SW: begin
                    mem_we_o = `WRITE_EN;
                    mem_data_o = mem_data_i;
                end
                default: begin
                end
            endcase
        end
    end
    
endmodule
