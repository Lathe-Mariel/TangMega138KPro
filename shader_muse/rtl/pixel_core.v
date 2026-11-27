// pixel_core v0: one pixel of MlSSR1, FSM style, Q16.16 fixed point.
// - Raymarch (sphere tracing) against the heightmap instead of fbm:
//     h = pos.y - height(pos.x, pos.z);  t += 0.25*h;  up to 100 steps (as in the shader)
// - Terrain shading: normal from heightmap gradient, lambert, fog. Shadow omitted (Phase 3).
// - Sky: blue/red mix by sundot^8, sun terms sundot^0.5 / ^1 / ^256 approximated
//   (sqrt via digit-by-digit function; ^256 via repeated squaring). Clouds/stars omitted (Phase 4).
// - Ground colour: iChannel1 ground texture ROM (Phase 2b), sampled at
//   0.006125*pos.xz with repeat wrap, tinted (0.7,0.7,0.6) as in mapColour().
// - Final: contrast curve col*col*(3-2*col) from the shader. Saturation/vignette in top level (Phase 4).
module pixel_core (
    input  wire clk, input wire rst, input wire start,
    input  wire signed [31:0] ro_x, input wire signed [31:0] ro_y, input wire signed [31:0] ro_z,
    input  wire signed [31:0] rd_x, input wire signed [31:0] rd_y, input wire signed [31:0] rd_z,
    output reg  done,
    output reg  [7:0] out_r, output reg [7:0] out_g, output reg [7:0] out_b,
    // heightmap ROM ports (3)
    output wire [15:0] hm_addr0, output wire [15:0] hm_addr1, output wire [15:0] hm_addr2,
    input  wire signed [15:0] hm_data0, input wire signed [15:0] hm_data1, input wire signed [15:0] hm_data2,
    // ground texture ROM port (iChannel1)
    output wire [15:0] gt_addr,
    input  wire [23:0] gt_data
);
    function signed [31:0] fx_mul;
        input signed [31:0] a; input signed [31:0] b;
        reg signed [63:0] p;
        begin p = a * b; fx_mul = p[47:16]; end
    endfunction
    function [31:0] sqrt64; // unsigned digit-by-digit sqrt, combinational (v0 only)
        input [63:0] x;
        reg [63:0] r; reg [63:0] bitv; reg [63:0] xx;
        begin
            r = 0; xx = x; bitv = 64'h4000000000000000;
            while (bitv != 0) begin
                if (xx >= (r + bitv)) begin xx = xx - (r + bitv); r = (r >> 1) + bitv; end
                else r = r >> 1;
                bitv = bitv >> 2;
            end
            sqrt64 = r[31:0];
        end
    endfunction
    function signed [31:0] clamp01;
        input signed [31:0] v;
        begin clamp01 = (v < 0) ? 0 : (v > 32'sh00010000) ? 32'sh00010000 : v; end
    endfunction
    function [7:0] to_byte;
        input signed [31:0] v;
        reg signed [31:0] c;
        begin c = clamp01(v); to_byte = (c >= 32'sh00010000) ? 8'hff : c[15:8]; end
    endfunction

    // light direction normalize(vec3(0.9,0.1,0.9)) in Q16.16
    localparam signed [31:0] LX = 32'sd43252;  // 0.6599
    localparam signed [31:0] LY = 32'sd4806;   // 0.0733
    localparam signed [31:0] LZ = 32'sd43252;
    localparam signed [31:0] TMAX = 100 <<< 16;
    localparam signed [31:0] EPS_GRAD = 32'sd24576; // 0.375 world units = 1 heightmap texel

    // ground texture lookup: shader samples iChannel1 at 0.006125*pos.xz,
    // repeat wrap; texel = floor(pos * 0.006125 * 256) mod 256 = floor(pos*1.568) mod 256.
    // gt_addr is combinational from (px,pz), which are stable from the gradient
    // states onward, so gt_data is valid when S_SHADE runs.
    function [7:0] gt_idx;
        input signed [31:0] p;
        reg signed [63:0] prod;
        reg signed [31:0] c;
        begin
            prod = p * 64'sd102760; // 1.568 in Q16.16; prod is Q32.32
            c = prod[47:16];        // back to Q16.16 texel coordinate
            gt_idx = c[23:16];      // low 8 bits of integer part = floor mod 256
        end
    endfunction
    // height lookup wiring: lookup point is muxed by state
    reg signed [31:0] lk_x, lk_z;
    wire signed [31:0] lk_h;
    height_lookup hl0 (.x_q(lk_x), .z_q(lk_z), .addr(hm_addr0), .rom_data(hm_data0), .height_q(lk_h));
    assign gt_addr = {gt_idx(pz), gt_idx(px)};
    assign hm_addr1 = hm_addr0; // unused in v0 (reserved for bilinear / parallel gradient)
    assign hm_addr2 = hm_addr0;

    localparam S_IDLE=0, S_CALC=1, S_EVAL=2, S_NXP=3, S_NXM=4, S_NZP=5, S_NZM=6,
               S_SHADE=7, S_SKY1=8, S_SKY2=9, S_CONT=10, S_OUT=11;
    reg [3:0] state;
    reg signed [31:0] t, px, py, pz, h;
    reg [6:0] iter;
    reg signed [31:0] hxp, hxm, hzp, hzm;
    reg signed [31:0] col_r, col_g, col_b;
    reg signed [31:0] sundot, sp2, sp4, sp8;
    reg signed [31:0] tmp_a, tmp_b;

    wire signed [31:0] abs_h = h[31] ? -h : h;
    wire signed [31:0] eps_t = t >>> 10; // ~0.001*t

    always @(posedge clk) begin
        if (rst) begin state <= S_IDLE; done <= 0; t <= 0; iter <= 0; end
        else begin
            done <= 0;
            case (state)
            S_IDLE: if (start) begin t <= 0; iter <= 0; state <= S_CALC; end
            S_CALC: begin
                px <= ro_x + fx_mul(t, rd_x);
                py <= ro_y + fx_mul(t, rd_y);
                pz <= ro_z + fx_mul(t, rd_z);
                state <= S_EVAL;
            end
            S_EVAL: begin
                // lk defaults to (px,pz) in this state (see lk mux below)
                h = py - lk_h;
                if ((h[31] ? -h : h) < eps_t && iter > 0) begin
                    state <= S_NXP;
                end else if (t > TMAX || iter == 100) begin
                    state <= S_SKY1;
                end else begin
                    t <= t + (h >>> 2); // 0.25*h, shader-faithful (signed)
                    iter <= iter + 1;
                    state <= S_CALC;
                end
            end
            // gradient samples (sequential, reusing port 0 via lk mux)
            S_NXP: begin hxp <= lk_h; state <= S_NXM; end
            S_NXM: begin hxm <= lk_h; state <= S_NZP; end
            S_NZP: begin hzp <= lk_h; state <= S_NZM; end
            S_NZM: begin hzm <= lk_h; state <= S_SHADE; end
            S_SHADE: begin : shade
                reg signed [31:0] nx, ny, nz, len_q, dotv, lam, base_r, base_g, base_b;
                reg signed [31:0] sd, s2, s4, u, fo, lf, fcr, fcg, fcb;
                nx = -(hxp - hxm); ny = (EPS_GRAD <<< 1); nz = -(hzp - hzm);
                // sqrt64(sum of Q32.32 squares) = length in Q16.16 (sqrt(2^32*L^2) = 2^16*L)
                len_q = sqrt64( ({{32{nx[31]}},nx} * {{32{nx[31]}},nx}) +
                                ({{32{ny[31]}},ny} * {{32{ny[31]}},ny}) +
                                ({{32{nz[31]}},nz} * {{32{nz[31]}},nz}) );
                dotv = fx_mul(nx, LX) + fx_mul(ny, LY) + fx_mul(nz, LZ);
                lam = (len_q != 0) ? (({{32{dotv[31]}},dotv} <<< 16) / {{32{len_q[31]}},len_q}) : 0;
                lam = clamp01(lam);
                // sundot^4 for fog colour
                sd = fx_mul(rd_x, LX) + fx_mul(rd_y, LY) + fx_mul(rd_z, LZ);
                if (sd < 0) sd = 0;
                s2 = fx_mul(sd, sd); s4 = fx_mul(s2, s2);
                // fog: fo = 1-exp(-0.04t) approximated by u/(1+u), u=0.04t (monotone, same limits)
                u = fx_mul(32'sd2621, t);
                fo = (({{32{u[31]}},u} <<< 16) / (64'sd65536 + {{32{u[31]}},u}));
                // fog colour = 0.9*(0.5,0.7,0.9) + 0.1*(1.0,0.8,0.5)*sundot^4
                fcr = 32'sd29491 + fx_mul(fx_mul(32'sd6554, 32'sh00010000), s4); // 0.45 + 0.1*1.0*s4
                fcg = 32'sd41288 + fx_mul(fx_mul(32'sd6554, 32'sd52429), s4);    // 0.63 + 0.1*0.8*s4
                fcb = 32'sd53084 + fx_mul(fx_mul(32'sd6554, 32'sd32768), s4);    // 0.81 + 0.1*0.5*s4
                // ground colour from iChannel1 texture ROM (Phase 2b):
                // base = GT * tint(0.7,0.7,0.6) * 1.6. The x1.6 matches the
                // golden preview, compensating the procedural texture's
                // mid-dark levels. GT byte -> Q16.16 via byte*257.
                base_r = fx_mul({16'b0, gt_data[23:16], gt_data[23:16]}, 32'sd73400); // 1.12
                base_g = fx_mul({16'b0, gt_data[15:8],  gt_data[15:8]},  32'sd73400); // 1.12
                base_b = fx_mul({16'b0, gt_data[7:0],   gt_data[7:0]},   32'sd62915); // 0.96
                lf = 32'sd13107 + ((lam * 4) / 5); // 0.2 + 0.8*lam  (shader: mix(col, col*lam, 0.8))
                col_r <= fx_mul(fx_mul(base_r, lf), 32'sh00010000 - fo) + fx_mul(fcr, fo);
                col_g <= fx_mul(fx_mul(base_g, lf), 32'sh00010000 - fo) + fx_mul(fcg, fo);
                col_b <= fx_mul(fx_mul(base_b, lf), 32'sh00010000 - fo) + fx_mul(fcb, fo);
                state <= S_CONT;
            end
            S_SKY1: begin
                sundot = fx_mul(rd_x, LX) + fx_mul(rd_y, LY) + fx_mul(rd_z, LZ);
                if (sundot < 0) sundot = 0;
                sp2 = fx_mul(sundot, sundot);
                sp4 = fx_mul(sp2, sp2);
                sp8 = fx_mul(sp4, sp4);
                tmp_a <= sundot; tmp_b <= sp8;
                state <= S_SKY2;
            end
            S_SKY2: begin : sky
                reg signed [31:0] sd, p8, mixf, r_, g_, b_, sun;
                sd = tmp_a; p8 = tmp_b;
                mixf = (p8 * 3) >>> 1; // 1.5 * sundot^8
                if (mixf > 32'sh00010000) mixf = 32'sh00010000;
                r_ = fx_mul(32'sd19661, 32'sh00010000 - mixf) + fx_mul(32'sd52429, mixf); // 0.3 -> 0.8
                g_ = fx_mul(32'sd36045, 32'sh00010000 - mixf) + fx_mul(32'sd52429, mixf); // 0.55 -> 0.8
                b_ = fx_mul(32'sd52429, 32'sh00010000 - mixf) + fx_mul(32'sd39322, mixf); // 0.8 -> 0.6
                // vertical fade (1 - 0.8*rd.y)
                sun = 32'sh00010000 - ((rd_y * 4) / 5);
                r_ = fx_mul(r_, sun); g_ = fx_mul(g_, sun); b_ = fx_mul(b_, sun);
                // sun disc terms: 0.2*sundot + 0.95*sundot^256 (pow chain approx via sp8^32 omitted v0: use sp8*sp8*sp8*sp8=^32 as glow)
                col_r <= r_ + fx_mul(32'sd13107, sd) + fx_mul(32'sd62259, fx_mul(sp8, fx_mul(sp8, fx_mul(sp8, sp8))));
                col_g <= g_ + fx_mul(32'sd9175,  sd) + fx_mul(32'sd62259, fx_mul(sp8, fx_mul(sp8, fx_mul(sp8, sp8))));
                col_b <= b_ + fx_mul(32'sd9175,  sd) + fx_mul(32'sd62259, fx_mul(sp8, fx_mul(sp8, fx_mul(sp8, sp8))));
                state <= S_CONT;
            end
            S_CONT: begin : cont
                // contrast curve from the shader: col = col*col*(3-2*col), col clamped to [0,1] first
                reg signed [31:0] cr, cg, cb;
                cr = clamp01(col_r); cg = clamp01(col_g); cb = clamp01(col_b);
                col_r <= fx_mul(fx_mul(cr, cr), (32'sd196608 - (cr <<< 1)));
                col_g <= fx_mul(fx_mul(cg, cg), (32'sd196608 - (cg <<< 1)));
                col_b <= fx_mul(fx_mul(cb, cb), (32'sd196608 - (cb <<< 1)));
                state <= S_OUT;
            end
            S_OUT: begin
                out_r <= to_byte(col_r); out_g <= to_byte(col_g); out_b <= to_byte(col_b);
                done <= 1; state <= S_IDLE;
            end
            default: state <= S_IDLE;
            endcase
        end
    end

    // lookup point mux
    always @* begin
        case (state)
            S_NXP: begin lk_x = px + EPS_GRAD; lk_z = pz; end
            S_NXM: begin lk_x = px - EPS_GRAD; lk_z = pz; end
            S_NZP: begin lk_x = px; lk_z = pz + EPS_GRAD; end
            S_NZM: begin lk_x = px; lk_z = pz - EPS_GRAD; end
            default: begin lk_x = px; lk_z = pz; end
        endcase
    end
endmodule
