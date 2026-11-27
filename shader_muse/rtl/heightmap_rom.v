// Heightmap ROM: 256x256, signed 16-bit Q8.8 heights.
// World extent: x,z in [-48, +48]. Address = row(z)*256 + col(x).
// v0 uses asynchronous reads for simulation simplicity; for synthesis on
// GW5AST this must become a synchronous BSRAM with a pipelined lookup (TODO Phase 3).
// Three read ports: p0 = raymarch / centre, p1 = x+eps, p2 = x-eps (reused for z in shade).
module heightmap_rom (
    input  wire [15:0] addr0,
    input  wire [15:0] addr1,
    input  wire [15:0] addr2,
    output wire signed [15:0] data0,
    output wire signed [15:0] data1,
    output wire signed [15:0] data2
);
    reg [15:0] mem [0:65535];
    initial begin
        $readmemh("heightmap.hex", mem);
    end
    assign data0 = mem[addr0];
    assign data1 = mem[addr1];
    assign data2 = mem[addr2];
endmodule
