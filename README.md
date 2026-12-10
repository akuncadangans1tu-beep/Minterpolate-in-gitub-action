# 🎬 ffmpeg-minterpolate-actions

Ubah video ke **FPS berapa pun** (`60`, `120`, `144`, `240`, `29.97`, `30000/1001`) dengan filter
**`minterpolate`** ffmpeg, dijalankan di **GitHub Actions `ubuntu-latest`** — tanpa self-hosted
runner, tanpa GPU.

**48 preset bernama + 31 modifier** yang bisa ditumpuk pakai `+` → kombinasi praktis tak terbatas.

---

## 🚀 Quick start

1. Push repo ini ke GitHub.
2. Siapkan video: **URL direct link**, atau upload ke `input/` (web GitHub maks 25 MB/file).
3. **Actions → "FFmpeg minterpolate → any FPS" → Run workflow**.
4. Run pertama yang aman: `fps=60`, `preset=fast`, `scale=854:-2`, `trim=10`.
5. Unduh hasil di bagian **Artifacts** (`interpolated-run<N>`).

> Mau lihat semua preset? Jalankan dengan `preset=list` — katalog lengkap muncul di log &
> ringkasan run, tanpa memproses video.

---

## 🎛️ Input (10 field)

| Input | Default | Format / contoh |
|---|---|---|
| `source` | `input/sample.mp4` | URL direct link atau path repo |
| `fps` | `60` | `60`, `120`, `29.97`, `30000/1001` |
| `preset` | `balanced` | nama preset, rantai `+`, atau `list` |
| `tune` | *(kosong)* | override mentah `me=esa:mb_size=8:search_param=64` |
| `scale` | *(kosong)* | `1280:-2`, `854:-2` |
| `trim` | `0` | `10` = 10s dari awal · `30:10` = mulai 30 selama 10s · `30:` = dari 30 ke akhir · `0` = penuh |
| `quality` | `21:veryfast` | `crf:preset_x264` → `18:fast`, `26:superfast` |
| `format` | `mp4:copy` | `container:audio` → `mp4:aac`, `mkv:copy`, `mp4:none` |
| `ffmpeg_build` | `apt` | `apt` (repo Ubuntu) / `static` (BtbN terbaru) |
| `guard_minutes` | `300` | batas menit ffmpeg; kena batas = terpotong tapi **file tetap valid** |

Prioritas: **baseline default ffmpeg → preset → modifier `+` → `tune`**.

---

## 🧩 Cara merangkai preset

```text
preset = <nama-preset> [+modifier] [+modifier] ...

balanced                          → bilat + aobmc + vsbmc + epzs
balanced+umh+mb8                  → versi lebih teliti, blok 8px
cctv+mb16+scd20                   → CCTV, blok besar, deteksi cut lebih longgar
bidir-umh+wide+noscd              → bidir umh radius 64, tanpa deteksi scene change
mci+bilat+aobmc+vsbmc+umh+mb8     → tulis dari nol, tanpa preset bernama
anime+denoise+sharpen             → anime + denoise sebelum + unsharp sesudah
```

### Modifier

| Modifier | Efek |
|---|---|
| `mci` / `dup` / `blend` | mode interpolasi |
| `bidir` / `bilat` | arah motion estimation |
| `obmc` / `aobmc` | motion compensation (aktif **hanya** di `bilat`) |
| `vsbmc` / `novsbmc` | variable-size block MC (aktif **hanya** di `bilat`) |
| `esa` `tss` `tdls` `ntss` `fss` `ds` `hexbs` `epzs` `umh` | algoritma pencarian gerak |
| `mb4` / `mb8` / `mb16` | ukuran blok (dibulatkan ffmpeg ke pangkat 2) |
| `narrow` / `wide` / `xwide` | radius pencarian 16 / 64 / 128 |
| `noscd` / `scd<N>` | deteksi scene change off / threshold N (0–100), mis. `scd6` |
| `denoise` / `denoise-strong` | `hqdn3d` **sebelum** interpolasi (footage noisy/CCTV) |
| `deband` | `deband` **sebelum** interpolasi |
| `sharpen` | `unsharp` ringan **sesudah** interpolasi |

---

## 📚 Katalog preset

### Tanpa motion estimation (ringan)

| Preset | Hasil |
|---|---|
| `dup` | frame diduplikat; gerakan tetap patah-patah. Untuk tes pipeline |
| `blend` | 2 frame dirata-rata; ghosting seperti motion blur |
| `timelapse` | alias `blend`, cocok timelapse |

### Keluarga `bidir` — 2 pencarian gerak per blok, bagus untuk gerakan kamera

