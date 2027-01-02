# eevo · Unity 6 LTS (URP 2.5D)

Clean-house Unity 6 LTS project scaffold aligned with [`docs/06-unity-agent-protocol.md`](../docs/06-unity-agent-protocol.md).
No `.meta` files or scene YAML are hand-authored; Unity generates genuine `.meta` GUIDs on first open and via `EevoPrototypeBuilder`.

## 3-Step Launch Guide

1. **Install Unity Hub + Unity 6 LTS** (`6000.0 LTS`, e.g., `6000.0.32f1` or newer `6000.0.x`).
2. **Open this folder** via Unity Hub → **Add → Add project from disk** → `/Users/tgeng/dev/eevo/unity` (wait 2–5 min for package import & initial `.meta` generation).
3. **Generate & play**: in the top menu click **`Eevo → Build Vertical Slice Prototype`**, then press **Play ▶**.

> **URP Note**: If `Project Settings → Graphics → Default Render Pipeline` is unassigned, create/assign a **URP Asset** (`Assets → Create → Rendering → URP Asset (with Universal Renderer)`) to enable ACES tonemapping, Bloom, and Vignette.

## World Scale (`D-100`)

- **`1 Unity unit ≈ 0.20 m (20 cm)`** (1 `EEVO-03` porcelain bell height).
- Human staircase step = `1.0 u` tall; human safety railing = `5.5 u` tall; valve handwheel = `3.2 u` diameter.

## Controls (`D-62` + Test Hotkeys)

| Action | Keyboard | Gamepad |
| --- | --- | --- |
| Move / Aim (`0.0g` turns aim only) | `A/D`, `W/S`, Arrows | Left Stick / D-Pad |
| Jump / Glide / Jelly (`0.0g` air brake) | `Space` | `A` |
| Iron Ball (hold; keeps slide momentum) | `F` | `B` |
| Light Parry / Swallow / Bell Tuck | `L` | `LB` |
| Heavy Parry (red laser `D-83`) | `F + L` | `B + LB` |
| Dash / Jet (`D-56`) | `Left Shift` | `RB` |
| Scarf Whip / Down Pogo | `J` | `X` |
| Grapple Spring (`D-96`) / Magnet Rail | `U` | `RT` |
| Free Chime Ring (`0` energy) | `K` | `Y` |
| Overcharge Ultimate (`D-61`) | `Q` | `LT` |
| Instant Lossless Respawn (`D-06`) | `R` | — |
| Toggle `0.0g` / Vacuum / Power Zone | `G` / `V` / `P` | — |
| Spawn Bolt / Ground Wave / Red Laser | `1` / `2` / `3` | — |
