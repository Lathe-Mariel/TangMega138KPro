// Fixed-point format for v0 RTL: signed Q16.16 in 32 bit.
// Correctness-first (1 FSM core). 18-bit optimisation is Phase 3.
// Multiplication: Q16.16 x Q16.16 -> take bits [47:16] of the 64-bit product.
`define FX_ONE 32'sh0001_0000
`define FX_FROM_INT(i) ((i) <<< 16)
