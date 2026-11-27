#!/usr/bin/env python3
"""
Golden model for Shadertoy MlSSR1 (terrain raymarcher).
Purpose: RTL verification reference, NOT a fast renderer.
Key FPGA-relevant simplification demonstrated here:
  - Terrain height h(x,z) does NOT depend on time -> precompute a heightmap once.
  - Raymarch then needs only 1 height lookup/step instead of 8 noise fetches/step.
Texture assumptions (Shadertoy page was not reachable):
  - iChannel0: 256x256 random noise, .x channel, wrap=repeat, nearest here
               (original uses lod bias -100; filtering difference is an open item)
  - iChannel1: replaced by a procedural tint (original texture unknown)
"""
import numpy as np
from PIL import Image
import sys

rng = np.random.default_rng(42)
NOISE = rng.random((256, 256), dtype=np.float32)  # iChannel0 .x

M2 = np.array([[0.8, 0.6], [-0.6, 0.8]], dtype=np.float64)  # note GLSL mat2 is column-major; m2*p below matches shader intent approx.

def tex_noise(px, pz):
    """texture(iChannel0, p/256).x with repeat wrap, nearest"""
    ix = np.floor(px).astype(np.int64) % 256
    iz = np.floor(pz).astype(np.int64) % 256
    # shader samples at p/256 in UV -> texel = p mod 256
    return NOISE[iz, ix]

def fbm(px, pz):
    f = np.zeros_like(px, dtype=np.float64)
    amp, x, z = 0.5, px.copy(), pz.copy()
    for scale in (2.02, 2.03, 2.01, 1.0):
        f += amp * tex_noise(x, z)
        if scale != 1.0:
            nx = (0.8 * x + 0.6 * z) * scale
            nz = (-0.6 * x + 0.8 * z) * scale
            x, z = nx, nz
        amp *= 0.5
    return f / 0.9375

def height(x, z):
    """surface y: map() = p.y + 19*fbm(xz*0.091) - 0.35*fbm(xz*10) == 0"""
    return -19.0 * fbm(x * 0.091, z * 0.091) + 0.35 * fbm(x * 10.0, z * 10.0)

# ---- Precompute heightmap (the FPGA boot-time step) ----
# Region: camera orbits at radius 10 looking at origin; hits mostly within +-40
N, EXT = 512, 48.0
print(f"precomputing heightmap {N}x{N} over [-{EXT},{EXT}] ...", flush=True)
xs = np.linspace(-EXT, EXT, N)
gx, gz = np.meshgrid(xs, xs)
H = height(gx, gz)
np.save("heightmap.npy", H.astype(np.float32))
print(f"height range {H.min():.2f} .. {H.max():.2f}")

def height_lookup(x, z):
    fx = np.clip((x + EXT) / (2 * EXT) * (N - 1), 0, N - 1.001)
    fz = np.clip((z + EXT) / (2 * EXT) * (N - 1), 0, N - 1.001)
    ix, iz = fx.astype(int), fz.astype(int)
    tx, tz = fx - ix, fz - iz
    return ((H[iz, ix] * (1 - tx) + H[iz, ix + 1] * tx) * (1 - tz)
            + (H[iz + 1, ix] * (1 - tx) + H[iz + 1, ix + 1] * tx) * tz)

