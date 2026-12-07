# 🎬 ffmpeg-minterpolate-actions

Ubah video ke **FPS berapa pun** — `60`, `120`, `144`, `240`, `29.97`, sampai pecahan seperti
`30000/1001` — memakai filter **`minterpolate`** dari ffmpeg, dijalankan di **GitHub Actions
runner gratis (`ubuntu-latest`)**. Tanpa self-hosted runner, tanpa GPU, tanpa install apa pun
di komputer kamu.

> Motion interpolation = ffmpeg "mengarang" frame baru di antara frame asli berdasarkan
> analisis gerakan (motion estimation), bukan sekadar menduplikasi frame.

---

## ✨ Fitur

- 🎯 **FPS bebas**: integer, desimal, atau pecahan (`30000/1001` = 29.97).
- 🎚️ **6 preset kualitas**: `fast`, `balanced`, `best`, `blend`, `dup`, `custom`.
- 🌐 Input dari **URL direct link** atau **file di repo** (`input/video.mp4`, support Git LFS).
- ✂️ **Potong durasi** (`start` + `duration`) biar bisa uji coba 10 detik dulu.
- 📉 Opsional **downscale sebelum interpolasi** (`scale=1280:-2`) — penghemat waktu terbesar.
- 🛡️ **Guard waktu**: kalau batas menit tercapai, ffmpeg di-`SIGINT` (bukan dibunuh), jadi
  file hasil **terpotong tapi tetap valid dan bisa diputar**.
- 📦 Output **MP4 (+faststart)** atau **MKV**, audio `copy` / `aac` / `none`.
- 📊 **Ringkasan otomatis** di halaman run (FPS in/out, durasi, ukuran, kecepatan proses).
- 🔒 Semua input dikirim lewat `env`, bukan interpolasi langsung ke `run:` → aman dari
  script injection.

---

## 🔄 Alur kerja

```text
workflow_dispatch (isi form)
        │
        ├─ 1. checkout repo (lfs: true)
        ├─ 2. install ffmpeg di Ubuntu  ← apt-get ATAU static build BtbN
        ├─ 3. bebaskan disk + cek nproc / RAM / storage
        ├─ 4. scripts/interpolate.sh
        │       ├─ download / ambil file sumber
        │       ├─ ffprobe: fps, resolusi, durasi sumber
        │       ├─ ffmpeg -vf "minterpolate=fps=<TARGET>:..." → work/*.mkv
        │       └─ remux -c copy → output/*.mp4 (+faststart)
        ├─ 5. tulis ringkasan ke $GITHUB_STEP_SUMMARY
        └─ 6. upload-artifact@v4 (output/ + ffmpeg.log, retensi 7 hari)
```

---

## 📁 Struktur repo

```text
.
├── .github/
│   └── workflows/
│       └── interpolate.yml     # workflow utama (form input + install ffmpeg)
├── scripts/
│   └── interpolate.sh          # logika validasi, probe, ffmpeg, remux, ringkasan
├── input/
│   └── .gitkeep                # taruh video kecil di sini (opsional)
├── .gitignore                  # abaikan work/ dan output/
└── README.md
```

Folder `work/` (file antara) dan `output/` (hasil final) dibuat otomatis saat run.

---

## 🚀 Quick start

1. **Push** semua file repo ini ke GitHub.
2. Siapkan video — pilih salah satu:
   - **URL direct link** (paling praktis): `https://domain-kamu.com/video.mp4`
   - **Upload ke `input/`** via web GitHub: `Add file → Upload files`
     (maks **25 MB/file** via web; hard limit repo **100 MB/file**; lebih besar → Git LFS / URL).
3. Buka tab **Actions** → pilih workflow **"FFmpeg minterpolate → any FPS"** → **Run workflow**.
4. Isi form. **Untuk run pertama, pakai setting aman ini:**

   | Input | Nilai |
   |---|---|
   | `source` | URL video kamu, atau `input/sample.mp4` |
   | `fps` | `60` |
   | `preset` | `fast` |
   | `scale` | `854:-2` |
   | `duration` | `10` |
   | sisanya | biarkan default |