| Preset | Spec |
|---|---|
| `bidir` / `bidir-epzs` | `mci+bidir+epzs` |
| `bidir-ds` | diamond search |
| `bidir-hexbs` | hexagon-based search |
| `bidir-tss` / `bidir-ntss` | three step / new three step |
| `bidir-fss` | four step search |
| `bidir-tdls` | 2D logarithmic search |
| `bidir-umh` | uneven multi-hexagon (tahan gerakan besar) |
| `bidir-esa` | exhaustive — **sangat lambat** |
| `bidir-wide` / `bidir-xwide` | `umh` + radius 64 / 128 |
| `bidir-mb8` / `bidir-mb4` | blok 8px / 4px |

### Keluarga `bilat` — 1 pencarian per blok, mendukung `aobmc` + `vsbmc`

| Preset | Spec |
|---|---|
| `bilat` | `mci+bilat+obmc+epzs+novsbmc` |
| `bilat-aobmc` | + adaptive OBMC (kurangi artefak blok) |
| `bilat-vsbmc` | + variable-size block (tepi objek) |
| **`bilat-full`** | `aobmc+vsbmc+epzs` — **rekomendasi** |
| `bilat-umh` | `bilat-full+umh` |
| `bilat-ds` `bilat-hexbs` `bilat-tss` `bilat-ntss` `bilat-fss` `bilat-tdls` | varian algoritma pencarian |
| `bilat-esa` | paling teliti, paling lambat |
| `bilat-mb8` / `bilat-mb4` | blok 8px / 4px |
| `bilat-wide` | radius 64 |
| `ffmpeg-default` | persis default ffmpeg, tanpa tweak |

### Alias ramah pemula

| Preset | Setara |
|---|---|
| `fast` | `bidir-epzs` |
| **`balanced`** | `bilat-full` *(default repo)* |
| `best` | `bilat-umh+mb8` |
| `insane` | `bilat-esa+mb8` (klip pendek saja!) |
| `smooth` | `bidir-umh` |

### Preset per jenis konten

| Preset | Rantai | Cocok untuk |
|---|---|---|
| `anime` | `bilat-umh+mb8+scd6` | anime/kartun: area flat, cut keras |
| `anime-fast` | `bilat-mb8+scd6` | anime, hemat waktu |
| `anime-sharp` | `anime+sharpen` | anime + unsharp ringan |
| `film` | `bilat-umh+scd8` | film 24 → 60 fps |
| `sports` | `bidir-wide+scd12` | olahraga, gerakan cepat |
| `action` | `bidir-wide+scd8` | banyak cut & gerakan |
| `camera` | `bidir-wide` | pan/tilt/dolly |
| `interview` | `bilat-full` | talking head, gerakan kecil |
| `gameplay` / `screen` | `bidir-mb8+scd4` | rekaman game / UI / teks |
| `cctv` | `bidir-umh+mb8+wide+scd15+denoise` | CCTV fps rendah (5–15) → 25/30 |
| `cctv-fast` | `bidir-mb8+scd15+denoise` | CCTV hemat waktu |
| `vhs` | `bilat-mb8+denoise+scd8` | sumber analog/noisy |
| `noisy` | `bidir-umh+denoise` | grain berat |
| `slowmo` | `bilat-umh+mb8` | bahan slow-motion (pakai fps tinggi) |

### Tambah preset sendiri

Edit `PRESET_TABLE` di `scripts/interpolate.sh`, tambah **satu baris**:

```text
my-preset|bilat-full+umh+mb8+scd7+denoise|Preset racikan sendiri
```

Langsung bisa dipakai di input `preset`, dan otomatis muncul di `preset=list`.

---

## ⚠️ Fakta penting soal minterpolate (dari source ffmpeg)

- `mc_mode=aobmc` dan `vsbmc=1` **hanya diterapkan saat `me_mode=bilat`**. Di `bidir` keduanya
  diabaikan. Resep populer `...mc_mode=aobmc:me_mode=bidir:vsbmc=1` sebagian placebo.
  Script ini **otomatis menghapus** opsi yang diabaikan + menulis peringatan di ringkasan.
- Default ffmpeg: `mi_mode=mci`, `me_mode=bilat`, `mc_mode=obmc`, `me=epzs`, `mb_size=16`,
  `search_param=32`, `vsbmc=0`, `scd=fdiff`, `scd_threshold=10`.
