# Apex GP — Moto Racing 3D

Game balap motor 3D (Godot 4.3, Android) dengan fisika slide ala GP Bikes:
rem keras di kecepatan tinggi membuat ban belakang selip (brake-slide),
counter-steer untuk recover, slide berlebihan = low-side crash.

## Sirkuit

| Sirkuit | Layout | Panjang | Karakter |
|---|---|---|---|
| **Le Mans (Bugatti)** | Chicane Dunlop, esses, hairpin Garage Vert | ±4.19 km | Elevasi lembut, padang rumput luas |
| **Mandalika** | Straight tepi pantai selatan, sweeper timur, esses utara, hairpin barat | ±4.30 km | Datar, pasir & laut |
| **Portimao (Algarve)** | Roller-coaster naik-turun | ±4.65 km | Elevasi ekstrem ±21 m, rumput kering |

## Fitur

- Tekstur HD 4K prosedural (asphalt + normal + roughness per sirkuit, rumput
  per tema, gravel, pasir, beton, kerb) — digenerate oleh
  [`tools/gen_hd_assets.py`](tools/gen_hd_assets.py), bukan disimpan di repo.
- Langit prosedural, kabut, bayangan matahari, 3 lap per race, ghost lap
  terbaik, sektor, leaderboard lokal per sirkuit & per motor.
- APK yang dihasilkan **> 300 MB** karena tekstur HD lossless menempel di
  dalam `.pck` (workflow memverifikasi ukuran ini sebelum upload artifact).

## Build APK (CI)

Workflow `.github/workflows/build-apex-gp.yml` di repo induk:

1. Generate tekstur HD: `pip install pillow numpy` lalu
   `python3 apex-gp/tools/gen_hd_assets.py` (±500 MB PNG 4K).
2. Import proyek (`--path apex-gp --import`) lalu export preset **Android**.
3. Verifikasi `apex-gp.apk` > 314.572.800 byte, upload sebagai artifact
   `apex-gp-hd-apk`.

Jalankan manual: tab **Actions → Build Apex GP APK (HD) → Run workflow**.

## Build lokal (opsional)

```bash
python3 -m venv /tmp/apexvenv && /tmp/apexvenv/bin/pip install pillow numpy
/tmp/apexvenv/bin/python apex-gp/tools/gen_hd_assets.py   # isi apex-gp/textures/
/tmp/apexvenv/bin/python apex-gp/tools/gen_hd_assets.py   # ulangi bila perlu
APEX_SCALE=0.25 /tmp/apexvenv/bin/python apex-gp/tools/gen_hd_assets.py  # tes cepat
```

Lalu buka folder ini di Godot 4.3 dan export preset Android seperti biasa
(`export/android/android_sdk_path` & `export/android/java_sdk_path` terisi +
`rendering/textures/vram_compression/import_etc2_astc=true` — syarat
validasi export Android Godot 4.3 di Linux).

## Kontrol

- **W / ↑** gas · **S / ↓** rem · **A D / ← →** steer (lean)
- **Esc** ke menu · **R** reset ke trek saat crash/mogok
- Sentuh: tombol steer/gas/brake di layar

Folder `textures/*.png` dan `build/` di-ignore git (hasil generate/build).