5. Tunggu selesai (±1–5 menit untuk setting di atas), lalu unduh hasilnya di bagian
   **Artifacts** pada halaman run tersebut (`interpolated-run<N>`).
6. Kalau hasil sudah oke, naikkan kualitas: `preset=balanced`, kosongkan `scale`,
   set `duration=0` (proses penuh).

> ⚠️ Jangan langsung proses video 1080p durasi panjang dengan `preset=best`.
> `minterpolate` itu **berat banget** di CPU. Lihat [Batas & estimasi](#-batas--estimasi-jujur).

---

## 🎛️ Semua input workflow

| Input | Wajib | Default | Pilihan / Format | Keterangan |
|---|:--:|---|---|---|
| `source` | ✅ | `input/sample.mp4` | URL `http(s)` atau path repo | Sumber video. URL harus **direct link** |
| `fps` | ✅ | `60` | `60`, `120`, `29.97`, `30000/1001` | FPS target. Bebas, tapi harus > 0 |
| `preset` | — | `balanced` | `fast` `balanced` `best` `blend` `dup` `custom` | Kualitas motion interpolation |
| `custom_minterpolate` | — | *(kosong)* | mis. `mi_mode=mci:me=umh:vsbmc=1` | Dipakai hanya jika `preset=custom`. **Tanpa** `fps=` |
| `scale` | — | *(kosong = asli)* | `1280:-2`, `854:-2`, `1920:1080` | Downscale **sebelum** interpolasi. `-2` = otomatis, genap |
| `start` | — | `0` | detik | Mulai dari detik ke- (fast seek) |
| `duration` | — | `0` (= penuh) | detik | Lama bagian yang diproses. **Uji coba: `10`** |
| `crf` | — | `21` | `0`–`51` | Kualitas x264. 18 = tajam/besar, 28 = kecil |
| `encoder_preset` | — | `veryfast` | `ultrafast` `superfast` `veryfast` `faster` `fast` `medium` | Kecepatan encode x264 |
| `audio` | — | `copy` | `copy` `aac` `none` | `copy` paling cepat; MP4 kadang butuh `aac` |
| `container` | — | `mp4` | `mp4` `mkv` | `mp4` dapat `+faststart`; `mkv` paling toleran codec |
| `ffmpeg_build` | — | `apt` | `apt` `static` | `apt` = repo Ubuntu (cepat install); `static` = build terbaru BtbN |
| `guard_minutes` | — | `300` | menit (`0` = tanpa batas) | Batas waktu ffmpeg. Kena batas → hasil terpotong **tapi valid** |

---

## 🎚️ Preset & parameter minterpolate

| Preset | Argumen yang dipakai | Karakter |
|---|---|---|
| `fast` | `mi_mode=mci:mc_mode=obmc:me_mode=bidir:me=epzs:vsbmc=0` | tercepat, kualitas cukup untuk most footage |
| `balanced` | `mi_mode=mci:mc_mode=aobmc:me_mode=bidir:me=epzs:vsbmc=1:scd=fdiff:scd_threshold=10` | **default**, sweet spot |
| `best` | `mi_mode=mci:mc_mode=aobmc:me_mode=bidir:me=umh:vsbmc=1:scd=fdiff:scd_threshold=10` | motion estimation lebih teliti, jauh lebih lambat |
| `blend` | `mi_mode=blend` | frame di-blend → ada ghosting, tapi cepat |
| `dup` | `mi_mode=dup` | cuma duplikat frame (buat tes kecepatan pipeline) |
| `custom` | isi sendiri di `custom_minterpolate` | kontrol penuh |

### Arti parameternya

| Parameter | Nilai | Efek |
|---|---|---|
| `mi_mode` | `dup` / `blend` / `mci` | `mci` = motion compensated interpolation (yang bikin halus) |
| `mc_mode` | `obmc` / `aobmc` | `aobmc` = adaptive overlapped block MC, lebih sedikit artefak blok |
| `me_mode` | `bidir` / `bilat` | `bidir` = estimasi dua arah (umumnya lebih bagus) |
| `me` | `epzs`, `umh`, `hexbs`, `ds`, `fss`, `tss`, `esa`, … | algoritma pencarian gerak. `epzs` cepat, `umh` bagus, `esa` sangat lambat |
| `vsbmc` | `0` / `1` | variable-size block MC → tepi objek lebih rapi (butuh `bidir`) |
| `scd` | `none` / `fdiff` | deteksi scene change; `fdiff` mencegah interpolasi nyebrang cut |
| `scd_threshold` | `0`–`100` (default `10`) | sensitivitas deteksi scene change |
| `mb_size` | `4`,`8`,`16` (default `16`) | ukuran blok motion; kecil = detail tapi lambat |
| `search_param` | default `32` | radius pencarian gerak; besar = lambat |

Contoh `custom` yang agresif tapi masih masuk akal:

```text
mi_mode=mci:mc_mode=aobmc:me_mode=bidir:me=umh:mb_size=8:search_param=32:vsbmc=1:scd=fdiff:scd_threshold=8
```

---

## 🍳 Resep siap pakai

| Tujuan | source | fps | preset | scale | duration | crf | container |
|---|---|---|---|---|---|---|---|
| Uji coba cepat | apa saja | `60` | `fast` | `854:-2` | `10` | `23` | `mp4` |
| 1080p → 60 fps (realistis) | URL | `60` | `balanced` | *(kosong)* | `0` | `21` | `mp4` |
| Anime / kartun 24 → 60 | URL | `60` | `best` | `1280:-2` | `0` | `20` | `mkv` |
| Footage 29.97 → 59.94 (rasio NTSC benar) | URL | `60000/1001` | `balanced` | *(kosong)* | `0` | `21` | `mp4` |
| Klip panjang, hemat kuota | URL | `60` | `fast` | `1280:-2` | `60` | `26` | `mp4` |
| Cek pipeline tanpa interpolasi | URL | `120` | `dup` | `854:-2` | `10` | `23` | `mp4` |
| Slow-motion (lihat catatan) | URL | `240` | `balanced` | `1280:-2` | `10` | `18` | `mkv` |

**Catatan slow-motion:** workflow ini menghasilkan video **berdurasi sama** dengan sumber,
hanya lebih halus. Untuk slow-mo nyata, hasilnya perlu diperlambat lagi, misal lokal:

```bash
ffmpeg -i output/hasil_240fps.mkv -vf "setpts=4*PTS" -an -c:v libx264 -crf 18 slowmo.mp4
```

---

## 📥 Cara memasukkan video

| Cara | Batas | Catatan |
|---|---|---|
| URL direct link | tergantung host | paling direkomendasikan. Harus link file langsung |
| Upload web ke `input/` | 25 MB/file | paling gampang untuk klip pendek |
| `git push` file ke `input/` | 100 MB/file (warning >50 MB) | jangan commit video besar berulang-ulang |
| Git LFS | kuota LFS Free terbatas | workflow sudah set `lfs: true` |
| Release asset repo lain | — | ambil URL asset-nya, tempel di `source` |

❌ **Tidak didukung:** halaman Google Drive, Dropbox preview, YouTube, atau link yang butuh
login/redirect HTML. Kalau `curl` menghasilkan file HTML, ffmpeg akan gagal probe.

---

## 📤 Mengambil hasil

- Hasil ada di **Artifacts** pada halaman run: `interpolated-run<N>` (berisi video + `ffmpeg.log`).
- Retensi di-set **7 hari** (`retention-days: 7`) supaya tidak memakan kuota storage.
- Artifact diunduh sebagai **.zip** — ekstrak dulu.
- `compression-level: 0` dipakai karena video sudah terkompresi (upload lebih cepat).
- Ringkasan (fps in/out, durasi, ukuran, kecepatan proses, status terpotong) muncul di
  bagian atas halaman run.

---

## ⏱️ Batas & estimasi (jujur)

**Runner hosted itu CPU-only**, tidak ada GPU/QuickSync. `minterpolate` termasuk filter
ffmpeg paling berat.

Perkiraan **kasar** kecepatan proses di `ubuntu-latest` (±4 vCPU / 16 GB RAM), preset
`balanced`, tanpa downscale — ini estimasi, bukan hasil benchmark:

| Resolusi sumber | Kecepatan proses | Video 30 detik jadi |
|---|---|---|
| 480p | ±10–25 fps | ±1–3 menit |
| 720p | ±4–10 fps | ±3–8 menit |
| 1080p | ±1.5–5 fps | ±6–20 menit |
| 4K | ±0.3–1 fps | bisa >1 jam |

Batas platform yang perlu diingat:

| Hal | Nilai |
|---|---|
| Hard limit 1 job | **360 menit (6 jam)** |
| `timeout-minutes` workflow ini | `350` |
| Guard ffmpeg default | `300` menit (hasil terpotong tapi tetap valid) |
| Menit Actions repo **public** | gratis, unlimited (runner standar) |
| Menit Actions repo **private** (Free) | ±**2.000 menit/bulan** → 1 run 300 menit = 15% kuota |
| Storage artifact (Free) | ±**500 MB** |
| Disk runner | ±14 GB SSD (sudah dibebaskan di step ke-3) |

Tips biar tidak timeout / tidak jebol kuota:

1. Selalu mulai dengan `duration=10`.
2. `scale=1280:-2` atau `854:-2` mempercepat **berkali-kali lipat**.
3. `preset=fast` dulu; naik ke `balanced`/`best` hanya kalau perlu.
4. `encoder_preset=veryfast` atau `superfast` (jangan `medium` di runner).
5. Naikkan `crf` (24–28) kalau artifact kebesaran.
6. Proses per bagian pakai `start` + `duration`, lalu gabung lokal dengan `concat`.

---

## 💻 Jalankan lokal

Script-nya tidak bergantung ke GitHub Actions, jadi bisa dipakai di laptop/PC:

```bash
# Ubuntu / Debian / WSL
sudo apt-get update && sudo apt-get install -y ffmpeg

# uji coba 10 detik ke 120 fps
SOURCE=input/sample.mp4 TARGET_FPS=120 PRESET=fast DURATION=10 bash scripts/interpolate.sh
```

```bash
# contoh lain: URL → 59.94 fps, downscale 720p, audio AAC
SOURCE="https://domain-kamu.com/klip.mp4" \
TARGET_FPS=60000/1001 \
PRESET=balanced \
SCALE=1280:-2 \
AUDIO=aac \
CONTAINER=mp4 \
bash scripts/interpolate.sh
```

### Pemetaan input workflow ↔ env lokal

| Input workflow | Env var lokal |
|---|---|
| `source` | `SOURCE` |
| `fps` | `TARGET_FPS` |
| `preset` | `PRESET` |
| `custom_minterpolate` | `CUSTOM_MINTERPOLATE` |
| `scale` | `SCALE` |
| `start` | `START` |
| `duration` | `DURATION` |
| `crf` | `CRF` |
| `encoder_preset` | `ENCODER_PRESET` |
| `audio` | `AUDIO` |
| `container` | `CONTAINER` |
| `guard_minutes` | `GUARD_MINUTES` |
| — | `WORK_DIR` (default `work`), `OUT_DIR` (default `output`) |

`ffmpeg_build` tidak berlaku lokal — script cuma butuh `ffmpeg` + `ffprobe` sudah ada di PATH.

---

## 🔬 Penjelasan teknis (kenapa dibikin begini)

**1. Perintah intinya**

```bash
ffmpeg -nostdin -hide_banner -y -loglevel warning -stats -stats_period 60 \
  -i input.mp4 -map 0:v:0 -map "0:a?" \
  -vf "minterpolate=fps=60:mi_mode=mci:mc_mode=aobmc:me_mode=bidir:me=epzs:vsbmc=1:scd=fdiff:scd_threshold=10" \
  -c:v libx264 -preset veryfast -crf 21 -pix_fmt yuv420p \
  -c:a copy -fps_mode cfr -max_muxing_queue_size 1024 \
  work/hasil.mkv
```

**2. `minterpolate` sendiri yang menentukan FPS output**, karena itu **tidak ada `-r`**.
Menambahkan `-r` di output justru bisa menduplikasi/drop frame lagi dan merusak hasil
interpolasi. `-fps_mode cfr` hanya memastikan timestamps keluar konstan.

**3. Encode ke MKV dulu, baru remux ke MP4.**
MP4 butuh atom `moov` yang ditulis di akhir; kalau proses mati di tengah, MP4 bisa rusak
total. MKV jauh lebih tahan. Jadi: encode → `work/*.mkv`, lalu
`ffmpeg -c copy -movflags +faststart output/*.mp4` (tanpa re-encode video, cepat).

**4. Guard pakai `timeout -s INT`, bukan `KILL`.**
ffmpeg menangani `SIGINT` dengan menyelesaikan frame lalu menulis trailer → hasil
**terpotong tapi tetap bisa diputar**. Exit code `124`/`130` dianggap "sebagian", bukan gagal.

**5. Fallback `-fps_mode` → `-vsync`.**
ffmpeg ≥ 5 pakai `-fps_mode`; versi lama (mis. Ubuntu 22.04 / ffmpeg 4.4) pakai `-vsync`.
Script mendeteksi otomatis lewat `ffmpeg -h full`.

**6. Input lewat `env`, bukan `${{ }}` di dalam `run:`.**
Mencegah script injection kalau `source`/`fps` diisi string aneh.

**7. Nama artifact tidak memakai nilai `fps`.**
Karakter `/` (mis. `30000/1001`) dilarang di nama artifact, jadi namanya
`interpolated-run<N>`.

**8. Audio.** `-map "0:a?"` artinya "ambil audio kalau ada" (tidak error kalau video bisu).
Kalau codec audio tidak bisa masuk MP4 (mis. Opus/Vorbis), remux otomatis fallback ke AAC.

**9. `scale` ditaruh sebelum `minterpolate`.**
Motion estimation di resolusi lebih kecil = jauh lebih ringan. Kalau mau kualitas maksimal,
kosongkan `scale`.

---

## 🧯 Troubleshooting

| Gejala | Penyebab | Solusi |
|---|---|---|
| `ffmpeg: command not found` | step install dilewati | pastikan step **Install ffmpeg (Ubuntu)** ada dan sukses |
| `No such filter: 'minterpolate'` | build ffmpeg minimalis | pakai `ffmpeg_build=apt` (Ubuntu) atau `static` |
| `Unrecognized option 'fps_mode'` | ffmpeg versi lama | script auto-fallback ke `-vsync`; atau pilih `ffmpeg_build=static` |
| Output MP4 tanpa suara | codec audio tidak didukung MP4 | set `audio=aac`, atau `container=mkv` |
| `Invalid data found when processing input` | yang ter-download halaman HTML, bukan video | pakai **direct link** yang benar |
| Job kena timeout / hasil terpotong | video terlalu panjang/berat | `duration` lebih kecil, `scale=854:-2`, `preset=fast` |
| Artifact gagal upload / kuota penuh | file >±400 MB | naikkan `crf` (26–28), pakai `scale`, atau `container=mkv` + potong |
| FPS output ≠ yang diminta | nilai pecahan dibulatkan player | cek ringkasan; pakai pecahan tepat (`60000/1001`) |
| Video tidak jadi lebih halus | `fps` target ≤ fps sumber | naikkan `fps` di atas fps sumber |
| Artefak "melar"/ghosting di objek cepat | batas alami motion compensation | coba `preset=best`, atau `me=umh:mb_size=8`; hindari footage banyak cut |
| Interpolasi nyeberang scene cut | deteksi scene change kurang sensitif | `custom` dengan `scd=fdiff:scd_threshold=5` |
| `No space left on device` | video sumber/hasil terlalu besar | pakai `scale`, potong `duration`, atau sumber resolusi lebih kecil |
| FPS sumber terbaca `0` | sumber VFR / metadata rusak | coba `ffmpeg_build=static`, atau remux dulu sumbernya |
| Tidak ada tombol **Run workflow** | workflow belum ada di default branch | merge/push `interpolate.yml` ke branch default (`main`) |
| Run tidak muncul di Actions | Actions dimatikan | Settings → Actions → General → allow actions |

---

## ❓ FAQ

**Perlu self-hosted runner?** Tidak. Semua jalan di `ubuntu-latest` milik GitHub.

**Bisa FPS berapa pun benar-benar?** Ya, selama > 0 dan formatnya valid. Tapi makin tinggi
FPS = makin banyak frame yang harus di-encode = makin lama & makin besar.

**Apakah hasil setara RIFE / DAIN / optical-flow AI?** Tidak. `minterpolate` itu motion
compensation klasik (block-based), bukan AI. Untuk footage AI-butuh-kualitas, hasilnya kalah
— tapi `minterpolate` jalan di CPU gratis, tanpa model, tanpa GPU.

**Kenapa tidak pakai GPU / NVENC?** Runner hosted standar tidak punya GPU.

**Audio ikut berubah pitch/kecepatan?** Tidak. Durasi total tetap sama, audio tidak diproses
kalau `audio=copy`.

**Bisa proses banyak video sekaligus?** Bisa, tapi hati-hati kuota menit. Lihat kustomisasi
di bawah.

**Boleh dipakai untuk transcoding massal / storage gratis?** Jangan. Actions ditujukan untuk
keperluan pengembangan repo; pemakaian berlebihan bisa kena pembatasan dari GitHub. Hormati
juga hak cipta video yang kamu proses.

---

## 🔧 Kustomisasi lanjutan

**A. Otomatis jalan tiap ada video baru di `input/`** — uncomment di `interpolate.yml`:

```yaml
  push:
    paths:
      - "input/**.mp4"
      - "input/**.mkv"
      - "input/**.mov"
```

Saat trigger `push`, semua input pakai nilai default (`inputs` kosong → fallback `||`).

**B. Batasi job lebih ketat** (hemat kuota repo private):

```yaml
    timeout-minutes: 60
```

lalu isi `guard_minutes=50` saat run.

**C. Simpan hasil ke Release** (untuk file besar / permanen) — tambah step setelah upload:

```yaml
      - name: Publish ke Release
        if: success()
        uses: softprops/action-gh-release@v2
        with:
          tag_name: hasil-${{ github.run_number }}
          files: output/*
        env:
          GITHUB_TOKEN: ${{ secrets.GITHUB_TOKEN }}
```

Perlu `permissions: contents: write` di workflow.

**D. Beberapa FPS sekaligus (matrix)** — ganti job jadi:

```yaml
    strategy:
      fail-fast: false
      matrix:
        fps: [60, 120]
    env:
      TARGET_FPS: ${{ matrix.fps }}
```

dan hapus/abaikan input `fps`. Ingat: tiap matrix = job terpisah = menit terpisah.

---

## 📄 Lisensi

Kode di repo ini: **MIT** (silakan pakai/ubah).
Video yang kamu proses tetap milik pemiliknya masing-masing — pastikan kamu punya hak untuk
memproses dan mendistribusikannya.
