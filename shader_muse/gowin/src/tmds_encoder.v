// TMDS 8b/10b encoder, DVI 1.0 specification algorithm (original implementation).
// - During active video (de=1): encodes 8-bit data, tracking running disparity.
// - During blanking (de=0): emits one of the four control tokens from {c1,c0}.
// Control token mapping (DVI spec): 00 -> 1101010100, 01 -> 0010101011,
//                                   10 -> 0101010100, 11 -> 1010101011.
module tmds_encoder (
    input  wire clk,
    input  wire rst_n,
    input  wire de,
    input  wire [7:0] data,
    input  wire c0,
    input  wire c1,
    output reg  [9:0] tmds
);
    // ---- stage 1: transition minimisation (XOR/XNOR choice) ----
    function [3:0] popcount8; input [7:0] v; integer i;
        begin popcount8 = 0; for (i = 0; i < 8; i = i + 1) popcount8 = popcount8 + v[i]; end
    endfunction

    wire [3:0] n1_data = popcount8(data);
    wire use_xnor = (n1_data > 4) || (n1_data == 4 && data[0] == 1'b0);

    reg [8:0] q_m; // q_m[8] = 1 for XOR chain, 0 for XNOR chain
    integer i;
    always @* begin
        q_m[0] = data[0];
        for (i = 1; i < 8; i = i + 1)
            q_m[i] = use_xnor ? ~(q_m[i-1] ^ data[i]) : (q_m[i-1] ^ data[i]);
        q_m[8] = ~use_xnor;
    end

    // ---- stage 2: DC balancing ----
    function signed [4:0] balance9; input [8:0] v; integer j;
        // (#1s in v[7:0]) - (#0s in v[7:0])
        begin balance9 = 0; for (j = 0; j < 8; j = j + 1) balance9 = balance9 + (v[j] ? 1 : -1); end
    endfunction

    reg signed [4:0] disparity; // running disparity, kept in [-8, 8]-ish range
    wire signed [4:0] bal = balance9(q_m);

    reg [9:0] enc_next;
    reg signed [4:0] disp_next;
    always @* begin
        if (bal == 0 || disparity == 0) begin
            enc_next = {~q_m[8], q_m[8], q_m[8] ? q_m[7:0] : ~q_m[7:0]};
            disp_next = disparity + (q_m[8] ? bal : -bal);
        end else if ((bal > 0 && disparity > 0) || (bal < 0 && disparity < 0)) begin
            enc_next = {1'b1, q_m[8], ~q_m[7:0]};
            disp_next = disparity + (q_m[8] ? 2 : 0) - bal;
        end else begin
            enc_next = {1'b0, q_m[8], q_m[7:0]};
            disp_next = disparity - (q_m[8] ? 0 : 2) + bal;
        end
    end

    wire [9:0] ctrl_token = (c1 == 0 && c0 == 0) ? 10'b1101010100 :
                            (c1 == 0 && c0 == 1) ? 10'b0010101011 :
                            (c1 == 1 && c0 == 0) ? 10'b0101010100 :
                                                   10'b1010101011;

    always @(posedge clk) begin
        if (!rst_n) begin
            tmds <= 10'b1101010100;
            disparity <= 0;
        end else if (de) begin
            tmds <= enc_next;
            disparity <= disp_next;
        end else begin
            tmds <= ctrl_token;
            disparity <= 0;
        end
    end
endmodule
