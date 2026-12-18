`include "defines.v"

module div_signed32 (

    // a/b = q...r
    input wire [`DATA_WIDTH-1:0] a_i,  
    input wire [`DATA_WIDTH-1:0] b_i,  
    input wire is_signed_i,

    output wire [`DATA_WIDTH-1:0] q_o,
    output wire [`DATA_WIDTH-1:0] r_o
);

    wire a_neg = is_signed_i & a_i[`DATA_WIDTH-1];
    wire b_neg = is_signed_i & b_i[`DATA_WIDTH-1];

    wire [`DATA_WIDTH-1:0] a_abs = a_neg ? (~a_i + 1'b1) : a_i;
    wire [`DATA_WIDTH-1:0] b_abs = b_neg ? (~b_i + 1'b1) : b_i;

    wire [`DATA_WIDTH-1:0] uq;
    wire [`DATA_WIDTH-1:0] ur;

    wire q_neg = (a_neg ^ b_neg) & (|b_i);
    wire r_neg = a_neg;

    assign q_o = q_neg ? (~uq + 1'b1) : uq;
    assign r_o = r_neg ? (~ur + 1'b1) : ur;

    div_u32 u_div_u32 (
        .a_i(a_abs),
        .b_i(b_abs),
        .q_o(uq),
        .r_o(ur)
    );

endmodule
