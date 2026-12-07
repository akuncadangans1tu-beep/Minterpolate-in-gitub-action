# ffmpeg-minterpolate-actions

Ubah video ke **FPS berapa pun** (60 / 120 / 144 / 240 / 29.97 / `30000/1001`) memakai filter
`minterpolate` dari ffmpeg, dijalankan di **GitHub Actions runner gratis (`ubuntu-latest`)** —
tanpa self-hosted runner, tanpa GPU.

## Cara pakai

1. Push file-file repo ini ke GitHub.
2. Siapkan video, pilih salah satu:
   - **URL langsung** (paling praktis): `https://domain.com/video.mp4`
   - **Commit ke `input/`**: upload via web GitHub (maks 25 MB/file; hard limit repo 100 MB/file).
     File lebih besar → pakai Git LFS atau URL.
3. Buka tab **Actions → "FFmpeg minterpolate → any FPS" → Run workflow**.
4. Isi `source` dan `fps`. **Untuk percobaan pertama set `duration = 10` dan `preset = fast`.**
5. Setelah selesai, download hasilnya di bagian **Artifacts** pada run tersebut.

## Input penting

| Input | Fungsi |
|---|---|
| `source` | URL direct link atau path repo (`input/video.mp4`) |
| `fps` | FPS target, bebas: integer, desimal, atau pecahan |
| `preset` | `fast` / `balanced` / `best` / `blend` / `dup` / `custom` |
| `scale` | Downscale sebelum interpolasi, mis. `1280:-2` (mempercepat drastis) |
| `start` / `duration` | Potong bagian yang diproses (detik). `0` = penuh |
| `crf` | Kualitas x264 (18 besar & tajam … 28 kecil) |
| `audio` | `copy` / `aac` / `none` |
| `container` | `mp4` (default, +faststart) atau `mkv` |
| `ffmpeg_build` | `apt` (repo Ubuntu) atau `static` (build terbaru BtbN) |
| `guard_minutes` | Batas menit ffmpeg. Kalau kena batas, hasil dipotong **tapi tetap valid** |

## Preset

| Preset | Argumen minterpolate | Catatan |
|---|---|---|
| `fast` | `mi_mode=mci:mc_mode=obmc:me_mode=bidir:me=epzs:vsbmc=0` | paling cepat, kualitas cukup |
| `balanced` | `...:mc_mode=aobmc:me=epzs:vsbmc=1:scd=fdiff` | default, recommended |
| `best` | `...:me=umh:vsbmc=1:scd=fdiff` | motion estimation lebih teliti, lambat |
| `blend` | `mi_mode=blend` | frame di-blend, ada ghosting, cepat |
| `dup` | `mi_mode=dup` | cuma duplikat frame (tes kecepatan pipeline) |
| `custom` | isi sendiri di `custom_minterpolate` | kontrol penuh |

## Batas & kenyataan (penting!)

- Runner hosted **CPU-only** (±4 vCPU / 16 GB RAM). `minterpolate` itu berat banget.
  Perkiraan kasar kecepatan proses: 480p ±10–25 fps, 720p ±4–10 fps, 1080p ±1.5–5 fps.
  Artinya video 1080p 1 menit bisa butuh ±10–30 menit. **Selalu tes dengan `duration=10`.**
- Hard limit 1 job = **6 jam**; workflow ini set `timeout-minutes: 350` + guard ffmpeg 300 menit.
- Repo **public**: menit Actions gratis unlimited (runner standar).
  Repo **private**: kuota Free ±2.000 menit/bulan — satu run 300 menit sudah 15% kuota.
- Artifact: kuota storage Free ±500 MB, retensi di sini 7 hari. File besar → naikkan `crf`,
  pakai `scale`, atau potong durasi.
- Interpolation hanya **menambah** frame kalau `fps` target > fps sumber.
- Hasil bisa artifacts aneh di scene cut / teks / objek bertumpuk — itu batas alami motion
  compensation, bukan bug workflow.

## Jalankan lokal

```bash
sudo apt-get update && sudo apt-get install -y ffmpeg
SOURCE=input/sample.mp4 TARGET_FPS=120 PRESET=fast DURATION=10 bash scripts/interpolate.sh
