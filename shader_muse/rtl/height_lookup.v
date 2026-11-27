// Convert world (x,z) Q16.16 to a heightmap address (nearest neighbour, v0).
// index = (coord + 48) * 255/96, clamped to [0,255]. 255/96 = 85/32 exactly scaled:
// pos_q = (coord_q16 + 48<<16) * 85  -> texel coordinate in Q(16+?) ; we take integer part.
// Implementation: shifted = (coord + 48) in Q16.16 (unsigned range 0..96<<16)
// texel_int = (shifted * 85) >> (16+5)   [= shifted/65536 * 85/32]
module height_addr (
    input  wire signed [31:0] x_q,
    input  wire signed [31:0] z_q,
    output wire [15:0] addr
);
    function [7:0] to_index;
        input signed [31:0] c_q;
        reg signed [63:0] shifted;
        reg signed [63:0] texel;
        begin
            shifted = c_q + (48 <<< 16);
            if (shifted < 0) shifted = 0;
            texel = (shifted * 85) >>> 21; // /2^16 (to units) then *85/32 = >>5 combined: >>21 with *85 pre-scaled? see below
            // NOTE: (shifted * 85) >>> 21 == coord_units * 85/32 in integer texels
            if (texel > 255) texel = 255;
            if (texel < 0) texel = 0;
            to_index = texel[7:0];
        end
    endfunction
    wire [7:0] col = to_index(x_q);
    wire [7:0] row = to_index(z_q);
    assign addr = {row, col};
endmodule

// Full lookup: address + ROM data -> height in Q16.16 (sign-extend Q8.8 << 8)
module height_lookup (
    input  wire signed [31:0] x_q,
    input  wire signed [31:0] z_q,
    output wire [15:0] addr,
    input  wire signed [15:0] rom_data,
    output wire signed [31:0] height_q
);
    height_addr ha (.x_q(x_q), .z_q(z_q), .addr(addr));
    assign height_q = {{8{rom_data[15]}}, rom_data, 8'b0};
endmodule
