// Top level, Tang Mega 138K Pro Dock (GW5AST-LV138FPG676A), DVI TX0 output.
// Phase 1: 1280x720@60 test pattern over DVI. Phase 1b will swap test_pattern
// for the framebuffer reader fed by the raymarch renderer.
module top (
    input  wire clk,        // 50 MHz, pin P16
    input  wire resetn,     // pin G16, active low
    output wire tmds_clk_p,
    output wire tmds_clk_n,
    output wire [2:0] tmds_d_p,
    output wire [2:0] tmds_d_n
);
    wire clk_pixel, clk_5x, pll_lock;
//    clock_gen cg (.clk_50(clk), .rst_n_in(resetn), .clk_pixel(clk_pixel), .clk_5x(clk_5x), .lock(pll_lock));

    // reset synchroniser in the pixel-clock domain
    reg [3:0] rst_cnt;
    wire sys_rst_n = &rst_cnt;
    always @(posedge clk_pixel or negedge pll_lock) begin
        if (!pll_lock) rst_cnt <= 0;
        else rst_cnt <= rst_cnt + !sys_rst_n;
    end

    Gowin_PLL your_instance_name(
        .clkin(clk), //input  clkin
        .init_clk(), //input  init_clk
        .clkout0(clk_pixel), //output  clkout0
        .clkout1(clk_5x), //output  clkout1
        .lock(pll_lock), //output  lock
        .reset(!resetn) //input  reset
);

    wire [10:0] x; wire [9:0] y;
    wire de, hsync, vsync, frame_start;
    video_timing vt (.clk_pixel(clk_pixel), .rst_n(sys_rst_n),
                     .x(x), .y(y), .de(de), .hsync(hsync), .vsync(vsync), .frame_start(frame_start));

    wire [23:0] rgb;
    test_pattern tp (.clk_pixel(clk_pixel), .x(x), .y(y), .de(de), .frame_start(frame_start), .rgb(rgb));

    dvi_tx tx (.clk_pixel(clk_pixel), .clk_5x(clk_5x), .rst_n(sys_rst_n),
               .de(de), .hsync(hsync), .vsync(vsync), .rgb(rgb),
               .tmds_clk_p(tmds_clk_p), .tmds_clk_n(tmds_clk_n),
               .tmds_d_p(tmds_d_p), .tmds_d_n(tmds_d_n));
endmodule
