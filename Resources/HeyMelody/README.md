# Extracted HeyMelody 17.6.5 Assets & Opening Animations

This directory contains visual renders, Lottie animations, and video shader/config definitions extracted directly from `HeyMelody 17.6.5`:

- **3D Earbud & Case PNGs** (converted from APK `.webp` resources with alpha preserved):
  - `ear_left.png`, `ear_right.png`, `earbuds_pair.png` — In-ear TWS renders (used by the **HeyMelody 3D** opening popup animation)
  - `ear_left_ows.png`, `ear_right_ows.png`, `earbuds_ows.png` — Open-ear / clip earbud renders (OnePlus Open Buds, Buds Clip)
  - `earbuds_neck.png` — Neckband render (OnePlus Bullets Wireless)
  - `case_open_buds.png`, `case_open_pairing.png` — Open case illustrations
- **`lottie/`** — All connection, pairing, multi-connect, spatial audio, and Zen Mode Lottie JSON animations embedded in HeyMelody (`res/raw/` & `res/raw-night/`).
- **`shaders/`** — Official HeyMelody side-by-side RGB+Alpha GLSL shader (`melody_common_alpha_shader.glsl`) and popup timing configs (`melody_ui_custom_dress_video_config.json`).

## Using Per-Model Cloud 3D Opening Videos (`boot.mp4`)

Per-model 3D case-opening `.mp4` videos (such as the rotating OnePlus Buds Pro 4 case) are **not embedded inside the HeyMelody APK** — HeyMelody downloads them dynamically from HeyTap's cloud theme catalog (`PersonalDress`) into the app's storage on Android.

If you have any downloaded HeyMelody theme `.zip` or `boot.mp4` file from your phone:
1. Open **Connection popup → Custom → Choose image, video or HeyMelody .zip…**
2. Select the `.zip` theme pack or `.mp4` file.
3. Choose the matching **Video shader**:
   - **HeyMelody Alpha** — composites side-by-side RGB + Alpha matte `boot.mp4` videos transparently over Liquid Glass (`melody_common_alpha_shader.glsl`).
   - **Dark Matte** — keys out the `#FBFBFB` white studio backdrop from default HeyMelody `boot.mp4` animations for dark mode (`HeadmodVideoMatte`).
