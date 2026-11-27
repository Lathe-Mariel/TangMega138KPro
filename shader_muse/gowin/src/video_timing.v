// Video timing generator, 1280x720 @ 60 Hz (CEA-861 / SMPTE 296M).
// Pixel clock 74.25 MHz. Totals: 1650 x 750. Sync polarity: positive.
// Horizontal: active 1280, front porch 110, sync 40, back porch 220.
// Vertical:   active  720, front porch   5, sync  5, back porch  20.
module video_timing (
    input  wire clk_pixel,
    input  wire rst_n,
    output reg  [10:0] x,        // 0..1279 during active video
    output reg  [9:0]  y,        // 0..719 during active video
    output reg  de,              // data enable (active video)
    output reg  hsync,
    output reg  vsync,
    output reg  frame_start      // 1-cycle pulse at first active pixel of a frame
);
    localparam H_ACTIVE = 1280, H_FP = 110, H_SYNC = 40, H_BP = 220;
    localparam V_ACTIVE = 720,  V_FP = 5,   V_SYNC = 5,  V_BP = 20;
    localparam H_TOTAL = H_ACTIVE + H_FP + H_SYNC + H_BP; // 1650
    localparam V_TOTAL = V_ACTIVE + V_FP + V_SYNC + V_BP; // 750

    reg [10:0] hcnt;
    reg [9:0]  vcnt;

    always @(posedge clk_pixel) begin
        if (!rst_n) begin
            hcnt <= 0; vcnt <= 0;
        end else if (hcnt == H_TOTAL - 1) begin
            hcnt <= 0;
            vcnt <= (vcnt == V_TOTAL - 1) ? 0 : vcnt + 1;
        end else begin
            hcnt <= hcnt + 1;
        end
    end

    always @* begin
        de = (hcnt < H_ACTIVE) && (vcnt < V_ACTIVE);
        x = de ? hcnt[10:0] : 11'd0;
        y = de ? vcnt[9:0] : 10'd0;
        hsync = (hcnt >= H_ACTIVE + H_FP) && (hcnt < H_ACTIVE + H_FP + H_SYNC);
        vsync = (vcnt >= V_ACTIVE + V_FP) && (vcnt < V_ACTIVE + V_FP + V_SYNC);
        frame_start = (hcnt == 0) && (vcnt == 0);
    end
endmodule
