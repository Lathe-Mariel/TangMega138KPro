// Testbench: render a small frame with pixel_core and write out.ppm (P6).
// Camera math is done in `real` here (the FPGA top will use a CORDIC/LUT camera unit).
// Matches golden/render.py at iTime=0, iMouse=0.
`timescale 1ns/1ps
module tb_pixel;
    localparam W = 96, H = 54;
    reg clk = 0, rst = 1, start = 0;
    reg signed [31:0] ro_x, ro_y, ro_z, rd_x, rd_y, rd_z;
    wire done; wire [7:0] out_r, out_g, out_b;
    wire [15:0] a0, a1, a2; wire signed [15:0] d0, d1, d2;
    wire [15:0] gta; wire [23:0] gtd;

    heightmap_rom rom (.addr0(a0), .addr1(a1), .addr2(a2), .data0(d0), .data1(d1), .data2(d2));
    ground_texture_rom grom (.addr(gta), .data(gtd));
    pixel_core core (.clk(clk), .rst(rst), .start(start),
        .ro_x(ro_x), .ro_y(ro_y), .ro_z(ro_z), .rd_x(rd_x), .rd_y(rd_y), .rd_z(rd_z),
        .done(done), .out_r(out_r), .out_g(out_g), .out_b(out_b),
        .hm_addr0(a0), .hm_addr1(a1), .hm_addr2(a2), .hm_data0(d0), .hm_data1(d1), .hm_data2(d2),
        .gt_addr(gta), .gt_data(gtd));
    always #5 clk = ~clk;

    function signed [31:0] to_q; input real v; begin to_q = $rtoi(v * 65536.0); end endfunction

    integer fd, ix, iy, timeout;
    real an1, an2, rox, roy, roz, rl, wwx, wwy, wwz, uux, uuy, uuz, vvx, vvy, vvz;
    real px_, py_, rdx, rdy, rdz, rdl, qx, qy;
    initial begin
        fd = $fopen("out.ppm", "wb");
        $fwrite(fd, "P6\n%0d %0d\n255\n", W, H);
        an1 = 0.0;
        an2 = 0.8 + 0.6 * $sin(2.2);
        if (an2 > 1.35) an2 = 1.35; if (an2 < 0.3) an2 = 0.3;
        rox = $sin(an2) * $cos(an1); roy = $cos(an2) - 0.5; roz = $sin(an2) * $sin(an1);
        rl = $sqrt(rox*rox + roy*roy + roz*roz);
        rox = 10.0 * rox / rl; roy = 10.0 * roy / rl; roz = 10.0 * roz / rl;
        wwx = -rox / 10.0; wwy = -roy / 10.0; wwz = -roz / 10.0; // normalize(0-ro), |ro|=10
        // uu = normalize(cross((0,1,0), ww)) = normalize((wwz*1-0, 0, -wwx)) -> (wwz,0,-wwx)/len
        rl = $sqrt(wwz*wwz + wwx*wwx);
        uux = wwz / rl; uuy = 0.0; uuz = -wwx / rl;
        vvx = wwy*uuz - wwz*uuy; vvy = wwz*uux - wwx*uuz; vvz = wwx*uuy - wwy*uux; // cross(ww,uu)
        ro_x = to_q(rox); ro_y = to_q(roy); ro_z = to_q(roz);
        rst = 1; repeat (5) @(negedge clk); rst = 0; @(negedge clk);
        for (iy = 0; iy < H; iy = iy + 1) begin
            for (ix = 0; ix < W; ix = ix + 1) begin
                qx = (ix + 0.5) / W; qy = 1.0 - (iy + 0.5) / H;
                px_ = (-1.0 + 2.0 * qx) * (W * 1.0 / H); py_ = -1.0 + 2.0 * qy;
                rdx = px_*uux + py_*vvx - 1.4*wwx;
                rdy = px_*uuy + py_*vvy - 1.4*wwy;
                rdz = px_*uuz + py_*vvz - 1.4*wwz;
                rdl = $sqrt(rdx*rdx + rdy*rdy + rdz*rdz);
                rd_x = to_q(rdx/rdl); rd_y = to_q(rdy/rdl); rd_z = to_q(rdz/rdl);
                // drive start on negedge to avoid a race with the DUT sampling on posedge
                @(negedge clk); start = 1; @(negedge clk); start = 0;
                timeout = 0;
                while (!done && timeout < 100000) begin @(negedge clk); timeout = timeout + 1; end
                if (timeout >= 100000) begin $display("TIMEOUT at %0d,%0d", ix, iy); $finish; end
                $fwrite(fd, "%c%c%c", out_r, out_g, out_b);
            end
        end
        $fclose(fd);
        $display("render done: %0dx%0d", W, H);
        $finish;
    end
endmodule