def render(W=320, Hh=180, time=0.0, use_heightmap=True):
    qx, qy = np.meshgrid(np.linspace(0, 1, W), np.linspace(1, 0, Hh))
    px = -1 + 2 * qx; px *= W / Hh
    py = -1 + 2 * qy
    an1 = 0.2 * time
    an2 = np.clip(0.8 + 0.6 * np.sin(2.2 + time * 0.11), 0.3, 1.35)
    ro = 10.0 * np.array([np.sin(an2) * np.cos(an1), np.cos(an2) - 0.5, np.sin(an2) * np.sin(an1)])
    ro = ro / np.linalg.norm(ro) * 10.0
    ww = -ro / np.linalg.norm(ro)
    uu = np.cross([0, 1, 0], ww); uu /= np.linalg.norm(uu)
    vv = np.cross(ww, uu)
    rd = px[..., None] * uu + py[..., None] * vv - 1.4 * ww
    rd /= np.linalg.norm(rd, axis=-1, keepdims=True)

    t = np.zeros((Hh, W)); hit = np.zeros((Hh, W), bool); alive = np.ones((Hh, W), bool)
    hfun = (lambda X, Y, Z: Y - height_lookup(X, Z)) if use_heightmap else (lambda X, Y, Z: Y - height(X, Z))
    for i in range(100):
        X = ro[0] + t * rd[..., 0]; Y = ro[1] + t * rd[..., 1]; Z = ro[2] + t * rd[..., 2]
        h = hfun(X, Y, Z)
        step = alive & (np.abs(h) >= 0.001 * np.maximum(t, 1.0)) & (t <= 100)
        if not step.any(): break
        t = np.where(step, t + 0.25 * np.abs(h) * np.sign(h) if False else t + 0.25 * h, t)
        # shader does t += 0.25*h.x where h.x can be negative below surface; keep as-is for fidelity
        alive = step
    hit = (t <= 100) & (t > 0)
    pos = ro + t[..., None] * rd
    light = np.array([0.9, 0.1, 0.9]); light /= np.linalg.norm(light)
    sundot = np.clip(rd @ light, 0, 1)
    col = np.zeros((Hh, W, 3))
    # sky
    sky = (np.array([0.3, 0.55, 0.8]) * (1 - sundot)[..., None] * 0 +
           (np.array([0.3, 0.55, 0.8])[None, None, :] * (1 - 0 * sundot[..., None])))
    mixv = (1.5 * sundot ** 8)[..., None]
    skycol = (np.array([0.3, 0.55, 0.8]) * (1 - mixv) + np.array([0.8, 0.8, 0.6]) * mixv)
    skycol *= (1.0 - 0.8 * rd[..., 1])[..., None]
    skycol += (0.1 * np.array([0.9, 0.3, 0.9]) * (sundot ** 0.5)[..., None] +
               0.2 * np.array([1., 0.7, 0.7]) * sundot[..., None] +
               0.95 * (sundot ** 256)[..., None])
    col[:] = skycol
    # terrain: normal from heightmap gradient, simple lambert + fog (shadow omitted in preview)
    if hit.any():
        eps = 0.15
        hx = height_lookup(pos[..., 0] + eps, pos[..., 2]) - height_lookup(pos[..., 0] - eps, pos[..., 2])
        hz = height_lookup(pos[..., 0], pos[..., 2] + eps) - height_lookup(pos[..., 0], pos[..., 2] - eps)
        nor = np.stack([-hx, np.full_like(hx, 2 * eps), -hz], -1); nor /= np.linalg.norm(nor, axis=-1, keepdims=True)
        lam = np.clip(nor @ light, 0, 1)
        # iChannel1 = ground texture (agreed assumption), sampled at 0.006125*pos.xz, repeat wrap
        GT = np.load("ground_texture.npy")
        gi = np.floor(pos[..., 0] * 0.006125 * 256).astype(int) % 256
        gj = np.floor(pos[..., 2] * 0.006125 * 256).astype(int) % 256
        base = GT[gj, gi] * np.array([0.7, 0.7, 0.6]) * 1.6  # texture*tint; x1.6 compensates GT mid-dark levels for preview
        tcol = base * (0.3 + 0.7 * lam)[..., None]
        fo = (1 - np.exp(-0.04 * t))[..., None]
        fco = 0.9 * np.array([0.5, 0.7, 0.9]) + 0.1 * np.array([1.0, 0.8, 0.5]) * (sundot ** 4)[..., None]
        tcol = tcol * (1 - fo) + fco * fo
        col = np.where(hit[..., None], tcol, col)
    col = np.clip(col, 0, 1); col = col * col * (3 - 2 * col)
    img = Image.fromarray((np.clip(col, 0, 1) * 255).astype(np.uint8))
    out = sys.argv[1] if len(sys.argv) > 1 else "preview.png"
    img.save(out); print(f"saved {out}  hit rate {hit.mean()*100:.1f}%")

if __name__ == "__main__":
    render()
