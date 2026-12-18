`include "defines.v"

module mul_b33 (

    input wire [`DATA_WIDTH:0] a_i,  
    input wire [`DATA_WIDTH:0] b_i,  

    output wire [2*`DATA_WIDTH+1:0] data_o
);

    localparam N = 33;

    genvar i, j;
    generate
        for (i = 0; i < N; i = i + 1) begin : g_row
            wire [N-1:0] pp;
            wire [2*N-1:0] row;
            wire [2*N-1:0] acc;

            for (j = 0; j < N; j = j + 1) begin : g_pp
                if ((i == N-1) != (j == N-1)) begin : g_inv
                    assign pp[j] = ~(a_i[j] & b_i[i]);
                end
                else begin : g_norm
                    assign pp[j] = a_i[j] & b_i[i];
                end
            end


            assign row = {{N{1'b0}}, pp} << i;

            if (i == 0) begin : g_first
                assign acc = row;
            end
            else begin : g_next
                assign acc = g_row[i-1].acc + row;
            end 
        end
    endgenerate
    
    localparam [2*N-1:0] BW_CONST = ({{(2*N-1){1'b0}}, 1'b1} << N) | ({{(2*N-1){1'b0}}, 1'b1} << (2*N-1));

    assign data_o = g_row[N-1].acc + BW_CONST;

endmodule
