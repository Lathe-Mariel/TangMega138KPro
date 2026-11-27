// Phase 1 test pattern: 8 colour bars, a moving white box (1 px/frame in x),
// and a 1-px white border. Replaced by the framebuffer reader in Phase 1b.
module test_pattern (
    input  wire clk_pixel,
    input  wire [10:0] x,
    input  wire [9:0]  y,
    input  wire de,
    input  wire frame_start,
    output reg  [23:0] rgb   // {R,G,B}
);
    reg [10:0] box_x;
    always @(posedge clk_pixel) if (frame_start) box_x <= (box_x >= 1280 - 64) ? 0 : box_x + 1;

    always @* begin
        if (!de) rgb = 24'h000000;
        else if (x == 0 || x == 1279 || y == 0 || y == 719) rgb = 24'hffffff;
        else if (x >= box_x && x < box_x + 64 && y >= 100 && y < 164) rgb = 24'hffffff;
        else if (x < 160)  rgb = 24'hffffff; // white
        else if (x < 320)  rgb = 24'hffff00; // yellow
        else if (x < 480)  rgb = 24'h00ffff; // cyan
        else if (x < 640)  rgb = 24'h00ff00; // green
        else if (x < 800)  rgb = 24'hff00ff; // magenta
        else if (x < 960)  rgb = 24'hff0000; // red
        else if (x < 1120) rgb = 24'h0000ff; // blue
        else               rgb = 24'h000000; // black
    end
endmodule
