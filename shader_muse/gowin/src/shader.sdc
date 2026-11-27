// Timing constraints
create_clock -name clk_50 -period 20.000 -waveform {0 10} [get_ports {clk}]
// After generating the PLL/CLKDIV IP for clock_gen, add generated-clock
// constraints for clk_pixel (13.468 ns, 74.25 MHz) and clk_5x (2.694 ns,
// 371.25 MHz) following the IP's own .sdc if it provides one.
