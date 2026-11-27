// DVI transmitter: 3 TMDS channels + TMDS clock channel.
// Serialisation: Gowin OSER10 primitives (FCLK = 5x pixel clock, DDR -> 10 bits).
// Differential output: Gowin TLVDS_OBUF primitives.
// Channel mapping (DVI): ch0 = blue + {vsync,hsync} control, ch1 = green, ch2 = red.
module dvi_tx (
    input  wire clk_pixel,
    input  wire clk_5x,
    input  wire rst_n,
    input  wire de,
    input  wire hsync,
    input  wire vsync,
    input  wire [23:0] rgb,       // {R,G,B}
    output wire tmds_clk_p, output wire tmds_clk_n,
    output wire [2:0] tmds_d_p, output wire [2:0] tmds_d_n
);
    wire [9:0] enc_b, enc_g, enc_r;
    tmds_encoder enc0 (.clk(clk_pixel), .rst_n(rst_n), .de(de), .data(rgb[7:0]),   .c0(hsync), .c1(vsync), .tmds(enc_b));
    tmds_encoder enc1 (.clk(clk_pixel), .rst_n(rst_n), .de(de), .data(rgb[15:8]),  .c0(1'b0),  .c1(1'b0),  .tmds(enc_g));
    tmds_encoder enc2 (.clk(clk_pixel), .rst_n(rst_n), .de(de), .data(rgb[23:16]), .c0(1'b0),  .c1(1'b0),  .tmds(enc_r));

    wire [2:0] serial;
    wire serial_clk;
    // data channels
    OSER10 ser_b (.Q(serial[0]), .D0(enc_b[0]), .D1(enc_b[1]), .D2(enc_b[2]), .D3(enc_b[3]), .D4(enc_b[4]),
                  .D5(enc_b[5]), .D6(enc_b[6]), .D7(enc_b[7]), .D8(enc_b[8]), .D9(enc_b[9]),
                  .PCLK(clk_pixel), .FCLK(clk_5x), .RESET(~rst_n));
    defparam ser_b.GSREN = "false"; defparam ser_b.LSREN = "true";
    OSER10 ser_g (.Q(serial[1]), .D0(enc_g[0]), .D1(enc_g[1]), .D2(enc_g[2]), .D3(enc_g[3]), .D4(enc_g[4]),
                  .D5(enc_g[5]), .D6(enc_g[6]), .D7(enc_g[7]), .D8(enc_g[8]), .D9(enc_g[9]),
                  .PCLK(clk_pixel), .FCLK(clk_5x), .RESET(~rst_n));
    defparam ser_g.GSREN = "false"; defparam ser_g.LSREN = "true";
    OSER10 ser_r (.Q(serial[2]), .D0(enc_r[0]), .D1(enc_r[1]), .D2(enc_r[2]), .D3(enc_r[3]), .D4(enc_r[4]),
                  .D5(enc_r[5]), .D6(enc_r[6]), .D7(enc_r[7]), .D8(enc_r[8]), .D9(enc_r[9]),
                  .PCLK(clk_pixel), .FCLK(clk_5x), .RESET(~rst_n));
    defparam ser_r.GSREN = "false"; defparam ser_r.LSREN = "true";
    // clock channel: fixed 10'b1111100000 pattern (pixel clock, per DVI spec)
    OSER10 ser_c (.Q(serial_clk), .D0(1'b0), .D1(1'b0), .D2(1'b0), .D3(1'b0), .D4(1'b0),
                  .D5(1'b1), .D6(1'b1), .D7(1'b1), .D8(1'b1), .D9(1'b1),
                  .PCLK(clk_pixel), .FCLK(clk_5x), .RESET(~rst_n));
    defparam ser_c.GSREN = "false"; defparam ser_c.LSREN = "true";

    TLVDS_OBUF buf_b (.I(serial[0]), .O(tmds_d_p[0]), .OB(tmds_d_n[0]));
    TLVDS_OBUF buf_g (.I(serial[1]), .O(tmds_d_p[1]), .OB(tmds_d_n[1]));
    TLVDS_OBUF buf_r (.I(serial[2]), .O(tmds_d_p[2]), .OB(tmds_d_n[2]));
    TLVDS_OBUF buf_c (.I(serial_clk), .O(tmds_clk_p),  .OB(tmds_clk_n));
endmodule
