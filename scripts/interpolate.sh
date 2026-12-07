#!/usr/bin/env bash
# =====================================================================
#  scripts/interpolate.sh
#  Ubah video ke FPS BERAPA PUN memakai filter ffmpeg `minterpolate`.
#  Dirancang untuk GitHub Actions ubuntu-latest (CPU-only), tapi bisa
#  dijalankan lokal juga.
#
#  Contoh lokal:
#    SOURCE=input/sample.mp4 TARGET_FPS=120 PRESET=fast DURATION=10 \
#      bash scripts/interpolate.sh
# =====================================================================
set -Eeuo pipefail

log()  { printf '\033[1;36m==> %s\033[0m\n' "$*"; }
warn() { printf '\033[1;33m[WARNING] %s\033[0m\n' "$*" >&2; }
die()  { printf '\033[1;31m[ERROR] %s\033[0m\n' "$*" >&2; exit 1; }

command -v ffmpeg  >/dev/null 2>&1 || die "ffmpeg tidak ditemukan. Install dulu: sudo apt-get install -y ffmpeg"
command -v ffprobe >/dev/null 2>&1 || die "ffprobe tidak ditemukan."

# ------------------------- Parameter (env) ---------------------------
SOURCE="${SOURCE:-input/sample.mp4}"
TARGET_FPS="${TARGET_FPS:-60}"
PRESET="${PRESET:-balanced}"
CUSTOM_MINTERPOLATE="${CUSTOM_MINTERPOLATE:-}"
SCALE="${SCALE:-}"
START="${START:-0}"
DURATION="${DURATION:-0}"
CRF="${CRF:-21}"
ENCODER_PRESET="${ENCODER_PRESET:-veryfast}"
AUDIO="${AUDIO:-copy}"
CONTAINER="${CONTAINER:-mp4}"
GUARD_MINUTES="${GUARD_MINUTES:-300}"
WORK_DIR="${WORK_DIR:-work}"
OUT_DIR="${OUT_DIR:-output}"

mkdir -p "$WORK_DIR" "$OUT_DIR"

# --------------------------- Validasi --------------------------------
is_num() { [[ "$1" =~ ^[0-9]+([.][0-9]+)?$ ]]; }

[[ "$TARGET_FPS" =~ ^[0-9]+([.][0-9]+)?(/[0-9]+([.][0-9]+)?)?$ ]] \
  || die "FPS tidak valid: '$TARGET_FPS'. Contoh yang benar: 60, 120, 29.97, 30000/1001"
FPS_DEC="$(awk "BEGIN{printf \"%.6f\", ($TARGET_FPS)}")"
awk "BEGIN{exit !($FPS_DEC > 0)}" || die "FPS harus lebih besar dari 0."

is_num "$START"    || die "start harus angka (detik)."
is_num "$DURATION" || die "duration harus angka (detik)."
is_num "$CRF"      || die "crf harus angka."
[[ "$GUARD_MINUTES" =~ ^[0-9]+$ ]] || die "guard_minutes harus bilangan bulat."
[[ "$CONTAINER" == "mp4" || "$CONTAINER" == "mkv" ]] || die "container harus mp4 atau mkv."
[[ "$AUDIO" == "copy" || "$AUDIO" == "aac" || "$AUDIO" == "none" ]] || die "audio harus copy/aac/none."

# --------------------- Preset minterpolate ---------------------------
case "$PRESET" in
  fast)     MI="mi_mode=mci:mc_mode=obmc:me_mode=bidir:me=epzs:vsbmc=0" ;;
  balanced) MI="mi_mode=mci:mc_mode=aobmc:me_mode=bidir:me=epzs:vsbmc=1:scd=fdiff:scd_threshold=10" ;;
  best)     MI="mi_mode=mci:mc_mode=aobmc:me_mode=bidir:me=umh:vsbmc=1:scd=fdiff:scd_threshold=10" ;;
  blend)    MI="mi_mode=blend" ;;   # cepat, hasil ghosting (bukan motion comp)
  dup)      MI="mi_mode=dup" ;;     # cuma duplikat frame, buat tes kecepatan
  custom)
    [ -n "$CUSTOM_MINTERPOLATE" ] || die "preset=custom tapi custom_minterpolate kosong."
    MI="$CUSTOM_MINTERPOLATE" ;;
  *) die "Preset tidak dikenal: '$PRESET'" ;;
esac

