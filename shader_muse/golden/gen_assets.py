#!/usr/bin/env python3
"""
Generate FPGA assets under the agreed texture assumptions:
  iChannel0 = 256x256 random noise texture (Shadertoy standard style)
  iChannel1 = tileable ground/rock texture (procedurally generated here)
Outputs:
  ../rtl/heightmap.hex   256x256 heights, signed 16-bit, Q8.8, row-major (z row, x col)
                         world extent [-48, +48] in x and z, from heightmap.npy (512) downsampled
  ground_texture.png     256x256 tileable ground texture preview / golden use
  noise_texture.png      256x256 noise preview
Height convention: surface_y = height(x,z)  (negative values, approx -18..0 in the source shader)
"""
import numpy as np
from PIL import Image
import os

HERE = os.path.dirname(os.path.abspath(__file__))
rng = np.random.default_rng(42)

# --- ground texture: tileable value-noise based rock/grass mottle ---
def tileable_noise(n, octaves=5, seed=7):
    r = np.random.default_rng(seed)
    out = np.zeros((n, n)); amp, total = 1.0, 0.0
    for o in range(octaves):
        g = 2 ** o
        grid = r.random((g, g))
        # smooth tileable upsample via FFT-free bilinear with wrap
        yy, xx = np.mgrid[0:n, 0:n]
        fx = xx / n * g; fz = yy / n * g
        ix, iz = np.floor(fx).astype(int) % g, np.floor(fz).astype(int) % g
        tx, tz = fx - np.floor(fx), fz - np.floor(fz)
        ix1, iz1 = (ix + 1) % g, (iz + 1) % g
        v = (grid[iz, ix] * (1-tx) + grid[iz, ix1] * tx) * (1-tz) + (grid[iz1, ix] * (1-tx) + grid[iz1, ix1] * tx) * tz
        out += amp * v; total += amp; amp *= 0.5
    return out / total

n1 = tileable_noise(256, 5, 7)
n2 = tileable_noise(256, 4, 13)
rock = np.array([0.48, 0.44, 0.40]); grass = np.array([0.32, 0.42, 0.22]); sand = np.array([0.62, 0.58, 0.45])
mix1 = np.clip((n1 - 0.35) * 3, 0, 1)[..., None]
mix2 = np.clip((n2 - 0.45) * 4, 0, 1)[..., None]
tex = rock * (1 - mix1) + grass * mix1
tex = tex * (1 - 0.4 * mix2) + sand * (0.4 * mix2)
tex = np.clip(tex * (0.85 + 0.3 * n2[..., None]), 0, 1)
Image.fromarray((tex * 255).astype(np.uint8)).save(os.path.join(HERE, "ground_texture.png"))
np.save(os.path.join(HERE, "ground_texture.npy"), tex.astype(np.float32))
# ground_texture.hex for the RTL ground ROM: 256x256, one 24-bit RGB word per line
qtex = np.clip(np.round(tex * 255), 0, 255).astype(np.uint32)
packed = (qtex[:, :, 0] << 16) | (qtex[:, :, 1] << 8) | qtex[:, :, 2]
with open(os.path.join(HERE, "..", "rtl", "ground_texture.hex"), "w") as f:
    for v in packed.flat:
        f.write(f"{v:06x}\n")
print(f"ground_texture.hex: {packed.size} entries")

noise = rng.random((256, 256))
Image.fromarray((noise * 255).astype(np.uint8)).save(os.path.join(HERE, "noise_texture.png"))

# --- heightmap.hex: downsample 512 -> 256, quantize Q8.8 signed ---
H = np.load(os.path.join(HERE, "heightmap.npy"))  # 512x512 float, extent +-48
H256 = H.reshape(256, 2, 256, 2).mean(axis=(1, 3))
q = np.clip(np.round(H256 * 256.0), -32768, 32767).astype(np.int64)
u = (q & 0xFFFF).astype(np.uint32)
hexpath = os.path.join(HERE, "..", "rtl", "heightmap.hex")
with open(hexpath, "w") as f:
    for v in u.flat:
        f.write(f"{v:04x}\n")
print(f"wrote {hexpath}: {u.size} entries, height {H256.min():.2f}..{H256.max():.2f}")
print("ground/noise texture previews saved")
