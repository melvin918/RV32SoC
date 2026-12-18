`include "defines.v"

module console #(

    parameter string LogName = "./log/console.log",
    parameter bit FlushOnChar = 1
)(
    
    input logic clk_i, 
    input logic rst_i, 

    input logic req_i, 
    input logic we_i, 
    input logic [`DATA_WIDTH/8-1:0] be_i,
    input logic [`ADDR_WIDTH-1:0] addr_i, 
    input logic [`DATA_WIDTH-1:0] wdata_i, 

    output logic rvalid_o,
    output logic [`DATA_WIDTH-1:0] rdata_o,
    output logic err_o,

    output logic halt_o
);

    localparam logic [7:0] CHAR_OUT_ADDR = 8'h4;
    localparam logic [7:0] SIM_CTRL_ADDR = 8'h8;

    logic [7:0] ctrl_addr;
    logic [2:0] sim_finish;
    integer log_fd;

    assign ctrl_addr = addr_i[7:0];

    initial begin
        log_fd = $fopen(LogName, "w");
        if (log_fd == 0) 
            $display("[console] can't open %s", LogName);
    end

    final $fclose(log_fd);

    always_ff @(posedge clk_i) begin
        if (rst_i) begin
            rvalid_o <= 1'b0;
            sim_finish <= '0;
        end
        else begin

            rvalid_o <= req_i;
            if ((sim_finish != 0) && (sim_finish != 3'b111)) begin
                sim_finish <= sim_finish + 1'b1;
            end

            if (req_i && we_i) begin
                case (ctrl_addr)
                    CHAR_OUT_ADDR: begin
                        if (be_i[0]) begin
                            $write("%c", wdata_i[7:0]);           
                            $fwrite(log_fd, "%c", wdata_i[7:0]); 
                            if (FlushOnChar) begin
                                $fflush(log_fd);
                                $fflush();                       
                            end
                        end
                    end

                    SIM_CTRL_ADDR: begin
                        if ((be_i[0] == 1'b1) && (wdata_i[0] == 1'b1)) begin
                            $display("\n[console] Terminating simulation by software request.");
                            sim_finish <= 3'b001;
                        end
                    end
                    default: begin
                    end
                endcase
        
            end
        end
    end

    assign halt_o = (sim_finish >= 3'd2);
    assign rdata_o = '0;
    assign err_o = '0;

endmodule

