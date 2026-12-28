`include "defines.v"

module dcache #(
    parameter int SizeBytes = 4096,
    parameter int LineBytes = 16,
    parameter logic [`ADDR_WIDTH-1:0] CacheBase = `MEM_OFFSET,
    parameter logic [`ADDR_WIDTH-1:0] CacheMask = ~(`MEM_SIZE - 1)

)(
    
    input logic clk_i,
    input logic rst_i,

    input logic req_i,
    input logic we_i,
    input logic [`DATA_WIDTH/8-1:0] be_i,
    input logic [`ADDR_WIDTH-1:0] addr_i,
    input logic [`DATA_WIDTH-1:0] wdata_i,
    output logic [`DATA_WIDTH-1:0] rdata_o,
    output logic err_o,
    output logic stall_o,

    input logic clean_i,
    output logic clean_done_o,

    output logic mem_req_o,
    output logic mem_we_o,
    output logic [`DATA_WIDTH/8-1:0] mem_be_o,
    output logic [`ADDR_WIDTH-1:0] mem_addr_o,
    output logic [`DATA_WIDTH-1:0] mem_wdata_o,
    input logic mem_rvalid_i,
    input logic [`DATA_WIDTH-1:0] mem_rdata_i,
    input logic mem_err_i
);
    localparam int NrLines = SizeBytes / LineBytes;   // 256
    localparam int NrWords = LineBytes / 4;           // 4 words in a line
    localparam int WordWidth = $clog2(NrWords);       // 2
    localparam int IndexWidth = $clog2(NrLines);      // 8
    localparam int LineLsb = WordWidth + 2;           // 4
    localparam int TagLsb = LineLsb + IndexWidth;     // 12
    localparam int TagWidth = `ADDR_WIDTH - TagLsb;   // 20
    localparam logic [WordWidth-1:0] LastWord = WordWidth'(NrWords - 1);
    localparam logic [IndexWidth-1:0] LastLine = IndexWidth'(NrLines - 1);

    logic [`DATA_WIDTH-1:0] data_mem [NrLines*NrWords];
    logic [TagWidth-1:0] tag_mem [NrLines];
    logic [NrLines-1:0] valid;
    logic [NrLines-1:0] dirty;

    typedef enum logic [2:0] {
        IDLE,
        WRITEBACK,
        REFILL,
        CLEAN,
        CLEAN_DONE
    } state_e;

    state_e state;
    logic [IndexWidth-1:0] line; 
    logic [TagWidth-1:0] new_tag;
    logic [WordWidth-1:0] cnt;
    logic cleaning;

    logic [WordWidth-1:0] word;
    logic [IndexWidth-1:0] index;
    logic [TagWidth-1:0] tag;
    assign word = addr_i[LineLsb-1:2];
    assign index = addr_i[TagLsb-1:LineLsb];
    assign tag = addr_i[`ADDR_WIDTH-1:TagLsb];
    
    logic cached;
    logic hit;
    logic store_hit;
    assign cached = ((addr_i & CacheMask) == CacheBase);
    assign hit = (valid[index] == 1'b1) && (tag_mem[index] == tag);
    assign store_hit = (state == IDLE) && req_i && we_i && cached && hit;
    
    logic [`DATA_WIDTH-1:0] cache_word;
    assign cache_word = (state == IDLE) ? data_mem[{index, word}] : data_mem[{line, cnt}];

    assign rdata_o = cached ? cache_word : mem_rdata_i;
    assign err_o = (state == IDLE) && !cached && mem_err_i;
    assign stall_o = req_i && ((state != IDLE) || (cached && !hit));

    assign clean_done_o = (state == CLEAN_DONE);

    always_comb begin
        mem_req_o = 1'b0;
        mem_we_o = 1'b0;
        mem_be_o = '1;
        mem_addr_o = {new_tag, line, cnt, 2'b00};
        mem_wdata_o = cache_word;

        case (state)
            IDLE: begin
                mem_req_o = req_i && !cached;
                mem_we_o = we_i;
                mem_be_o = be_i;
                mem_addr_o = addr_i;
                mem_wdata_o = wdata_i;
            end
            WRITEBACK: begin
                mem_req_o = 1'b1;
                mem_we_o = 1'b1;
                mem_addr_o = {tag_mem[line], line, cnt, 2'b00};
            end
            REFILL:
                mem_req_o = 1'b1;
            default: begin
            end
        endcase
    end

    always_ff @(posedge clk_i) begin
        if (rst_i == 1'b1) begin
            state <= IDLE;
            valid <= '0;
            dirty <= '0;
            line <= '0;
            new_tag <= '0;
            cnt <= '0;
            cleaning <= 1'b0;
        end
        else begin
            case (state)
                IDLE: begin
                    cnt <= '0;
                    if (store_hit)
                        dirty[index] <= 1'b1;
                    else if (req_i && cached && !hit) begin
                        line <= index;
                        new_tag <= tag;
                        cleaning <= 1'b0;
                        state <= dirty[index] ? WRITEBACK : REFILL;
                    end
                    else if (clean_i && !req_i) begin 
                        line <= '0;
                        cleaning <= 1'b1;
                        state <= CLEAN;
                    end
                end

                WRITEBACK: begin
                    if (mem_rvalid_i) begin
                        cnt <= cnt + 1'b1;
                        if (cnt == LastWord) begin
                            dirty[line] <= 1'b0;
                            state <= cleaning ? CLEAN : REFILL;
                        end
                    end
                end

                REFILL: begin
                    if (mem_rvalid_i) begin
                        cnt <= cnt + 1'b1;
                        if (cnt == LastWord) begin
                            valid[line] <= 1'b1;
                            state <= IDLE;
                        end
                    end
                end

                CLEAN: begin
                    if (dirty[line])
                        state <= WRITEBACK;
                    else if (line == LastLine)
                        state <= CLEAN_DONE;
                    else
                        line <= line + 1'b1;
                end

                default: 
                    state <= IDLE;
            endcase
        end
    end

    always_ff @(posedge clk_i) begin
        if (store_hit) begin
            for (int i = 0; i < `DATA_WIDTH/8; i++) begin
                if (be_i[i])
                    data_mem[{index, word}][8*i +: 8] <= wdata_i[8*i +: 8];
            end
        end
        else if ((state == REFILL) && mem_rvalid_i) begin
            data_mem[{line, cnt}] <= mem_rdata_i;
            tag_mem[line] <= new_tag;
        end
    end

endmodule