# ------------------------- Ambil sumber ------------------------------
log "Sumber: $SOURCE"
if [[ "$SOURCE" =~ ^https?:// ]]; then
  FNAME="$(basename "${SOURCE%%\?*}")"
  [ -n "$FNAME" ] || FNAME="source.mp4"
  INPUT="$WORK_DIR/$FNAME"
  log "Download ke $INPUT"
  curl -fL --retry 3 --retry-delay 5 --connect-timeout 30 -o "$INPUT" "$SOURCE" \
    || die "Gagal download. Pastikan URL DIRECT link (bukan halaman Google Drive/YouTube)."
else
  INPUT="$SOURCE"
fi
[ -s "$INPUT" ] || die "File input tidak ada / kosong: $INPUT"

# --------------------------- Probe input -----------------------------
probe_v() { ffprobe -v error -select_streams v:0 -show_entries "stream=$1" \
            -of default=nw=1:nk=1 "$INPUT" 2>/dev/null | head -n1; }
rate_to_dec() { awk -F/ '{ if (NF==2 && $2+0>0) printf "%.6f", $1/$2;
                           else if (NF==1) printf "%.6f", $1; else print "0" }' <<< "${1:-0}"; }

SRC_FPS="$(rate_to_dec "$(probe_v avg_frame_rate)")"
if awk "BEGIN{exit !($SRC_FPS <= 0)}"; then SRC_FPS="$(rate_to_dec "$(probe_v r_frame_rate)")"; fi
SRC_W="$(probe_v width)"; SRC_H="$(probe_v height)"
SRC_DUR="$(ffprobe -v error -show_entries format=duration -of default=nw=1:nk=1 "$INPUT" | head -n1)"
is_num "${SRC_DUR:-x}" || SRC_DUR="0"

log "Input: ${SRC_W}x${SRC_H} @ ${SRC_FPS} fps, durasi ${SRC_DUR}s"
log "Target: ${FPS_DEC} fps | preset=${PRESET} | scale=${SCALE:-asli} | crf=${CRF}"

if awk "BEGIN{exit !($SRC_FPS > 0 && $FPS_DEC <= $SRC_FPS)}"; then
  warn "Target FPS <= FPS sumber: minterpolate TIDAK menambah frame baru (cuma buang frame)."
fi
if awk "BEGIN{exit !($SRC_FPS <= 0)}"; then
  warn "FPS sumber tidak terbaca (mungkin VFR). Kalau hasil aneh, coba preset custom + filter fps di depan."
fi
if awk "BEGIN{exit !($FPS_DEC > 240)}"; then
  warn "FPS > 240: waktu proses & ukuran file naik drastis. Pertimbangkan scale/duration."
fi

# ------------------------ Filter chain -------------------------------
VF=""
[ -n "$SCALE" ] && VF="scale=${SCALE}:flags=bicubic,"
VF="${VF}minterpolate=fps=${TARGET_FPS}:${MI}"
log "Filter: -vf \"$VF\""

# ffmpeg >= 5 pakai -fps_mode, versi lama pakai -vsync
if ffmpeg -hide_banner -h full 2>/dev/null | grep -q -- '-fps_mode'; then
  FPS_FLAG=(-fps_mode cfr)
else
  FPS_FLAG=(-vsync cfr)
fi

# --------------------- Nama file & path ------------------------------
BASE="$(basename "$INPUT")"; BASE="${BASE%.*}"
FPS_TAG="$(printf '%s' "$TARGET_FPS" | tr '/.' '__')"
STAGE="$WORK_DIR/${BASE}_${FPS_TAG}fps.mkv"     # MKV dulu: tahan kalau proses dipotong
FINAL="$OUT_DIR/${BASE}_${FPS_TAG}fps.${CONTAINER}"
LOGFILE="$OUT_DIR/ffmpeg.log"

# ------------------------ Susun perintah -----------------------------
FF=(ffmpeg -nostdin -hide_banner -y -loglevel warning -stats -stats_period 60)
awk "BEGIN{exit !($START > 0)}"    && FF+=(-ss "$START")
awk "BEGIN{exit !($DURATION > 0)}" && FF+=(-t "$DURATION")
FF+=(-i "$INPUT" -map 0:v:0)
[ "$AUDIO" != "none" ] && FF+=(-map "0:a?")
FF+=(-vf "$VF" -c:v libx264 -preset "$ENCODER_PRESET" -crf "$CRF" -pix_fmt yuv420p)
case "$AUDIO" in
  copy) FF+=(-c:a copy) ;;
  aac)  FF+=(-c:a aac -b:a 192k) ;;
  none) FF+=(-an) ;;
esac
FF+=("${FPS_FLAG[@]}" -max_muxing_queue_size 1024)

