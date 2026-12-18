`include "defines.v"

module div_u32 (

    // a/b = q...r
    input wire [`DATA_WIDTH-1:0] a_i,  
    input wire [`DATA_WIDTH-1:0] b_i,  

    output wire [`DATA_WIDTH-1:0] q_o,
    output wire [`DATA_WIDTH-1:0] r_o
);

    localparam N = 32;

    genvar i;
    generate


        for (i = N-1; i >= 0; i = i - 1) begin : g_row
                
            wire [N:0] pr;
            wire [N:0] diff;
            wire q;
            wire [N-1:0] rem;

            if (i == N-1) begin : g_first
                assign pr = {{N{1'b0}}, a_i[i]};
            end
            else begin : g_next
                assign pr = {g_row[i+1].rem, a_i[i]};
            end

            assign diff = pr - {1'b0, b_i};
            assign q = ~diff[N];

            assign rem = q ? diff[N-1:0] : pr[N-1:0];

            assign q_o[i] = q;
        end
            
    endgenerate
    
    assign r_o = g_row[0].rem;

endmodule


