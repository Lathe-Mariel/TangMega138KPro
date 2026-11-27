// clock_gen: 50 MHz board clock -> 74.25 MHz pixel clock + 371.25 MHz (5x) serial clock.
//
// *** REPLACE THE BODY WITH GOWIN IP BEFORE SYNTHESIS ***
// In Gowin IDE: IP Core Generator -> Clock -> PLL, then a CLKDIV (or a PLL with two outputs):
//   - Input: 50 MHz (port clk on pin P16)
//   - Output A: 371.25 MHz  -> connect to clk_5x
//   - Output B:  74.25 MHz  -> connect to clk_pixel   (or CLKDIV /5 from 371.25 MHz)
//   - lock output           -> connect to lock
// Keep this module's port list unchanged; top.v and the rest of the design
// only depend on this interface. A behavioural version for simulation lives
// in sim/clock_gen_sim.v (do NOT add both to the Gowin project).
module clock_gen (
    input  wire clk_50,
    input  wire rst_n_in,
    output wire clk_pixel,
    output wire clk_5x,
    output wire lock
);
    // Placeholder body so the project elaborates before IP generation.
    // It does NOT produce the right frequencies.
    assign clk_pixel = clk_50;
    assign clk_5x = clk_50;
    assign lock = rst_n_in;
endmodule