RUNNER=()
if [ "$GUARD_MINUTES" -gt 0 ]; then
  # SIGINT (bukan KILL) supaya ffmpeg sempat menulis trailer → file tetap bisa diputar
  RUNNER=(timeout -k 30s -s INT "${GUARD_MINUTES}m")
  log "Guard waktu: ${GUARD_MINUTES} menit"
fi

log "Perintah: ${FF[*]} \"$STAGE\""
START_TS=$(date +%s)
set +e
"${RUNNER[@]}" "${FF[@]}" "$STAGE" 2>&1 | tr '\r' '\n' | tee "$LOGFILE"
RC=${PIPESTATUS[0]}
set -e
ELAPSED=$(( $(date +%s) - START_TS ))

TRUNCATED="tidak"
case "$RC" in
  0) log "Encode selesai dalam ${ELAPSED}s" ;;
  124|130)
    TRUNCATED="ya"
    warn "Guard waktu tercapai (exit $RC). Hasil DIPOTONG, tapi file tetap valid." ;;
  *) tail -n 40 "$LOGFILE" >&2; die "ffmpeg gagal (exit $RC). Lihat log di atas / artifact ffmpeg.log" ;;
esac

[ -s "$STAGE" ] || die "Tidak ada file hasil yang terbentuk."

# ---------------------- Remux ke container final ---------------------
if [ "$CONTAINER" = "mkv" ]; then
  mv -f "$STAGE" "$FINAL"
else
  log "Remux MKV → MP4 (+faststart, tanpa re-encode video)"
  if ! ffmpeg -nostdin -hide_banner -y -loglevel error -i "$STAGE" \
        -map 0:v:0 -map "0:a?" -c copy -movflags +faststart "$FINAL"; then
    warn "Audio tidak kompatibel dengan MP4 → re-encode audio ke AAC."
    ffmpeg -nostdin -hide_banner -y -loglevel error -i "$STAGE" \
      -map 0:v:0 -map "0:a?" -c:v copy -c:a aac -b:a 192k -movflags +faststart "$FINAL" \
      || die "Gagal remux ke MP4. Coba container=mkv atau audio=aac."
  fi
  rm -f "$STAGE"
fi

# ---------------------------- Ringkasan ------------------------------
OUT_DUR="$(ffprobe -v error -show_entries format=duration -of default=nw=1:nk=1 "$FINAL" | head -n1)"
is_num "${OUT_DUR:-x}" || OUT_DUR="0"
OUT_FPS="$(rate_to_dec "$(ffprobe -v error -select_streams v:0 -show_entries stream=avg_frame_rate -of default=nw=1:nk=1 "$FINAL")")"
SIZE_BYTES="$(stat -c%s "$FINAL")"
SIZE_MB="$(awk "BEGIN{printf \"%.2f\", $SIZE_BYTES/1048576}")"
EST_FRAMES="$(awk "BEGIN{printf \"%.0f\", $OUT_DUR * $FPS_DEC}")"
SPEED="$(awk "BEGIN{ if ($ELAPSED>0) printf \"%.2f\", ($OUT_DUR*$OUT_FPS)/$ELAPSED; else print \"n/a\" }")"

log "HASIL: $FINAL"
log "  ${OUT_DUR}s @ ${OUT_FPS} fps | ±${EST_FRAMES} frame | ${SIZE_MB} MB | kecepatan ±${SPEED} fps proses"

if awk "BEGIN{exit !($SIZE_BYTES > 419430400)}"; then
  warn "File > 400 MB: bisa mentok kuota storage artifact akun Free (±500 MB). Naikkan CRF atau pakai scale."
fi

if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
  {
    echo "## 🎬 Hasil minterpolate"
    echo ""
    echo "| Item | Nilai |"
    echo "|---|---|"
    echo "| Sumber | \`$SOURCE\` |"
    echo "| Input | ${SRC_W}x${SRC_H} @ ${SRC_FPS} fps, ${SRC_DUR}s |"
    echo "| Output | \`$(basename "$FINAL")\` |"
    echo "| FPS target | **${TARGET_FPS}** (terbaca ${OUT_FPS}) |"
    echo "| Durasi output | ${OUT_DUR}s (±${EST_FRAMES} frame) |"
    echo "| Ukuran | ${SIZE_MB} MB |"
    echo "| Preset | ${PRESET} → \`$MI\` |"
    echo "| Encode | libx264 crf=${CRF} preset=${ENCODER_PRESET}, audio=${AUDIO} |"
    echo "| Waktu proses | ${ELAPSED}s (±${SPEED} fps) |"
    echo "| Terpotong guard? | ${TRUNCATED} |"
    echo ""
    echo "Unduh di bagian **Artifacts** pada run ini."
  } >> "$GITHUB_STEP_SUMMARY"
fi

log "Selesai ✅"
