# Moto Time Attack GP

Game balap motor 2D top-down, mode TIME ATTACK saja. Dibuat dengan Godot 4 dan GDScript.

## Isi
- 3 sirkuit dengan layout dirombak meniru bentuk asli: Valencia (loop lonjong anti-clockwise, hairpin barat daya), Mandalika (straight selatan di tepi laut, sisi utara berkelok, hairpin barat), Portimao (elevasi roller-coaster, hairpin puncak, straight selatan) — 3 lap, sektor S1/S2/S3. Dressing: gantry start, tribun, lampu sorot, tumpukan ban di apex, papan iklan, pohon & bukit
- 4 motor: MD-25 (merah), YM-25 (biru), KT-25 (orange), AP-25 (hitam) — model dirombak total jadi superbike detail: ban torus + pelek berjari + disc brake, fork depan yang ikut belok visual, fairing & hidung lancip, windscreen, knalpot, rider full badan (helm visor, lengan ke stang, lutut tekuk)
- Ghost rider (on/off) yang membalap **lap terbaik tersimpan** (persisten antar-sesi)
- Best Lap, Last Lap, Total Time; lap invalid jika keluar trek (atau lewat tembok) — hanya lap itu yang batal, lap valid lain dalam run yang sama tetap masuk leaderboard
- Leaderboard lokal Top 10 per sirkuit, diurutkan berdasarkan **waktu lap terbaik**
- Kontrol: tilt (HP) atau WASD/panah (PC), tombol GAS dan BRAKE di layar. Keyboard bisa diremap lewat Input Map (`steer_left`, `steer_right`, `gas`, `brake` di Project Settings)
- Fisika ala GP Bikes: ban punya batas grip — belok/rem terlalu agresif bikin motor **slide** (pantat keluar). Slide ringan bisa diselamatkan; slide ekstrem = low-side (crash). Rem keras di kecepatan tinggi juga memicu slide (brake slide).

## Struktur
- scenes/ : menu.tscn, valencia.tscn, mandalika.tscn, portimao.tscn
- scripts/ : global.gd, menu.gd, track.gd, bike.gd, math_utils.gd, test_runner.gd
- assets/ : kosong (pakai grafis procedural)
- .github/workflows/ : build-apk.yml, test.yml

## Tes Otomatis
Fungsi murni (`MathUtils`: format waktu, chaikin, urutkan leaderboard) diuji lewat `scripts/test_runner.gd`.
Jalankan lokal:
```
godot --headless --script res://scripts/test_runner.gd
```
Atau otomatis lewat GitHub Actions "Test" tiap push/PR.

## Download APK
1. Push ke branch main.
2. Buka tab Actions di GitHub, pilih run terakhir "Build APK".
3. Di bagian bawah, unduh artifact "moto-time-attack-gp-apk".

## Catatan
- Koordinat sirkuit adalah pendekatan, bukan denah resmi. Ganti titik di `TRACKS` pada track.gd dengan data asli.
- Jalankan sekali di editor Godot 4.3 lalu commit ulang `export_presets.cfg` bila perlu.
- Folder `.godot/` dan `build/` sudah diabaikan lewat `.gitignore`; Godot akan membuat ulang cache import saat dibuka. Jangan commit `.godot/`.
- Untuk rilis ke Play Store, ganti keystore debug dengan keystore rilis.
