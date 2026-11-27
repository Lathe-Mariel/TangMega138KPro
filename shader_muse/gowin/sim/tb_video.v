// Verify video_timing (720p) counts and sync widths, and TMDS encoder roundtrip.
`timescale 1ns/1ps
module tb_video;
    reg clk = 0, rst_n = 0;
    wire [10:0] x; wire [9:0] y; wire de, hs, vs, fs;
    video_timing vt (.clk_pixel(clk), .rst_n(rst_n), .x(x), .y(y), .de(de), .hsync(hs), .vsync(vs), .frame_start(fs));
    always #5 clk = ~clk;

    integer de_cnt, hs_cnt, vs_lines, fs_cnt, cycles, errors;
    reg hs_d, vs_d;
    integer hs_width, vs_width_lines;
    initial begin
        de_cnt=0; fs_cnt=0; cycles=0; errors=0; hs_width=0; vs_width_lines=0;
        repeat (10) @(negedge clk); rst_n = 1;
        // run slightly more than one full frame (1650*750 = 1,237,500 cycles)
        repeat (1237500 + 2000) begin
            @(posedge clk); #1;
            cycles = cycles + 1;
            if (de) de_cnt = de_cnt + 1;
            if (fs) fs_cnt = fs_cnt + 1;
            if (hs) hs_width = hs_width + 1; else if (hs_width != 0) begin
                if (hs_width != 40) begin errors = errors + 1; $display("HSYNC width %0d != 40", hs_width); end
                hs_width = 0;
            end
        end
        $display("de_cnt=%0d (expect 921600 + partial 2nd frame)", de_cnt);
        $display("frame_start count=%0d (expect >=1)", fs_cnt);
        if (fs_cnt < 1) errors = errors + 1;
        if (de_cnt < 921600 || de_cnt > 921600 + 2000) errors = errors + 1;
        if (errors == 0) $display("TB_VIDEO PASS"); else $display("TB_VIDEO FAIL errors=%0d", errors);
        $finish;
    end
endmodule

module tb_tmds;
    reg clk = 0, rst_n = 0, de = 0;
    reg [7:0] data; reg c0, c1;
    wire [9:0] tmds;
    tmds_encoder enc (.clk(clk), .rst_n(rst_n), .de(de), .data(data), .c0(c0), .c1(c1), .tmds(tmds));
    always #5 clk = ~clk;

    function [7:0] tmds_decode; input [9:0] s; integer i; reg [7:0] tmp;
        begin
            tmp = s[9] ? ~s[7:0] : s[7:0];
            tmds_decode[0] = tmp[0];
            for (i = 1; i < 8; i = i + 1)
                tmds_decode[i] = s[8] ? (tmp[i-1] ^ tmp[i]) : ~(tmp[i-1] ^ tmp[i]);
        end
    endfunction

    integer i, errors; reg [7:0] sent [0:4095]; integer sent_n;
    initial begin
        errors = 0; sent_n = 0;
        repeat (5) @(negedge clk); rst_n = 1;
        // control tokens: all 4 combos during blanking
        de = 0;
        c1=0; c0=0; @(posedge clk); #1; if (tmds !== 10'b1101010100) begin errors=errors+1; $display("ctrl00 %b", tmds); end
        c1=0; c0=1; @(posedge clk); #1; if (tmds !== 10'b0010101011) begin errors=errors+1; $display("ctrl01 %b", tmds); end
        c1=1; c0=0; @(posedge clk); #1; if (tmds !== 10'b0101010100) begin errors=errors+1; $display("ctrl10 %b", tmds); end
        c1=1; c0=1; @(posedge clk); #1; if (tmds !== 10'b1010101011) begin errors=errors+1; $display("ctrl11 %b", tmds); end
        // data roundtrip: pseudo-random bytes; encoder output is registered, compare next cycle
        de = 1;
        for (i = 0; i < 2000; i = i + 1) begin
            data = $random;
            @(posedge clk); #1;
            if (tmds_decode(tmds) !== data) begin
                errors = errors + 1;
                if (errors < 5) $display("roundtrip fail: in=%h enc=%b dec=%h", data, tmds, tmds_decode(tmds));
            end
            if (enc.disparity > 10 || enc.disparity < -10) begin
                errors = errors + 1; $display("disparity out of range: %0d", enc.disparity);
            end
        end
        if (errors == 0) $display("TB_TMDS PASS"); else $display("TB_TMDS FAIL errors=%0d", errors);
        $finish;
    end
endmodule
