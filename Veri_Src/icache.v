`include "defines.v"

module icache #(
    parameter int SizeBytes = 4096,
    parameter int LineBytes = 16
)(
    
    input logic clk_i,
    input logic rst_i,

    input logic req_i,
    input logic [`ADDR_WIDTH-1:0] addr_i,

    output logic [`DATA_WIDTH-1:0] inst_o,
    output logic stall_o,

    input logic inval_i,
    
    output logic mem_req_o,
    output logic [`ADDR_WIDTH-1:0] mem_addr_o,
    input logic mem_rvalid_i,
    input logic [`DATA_WIDTH-1:0] mem_rdata_i
);
    localparam int NrLines = SizeBytes / LineBytes;   // 256
    localparam int NrWords = LineBytes / 4;           // 4 words in a line
    localparam int WordWidth = $clog2(NrWords);       // 2
    localparam int IndexWidth = $clog2(NrLines);      // 8
    localparam int LineLsb = WordWidth + 2;           // 4
    localparam int TagLsb = LineLsb + IndexWidth;     // 12
    localparam int TagWidth = `ADDR_WIDTH - TagLsb;   // 20
    localparam logic [WordWidth-1:0] LastWord = WordWidth'(NrWords - 1);

    logic [`DATA_WIDTH-1:0] data_mem [NrLines*NrWords];
    logic [TagWidth-1:0] tag_mem [NrLines];
    logic [NrLines-1:0] valid;

    logic [WordWidth-1:0] word;
    logic [IndexWidth-1:0] index;
    logic [TagWidth-1:0] tag;
    assign word = addr_i[LineLsb-1:2];
    assign index = addr_i[TagLsb-1:LineLsb];
    assign tag = addr_i[`ADDR_WIDTH-1:TagLsb];
    
    logic hit;
    assign hit = (valid[index] == 1'b1) && (tag_mem[index] == tag);

    assign inst_o = data_mem[{index, word}];
    assign stall_o = (req_i == 1'b1) && (hit == 1'b0);

    typedef enum logic {
        IDLE,
        REFILL
    } state_e;

    state_e state;
    logic [IndexWidth-1:0] fill_index; 
    logic [TagWidth-1:0] fill_tag;
    logic [WordWidth-1:0] fill_word;
    logic drop;

    assign mem_req_o = (state == REFILL);
    assign mem_addr_o = {fill_tag, fill_index, fill_word, 2'b00};

    always_ff @(posedge clk_i) begin
        if (rst_i == 1'b1) begin
            state <= IDLE;
            valid <= '0;
            fill_index <= '0;
            fill_tag <= '0;
            fill_word <= '0;
            drop <= 1'b0;
       end
       else begin
            case (state)
                IDLE: begin
                    if (stall_o == 1'b1) begin
                        state <= REFILL;
                        fill_index <= index;
                        fill_tag <= tag;
                        fill_word <= '0;
                        drop <= 1'b0;
                        valid[index] <= 1'b0;
                    end
                end

                REFILL: begin
                    if (mem_rvalid_i == 1'b1) begin
                        fill_word <= fill_word + 1'b1;
                        if (fill_word == LastWord) begin
                            state <= IDLE;
                            valid[fill_index] <= !drop;
                        end
                    end
                end
            endcase

            if (inval_i == 1'b1) begin
                valid <= '0;
                drop <= 1'b1;
            end
       end
    end

    always_ff @(posedge clk_i) begin
        if ((state == REFILL) && (mem_rvalid_i == 1'b1)) begin
            data_mem[{fill_index, fill_word}] <= mem_rdata_i;
            tag_mem[fill_index] <= fill_tag;
        end
    end

endmodule

