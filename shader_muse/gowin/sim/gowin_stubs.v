// Behavioural simulation stubs for Gowin primitives (NOT for synthesis).
// OSER10: loads D0..D9 on PCLK, shifts out D0 first, 2 bits per FCLK cycle (DDR).
module OSER10 (Q, D0, D1, D2, D3, D4, D5, D6, D7, D8, D9, PCLK, FCLK, RESET);
    output Q; input D0,D1,D2,D3,D4,D5,D6,D7,D8,D9,PCLK,FCLK,RESET;
    parameter GSREN = "false"; parameter LSREN = "true";
    reg [9:0] shift;
    reg [3:0] cnt;
    reg q_r;
    always @(posedge PCLK) shift <= {D9,D8,D7,D6,D5,D4,D3,D2,D1,D0};
    always @(posedge FCLK or negedge FCLK) begin
        if (RESET) begin cnt <= 0; q_r <= 0; end
        else begin
            q_r <= shift[cnt];
            cnt <= (cnt == 9) ? 0 : cnt + 1;
        end
    end
    assign Q = q_r;
endmodule

module TLVDS_OBUF (I, O, OB);
    input I; output O, OB;
    assign O = I; assign OB = ~I;
endmodule
