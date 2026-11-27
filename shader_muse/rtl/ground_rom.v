// Ground texture ROM: 256x256, 24-bit RGB (8 bits/channel), iChannel1.
// Generated from golden/ground_texture.npy (procedural tileable rock/grass/sand
// mottle, the agreed iChannel1 assumption) by golden/gen_assets.py.
// Address = row(z)*256 + col(x), matching heightmap_rom addressing.
// v0 uses an asynchronous read for simulation simplicity, like heightmap_rom;
// for synthesis on GW5AST this must become a synchronous BSRAM read (TODO Phase 3).
// Note: the texture varies slowly (per-channel std ~0.016), so neighbouring
// texels quantize to near-identical RGB; the visible variation is large-scale.
module ground_texture_rom (
    input  wire [15:0] addr,
    output wire [23:0] data
);
    reg [23:0] mem [0:65535];
    initial begin
        $readmemh("ground_texture.hex", mem);
    end
    assign data = mem[addr];
endmodule
