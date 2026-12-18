# Moto Time Attack GP

Game balap motor 2D top-down, mode TIME ATTACK saja. Dibuat dengan Godot 4 dan GDScript.

## Isi
- 3 sirkuit: Valencia, Mandalika, Portimao (3 lap, sektor S1/S2/S3)
- 4 motor: MD-25 (merah), YM-25 (biru), KT-25 (orange), AP-25 (hitam)
- Ghost rider (on/off), Best Lap, Last Lap, Total Time, Lap invalid jika keluar trek
- Leaderboard lokal Top 10 per sirkuit
- Kontrol: tilt (HP) atau WASD/panah (PC), tombol GAS dan BRAKE di layar

## Struktur
- scenes/ : menu.tscn, valencia.tscn, mandalika.tscn, portimao.tscn
- scripts/ : global.gd, menu.gd, track.gd, bike.gd
- assets/ : kosong (pakai grafis procedural)
- .github/workflows/ : build-apk.yml

## Download APK
1. Push ke branch main.
2. Buka tab Actions di GitHub, pilih run terakhir "Build APK".
3. Di bagian bawah, unduh artifact "moto-time-attack-gp-apk".

## Catatan
- Koordinat sirkuit adalah pendekatan, bukan denah resmi. Ganti titik di `TRACKS` pada track.gd dengan data asli.
- Jalankan sekali di editor Godot 4.3 lalu commit ulang `export_presets.cfg` dan folder `.godot/imports` bila perlu.
- Untuk rilis ke Play Store, ganti keystore debug dengan keystore rilis.