- `dup`/`blend` tidak pakai motion estimation → semua parameter ME diabaikan (script menghapusnya).
- Saat scene change terdeteksi, frame **diduplikat**, bukan diinterpolasi.
- `minterpolate` hanya mendukung format **8-bit**; sumber 10-bit otomatis diconvert.
- `mb_size` dibulatkan ke pangkat 2 → efektif hanya 4 / 8 / 16.
- Target FPS ≤ FPS sumber = tidak menambah frame, cuma drop.
- Jangan asumsikan `bilat` lebih lambat dari `bidir`: `bidir` = 2 pencarian/blok, `bilat` = 1
  pencarian + clustering + pembobotan per piksel. **Ukur**, jangan tebak.

### Cara membandingkan preset secara adil

Jalankan beberapa run dengan `source`, `trim` (mis. `30:10`), `scale`, dan `quality` **sama**,
hanya `preset` berbeda. Bandingkan kolom *"Waktu proses / ±fps"* dan artefak visualnya.

---

## ⏱️ Batas runner (jujur)

CPU-only, ±4 vCPU / 16 GB RAM. Perkiraan **kasar** (bukan benchmark), preset `balanced`,
tanpa downscale: 480p ±10–25 fps proses · 720p ±4–10 fps · 1080p ±1.5–5 fps · 4K ±0.3–1 fps.
Modifier `mb4`, `esa`, `xwide`, dan fps >120 bisa melipatgandakan waktu.

| Hal | Nilai |
|---|---|
| Hard limit 1 job | 360 menit (workflow set 350) |
| Guard ffmpeg default | 300 menit → hasil terpotong tapi valid |
| Menit repo **public** | gratis unlimited (runner standar) |
| Menit repo **private** (Free) | ±2.000 menit/bulan |
| Storage artifact (Free) | ±500 MB (retensi di sini 7 hari) |
| Disk runner | ±14 GB (dibebaskan di step ke-3) |

Hemat waktu: `trim=10` dulu → `scale=1280:-2` → `preset=fast` → `quality=24:superfast`.

---

## 💻 Jalankan lokal

```bash
sudo apt-get update && sudo apt-get install -y ffmpeg

# lihat katalog
PRESET=list bash scripts/interpolate.sh

# uji 10 detik, 120 fps, preset bertumpuk
SOURCE=input/sample.mp4 TARGET_FPS=120 PRESET=balanced+umh+mb8 TRIM=10 \
  bash scripts/interpolate.sh

# CCTV fps rendah → 30 fps
SOURCE="https://host/klip.mp4" TARGET_FPS=30 PRESET=cctv SCALE=854:-2 TRIM=20 \
  FORMAT=mp4:aac bash scripts/interpolate.sh
```

Env lokal: `SOURCE`, `TARGET_FPS`, `PRESET`, `TUNE`, `SCALE`, `TRIM`, `QUALITY`, `FORMAT`,
`GUARD_MINUTES`, `WORK_DIR`, `OUT_DIR`.
Var lama tetap didukung: `START`, `DURATION`, `CRF`, `ENCODER_PRESET`, `CONTAINER`, `AUDIO`.

---

## 🧯 Troubleshooting

| Gejala | Solusi |
|---|---|
| `Preset tidak dikenal` | jalankan `preset=list`; nama harus huruf kecil/angka/`-` |
| `Token/preset tidak dikenal` | modifier salah tulis; modifier dipisah `+`, bukan `:` |
| `tune harus key=value` | format `me=umh:mb_size=8` (`:` antar pasangan, `=` key-nilai) |
| Peringatan "aobmc & vsbmc tidak dipakai" | ganti ke `+bilat`, atau abaikan (script sudah menghapusnya) |
| Output MP4 bisu | `format=mp4:aac` atau `mkv:copy` |
| `Invalid data found` | yang terunduh halaman HTML, bukan video → pakai direct link |
| Job timeout / terpotong | perkecil `trim`, pakai `scale`, `preset=fast`, hindari `esa`/`mb4` |
| Artifact kebesaran | naikkan crf (`quality=26:superfast`), pakai `scale` |
| Video tak lebih halus | `fps` target harus di atas fps sumber |
| Objek melar / ghosting | batas alami motion compensation; coba `+umh`, `+mb8`, atau `+scd6` |
| Morph aneh antar-cut | turunkan threshold: `+scd4` |
| `No space left on device` | `scale` + `trim`, atau sumber resolusi lebih kecil |
| Tombol Run workflow tak ada | workflow harus ada di branch default |

---

## 📄 Lisensi

Kode: **MIT**. Video yang diproses tetap milik pemiliknya — pastikan kamu punya hak untuk
memproses dan mendistribusikannya. Actions ditujukan untuk pengembangan repo, bukan
transcoding massal gratis.
