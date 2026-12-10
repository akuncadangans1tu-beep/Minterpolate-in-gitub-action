#!/usr/bin/env bash
# =====================================================================
#  scripts/interpolate.sh
#  minterpolate ke FPS bebas + sistem preset modular (preset+modifier).
#  Jalan di GitHub Actions ubuntu-latest maupun lokal (butuh bash >= 4).
#
#  Contoh:
#    PRESET=list bash scripts/interpolate.sh
#    SOURCE=in.mp4 TARGET_FPS=120 PRESET=balanced+umh+mb8 TRIM=10 \
#      bash scripts/interpolate.sh
# =====================================================================
set -Eeuo pipefail

NOTES=()
log()  { printf '\033[1;36m==> %s\033[0m\n' "$*"; }
warn() { printf '\033[1;33m[WARNING] %s\033[0m\n' "$*" >&2; NOTES+=("$*"); }
die()  { printf '\033[1;31m[ERROR] %s\033[0m\n' "$*" >&2; exit 1; }

(( BASH_VERSINFO[0] >= 4 )) || die "Butuh bash >= 4 (associative array)."
command -v ffmpeg  >/dev/null 2>&1 || die "ffmpeg belum ada. Install: sudo apt-get install -y ffmpeg"
command -v ffprobe >/dev/null 2>&1 || die "ffprobe belum ada."

# ---------------------------------------------------------------------
#  KATALOG PRESET  (format: nama|spec|deskripsi)
#  spec = rantai token dipisah '+'. Token pertama boleh nama preset lain.
#  TAMBAH PRESET BARU = TAMBAH SATU BARIS DI SINI. Bebas sebanyak apa pun.
# ---------------------------------------------------------------------
PRESET_TABLE=$(cat <<'EOF'
dup|dup|Duplikat frame terdekat. Tanpa interpolasi (tes pipeline)
blend|blend|Blend 2 frame bertetangga. Ghosting, sangat ringan
timelapse|blend|Alias blend, cocok timelapse/hyperlapse
ffmpeg-default|mci+bilat+obmc+epzs+novsbmc|Persis default ffmpeg, tanpa tweak
bidir|mci+bidir+epzs|Basis bidir (2 pencarian gerak/blok), me=epzs
bidir-epzs|mci+bidir+epzs|Sama dengan bidir
bidir-ds|mci+bidir+ds|Diamond search
bidir-hexbs|mci+bidir+hexbs|Hexagon-based search
bidir-tss|mci+bidir+tss|Three step search
bidir-ntss|mci+bidir+ntss|New three step search
bidir-fss|mci+bidir+fss|Four step search
bidir-tdls|mci+bidir+tdls|2D logarithmic search
bidir-umh|mci+bidir+umh|Uneven multi-hexagon, tahan gerakan besar
bidir-esa|mci+bidir+esa|Exhaustive search, SANGAT lambat
bidir-wide|mci+bidir+umh+wide|umh + radius pencarian 64
bidir-xwide|mci+bidir+umh+xwide|umh + radius 128 (gerakan ekstrem)
bidir-mb8|mci+bidir+epzs+mb8|Blok 8px, lebih detail
bidir-mb4|mci+bidir+epzs+mb4|Blok 4px, sangat lambat
bilat|mci+bilat+obmc+epzs+novsbmc|Basis bilat (1 pencarian gerak/blok)
bilat-aobmc|mci+bilat+aobmc+epzs+novsbmc|Adaptive OBMC, kurangi artefak blok
bilat-vsbmc|mci+bilat+obmc+epzs+vsbmc|Variable-size block, tepi objek lebih rapi
bilat-full|mci+bilat+aobmc+epzs+vsbmc|aobmc + vsbmc. REKOMENDASI
bilat-umh|bilat-full+umh|bilat-full dengan umh
bilat-ds|bilat-full+ds|bilat-full dengan diamond search
bilat-hexbs|bilat-full+hexbs|bilat-full dengan hexagon search
bilat-tss|bilat-full+tss|bilat-full dengan three step search
bilat-ntss|bilat-full+ntss|bilat-full dengan new three step
bilat-fss|bilat-full+fss|bilat-full dengan four step search
bilat-tdls|bilat-full+tdls|bilat-full dengan 2D logarithmic
bilat-esa|bilat-full+esa|Paling teliti, paling lambat
bilat-mb8|bilat-full+mb8|bilat-full blok 8px
bilat-mb4|bilat-full+mb4|bilat-full blok 4px, berat
bilat-wide|bilat-full+wide|bilat-full radius 64
fast|bidir-epzs|Tercepat di keluarga mci
balanced|bilat-full|Default repo ini, tepi objek rapi
best|bilat-umh+mb8|Kualitas tinggi, lambat
insane|bilat-esa+mb8|Ekstrem. Hanya untuk klip pendek
smooth|bidir-umh|Gerakan kamera / pan besar
anime|bilat-umh+mb8+scd6|Anime/kartun: area flat + cut keras
anime-fast|bilat-mb8+scd6|Anime versi hemat waktu
anime-sharp|anime+sharpen|Anime + unsharp ringan setelah interpolasi
film|bilat-umh+scd8|Film 24 fps ke 60
sports|bidir-wide+scd12|Olahraga, gerakan cepat
action|bidir-wide+scd8|Film aksi, banyak cut
camera|bidir-wide|Pan/tilt/dolly kamera
interview|bilat-full|Talking head, gerakan kecil
gameplay|bidir-mb8+scd4|Rekaman game / HUD
screen|bidir-mb8+scd4|Screen recording / teks UI
cctv|bidir-umh+mb8+wide+scd15+denoise|CCTV fps rendah (5-15) ke 25/30
cctv-fast|bidir-mb8+scd15+denoise|CCTV versi hemat waktu
vhs|bilat-mb8+denoise+scd8|Sumber analog / noisy
noisy|bidir-umh+denoise|Grain / noise berat
slowmo|bilat-umh+mb8|Bahan slow-motion (pakai fps tinggi)
EOF
)

MODIFIER_HELP=$(cat <<'EOF'
mci / dup / blend      : mode interpolasi
bidir / bilat          : arah motion estimation (aobmc & vsbmc HANYA aktif di bilat)
obmc / aobmc           : mode motion compensation
vsbmc / novsbmc        : variable-size block MC on/off
esa tss tdls ntss fss ds hexbs epzs umh : algoritma pencarian gerak
mb4 / mb8 / mb16       : ukuran blok (ffmpeg bulatkan ke pangkat 2)
narrow / wide / xwide  : radius pencarian 16 / 64 / 128
noscd / scd<N>         : scene change off, atau threshold N (0-100), mis. scd6
denoise / denoise-strong : hqdn3d SEBELUM interpolasi (bantu footage noisy/CCTV)
deband                 : deband SEBELUM interpolasi
sharpen                : unsharp ringan SESUDAH interpolasi
EOF
)

# ------------------------- Parameter (env) ---------------------------
SOURCE="${SOURCE:-input/sample.mp4}"
TARGET_FPS="${TARGET_FPS:-60}"
PRESET="${PRESET:-balanced}"
TUNE="${TUNE:-}"
SCALE="${SCALE:-}"
TRIM="${TRIM:-}"
START="${START:-0}"; DURATION="${DURATION:-0}"
QUALITY="${QUALITY:-}"
CRF="${CRF:-21}"; ENCODER_PRESET="${ENCODER_PRESET:-veryfast}"
FORMAT="${FORMAT:-}"
CONTAINER="${CONTAINER:-mp4}"; AUDIO="${AUDIO:-copy}"
GUARD_MINUTES="${GUARD_MINUTES:-300}"
WORK_DIR="${WORK_DIR:-work}"; OUT_DIR="${OUT_DIR:-output}"

# ---------------------- Mode katalog / bantuan -----------------------
if [ "$PRESET" = "list" ] || [ "$PRESET" = "help" ]; then
  log "KATALOG PRESET ($(grep -c '|' <<< "$PRESET_TABLE") preset)"
  printf '%-16s %-38s %s\n' "NAMA" "SPEC" "DESKRIPSI"
  printf '%s\n' "-------------------------------------------------------------------------------------------"
  awk -F'|' '{printf "%-16s %-38s %s\n", $1, $2, $3}' <<< "$PRESET_TABLE"
  printf '\n==> MODIFIER (tumpuk pakai +, contoh: balanced+umh+mb8+scd6+denoise)\n%s\n' "$MODIFIER_HELP"
  if [ -n "${GITHUB_STEP_SUMMARY:-}" ]; then
    {
      echo "## 📚 Katalog preset"
      echo ""
      echo "| Preset | Spec | Deskripsi |"
      echo "|---|---|---|"
      awk -F'|' '{printf "| `%s` | `%s` | %s |\n", $1, $2, $3}' <<< "$PRESET_TABLE"
      echo ""
      echo "### Modifier (tumpuk dengan \`+\`)"
      echo '```'; printf '%s\n' "$MODIFIER_HELP"; echo '```'
      echo ""
      echo "Contoh: \`balanced+umh+mb8+wide+scd6+denoise\`, \`cctv+mb16\`, \`mci+bilat+aobmc+vsbmc+umh\`"
    } >> "$GITHUB_STEP_SUMMARY"
  fi
  exit 0
fi

# ---------------- Parsing trim / quality / format --------------------
if [ -n "$TRIM" ] && [ "$TRIM" != "-" ]; then
  TRIM="${TRIM/,/:}"
  if [[ "$TRIM" == *:* ]]; then START="${TRIM%%:*}"; DURATION="${TRIM#*:}"
  else START="0"; DURATION="$TRIM"; fi
  START="${START:-0}"; DURATION="${DURATION:-0}"
fi
if [ -n "$QUALITY" ]; then
  QUALITY="${QUALITY/,/:}"
  if [[ "$QUALITY" == *:* ]]; then CRF="${QUALITY%%:*}"; ENCODER_PRESET="${QUALITY#*:}"
  elif [[ "$QUALITY" =~ ^[0-9]+$ ]]; then CRF="$QUALITY"
  else ENCODER_PRESET="$QUALITY"; fi
  CRF="${CRF:-21}"; ENCODER_PRESET="${ENCODER_PRESET:-veryfast}"
fi
if [ -n "$FORMAT" ]; then
  FORMAT="${FORMAT/,/:}"
  if [[ "$FORMAT" == *:* ]]; then CONTAINER="${FORMAT%%:*}"; AUDIO="${FORMAT#*:}"
  else CONTAINER="$FORMAT"; fi
  CONTAINER="${CONTAINER:-mp4}"; AUDIO="${AUDIO:-copy}"
fi

is_num() { [[ "$1" =~ ^[0-9]+([.][0-9]+)?$ ]]; }
[[ "$TARGET_FPS" =~ ^[0-9]+([.][0-9]+)?(/[0-9]+([.][0-9]+)?)?$ ]] \
  || die "FPS tidak valid: '$TARGET_FPS'. Contoh: 60, 120, 29.97, 30000/1001"
FPS_DEC="$(awk "BEGIN{printf \"%.6f\", ($TARGET_FPS)}")"
awk "BEGIN{exit !($FPS_DEC > 0)}" || die "FPS harus > 0."
is_num "$START" || die "trim: start harus angka."
is_num "$DURATION" || die "trim: duration harus angka."
is_num "$CRF" || die "quality: crf harus angka."
awk "BEGIN{exit !($CRF >= 0 && $CRF <= 51)}" || die "crf harus 0-51."
case "$ENCODER_PRESET" in
  ultrafast|superfast|veryfast|faster|fast|medium|slow|slower|veryslow|placebo) ;;
  *) die "preset x264 tidak dikenal: '$ENCODER_PRESET'" ;;
esac
[[ "$CONTAINER" == "mp4" || "$CONTAINER" == "mkv" ]] || die "format: container harus mp4/mkv."
[[ "$AUDIO" == "copy" || "$AUDIO" == "aac" || "$AUDIO" == "none" ]] || die "format: audio harus copy/aac/none."
[[ "$GUARD_MINUTES" =~ ^[0-9]+$ ]] || die "guard_minutes harus bilangan bulat."
case "$ENCODER_PRESET" in slow|slower|veryslow|placebo)
  warn "encoder_preset=$ENCODER_PRESET lambat untuk runner 4 vCPU. Saran: veryfast/superfast." ;; esac

# ---------------------- Mesin preset modular -------------------------
declare -A OPT
PRE_FILTER=""; POST_FILTER=""
RESOLVED=()

preset_spec() { awk -F'|' -v n="$1" '$1==n {print $2; exit}' <<< "$PRESET_TABLE"; }

apply_token() {
  local t="$1"
  case "$t" in
    mci|dup|blend)                 OPT[mi_mode]="$t" ;;
    bidir|bilat)                   OPT[me_mode]="$t" ;;
    obmc|aobmc)                    OPT[mc_mode]="$t" ;;
    vsbmc)                         OPT[vsbmc]=1 ;;
    novsbmc)                       OPT[vsbmc]=0 ;;
    esa|tss|tdls|ntss|fss|ds|hexbs|epzs|umh) OPT[me]="$t" ;;
    mb4|mb8|mb16)                  OPT[mb_size]="${t#mb}" ;;
    narrow)                        OPT[search_param]=16 ;;
    wide)                          OPT[search_param]=64 ;;
    xwide)                         OPT[search_param]=128 ;;
    noscd)                         OPT[scd]=none ;;
    denoise)                       PRE_FILTER="${PRE_FILTER:+$PRE_FILTER,}hqdn3d=1.5:1.5:6:6" ;;
    denoise-strong)                PRE_FILTER="${PRE_FILTER:+$PRE_FILTER,}hqdn3d=3:3:9:9" ;;
    deband)                        PRE_FILTER="${PRE_FILTER:+$PRE_FILTER,}deband" ;;
    sharpen)                       POST_FILTER="${POST_FILTER:+$POST_FILTER,}unsharp=5:5:0.5:5:5:0.0" ;;
    scd[0-9]*)
      local v="${t#scd}"
      awk "BEGIN{exit !($v >= 0 && $v <= 100)}" || die "scd_threshold harus 0-100 (token '$t')."
      OPT[scd]=fdiff; OPT[scd_threshold]="$v" ;;
    *) die "Token/preset tidak dikenal: '$t'. Jalankan PRESET=list untuk lihat katalog." ;;
  esac
  RESOLVED+=("$t")
}

# baseline = default ffmpeg
OPT[mi_mode]=mci; OPT[me_mode]=bilat; OPT[mc_mode]=obmc; OPT[me]=epzs
OPT[mb_size]=16; OPT[search_param]=32; OPT[vsbmc]=0; OPT[scd]=fdiff; OPT[scd_threshold]=10

[[ "$PRESET" =~ ^[a-z0-9+_-]+$ ]] || die "preset mengandung karakter tidak valid: '$PRESET'"
CHAIN="$PRESET"; DEPTH=0
while :; do
  DEPTH=$((DEPTH+1)); [ "$DEPTH" -le 10 ] || die "Rantai preset terlalu dalam / berputar: $PRESET"
  BASE="${CHAIN%%+*}"; REST=""
  [[ "$CHAIN" == *+* ]] && REST="${CHAIN#*+}"
  case "$BASE" in
    mci|dup|blend)
      apply_token "$BASE"
      if [ -n "$REST" ]; then
        IFS='+' read -r -a MODS <<< "$REST"
        for m in "${MODS[@]}"; do apply_token "$m"; done
      fi
      break ;;
  esac
  SPEC="$(preset_spec "$BASE")"
  if [ -n "$SPEC" ]; then
    RESOLVED+=("$BASE")
    CHAIN="$SPEC${REST:++$REST}"
    continue
  fi
  die "Preset tidak dikenal: '$BASE'. Jalankan PRESET=list untuk lihat katalog."
done

# override mentah dari TUNE (prioritas tertinggi)
if [ -n "$TUNE" ]; then
  IFS=':' read -r -a PAIRS <<< "$TUNE"
  for p in "${PAIRS[@]}"; do
    [ -n "$p" ] || continue
    [[ "$p" == *=* ]] || die "tune harus key=value, dapat: '$p'"
    k="${p%%=*}"; v="${p#*=}"
    case "$k" in
      mi_mode|mc_mode|me_mode|me|mb_size|search_param|vsbmc|scd|scd_threshold)
        [[ "$v" =~ ^[A-Za-z0-9._-]+$ ]] || die "nilai tune tidak valid: '$v'"
        OPT[$k]="$v" ;;
      fps) die "Jangan set fps di tune. Pakai input fps / TARGET_FPS." ;;
      *) die "Key tune tidak dikenal: '$k'" ;;
    esac
  done
fi

# ---------------- Sanitasi: buang opsi yang diabaikan ffmpeg ----------
if [ "${OPT[mi_mode]}" != "mci" ]; then
  for k in mc_mode me_mode me mb_size search_param vsbmc; do unset "OPT[$k]"; done
  warn "mi_mode=${OPT[mi_mode]}: semua parameter motion estimation diabaikan ffmpeg → dihapus dari perintah."
elif [ "${OPT[me_mode]}" = "bidir" ]; then
  if [ "${OPT[mc_mode]:-obmc}" = "aobmc" ] || [ "${OPT[vsbmc]:-0}" = "1" ]; then
    warn "me_mode=bidir: mc_mode=aobmc & vsbmc=1 TIDAK dipakai ffmpeg (vf_minterpolate.c hanya menerapkannya di bilat) → dihapus. Pakai modifier +bilat bila ingin efek itu."
    unset "OPT[mc_mode]"; unset "OPT[vsbmc]"
  fi
fi
if [ -n "${OPT[mb_size]:-}" ]; then
  awk "BEGIN{exit !(${OPT[mb_size]} >= 4 && ${OPT[mb_size]} <= 16)}" || die "mb_size harus 4-16."
  case "${OPT[mb_size]}" in 4|8|16) ;; *) warn "mb_size=${OPT[mb_size]} akan dibulatkan ffmpeg ke pangkat 2 terdekat (4/8/16)." ;; esac
fi
[ -n "${OPT[search_param]:-}" ] && awk "BEGIN{exit !(${OPT[search_param]} >= 4)}" || true
[ "${OPT[me]:-}" = "esa" ] && warn "me=esa (exhaustive) bisa berkali-kali lipat lebih lambat. Pertimbangkan umh."
[ "${OPT[mb_size]:-}" = "4" ] && warn "mb_size=4 = jumlah blok 16x lebih banyak dari 16 → sangat lambat."
awk "BEGIN{exit !($FPS_DEC > 240)}" && warn "FPS > 240: waktu proses & ukuran file naik drastis."

ORDER=(mi_mode mc_mode me_mode me mb_size search_param vsbmc scd scd_threshold)
MI=""
for k in "${ORDER[@]}"; do
  [ -n "${OPT[$k]:-}" ] && MI="${MI:+$MI:}$k=${OPT[$k]}"
done
log "Preset: $PRESET  →  rantai: ${RESOLVED[*]}"
log "Efektif: minterpolate=fps=${TARGET_FPS}:${MI}"

# --------------------------- Ambil sumber ----------------------------
mkdir -p "$WORK_DIR" "$OUT_DIR"
log "Sumber: $SOURCE"
if [[ "$SOURCE" =~ ^https?:// ]]; then
  FNAME="$(basename "${SOURCE%%\?*}")"; [ -n "$FNAME" ] || FNAME="source.mp4"
  INPUT="$WORK_DIR/$FNAME"
  curl -fL --retry 3 --retry-delay 5 --connect-timeout 30 -o "$INPUT" "$SOURCE" \
    || die "Gagal download. Pastikan URL DIRECT link."
else
  INPUT="$SOURCE"
fi
[ -s "$INPUT" ] || die "File input tidak ada / kosong: $INPUT"

probe_v() { ffprobe -v error -select_streams v:0 -show_entries "stream=$1" \
            -of default=nw=1:nk=1 "$INPUT" 2>/dev/null | head -n1; }
rate_to_dec() { awk -F/ '{ if (NF==2 && $2+0>0) printf "%.6f", $1/$2;
                           else if (NF==1) printf "%.6f", $1; else print "0" }' <<< "${1:-0}"; }
SRC_FPS="$(rate_to_dec "$(probe_v avg_frame_rate)")"
if awk "BEGIN{exit !($SRC_FPS <= 0)}"; then SRC_FPS="$(rate_to_dec "$(probe_v r_frame_rate)")"; fi
SRC_W="$(probe_v width)"; SRC_H="$(probe_v height)"
SRC_DUR="$(ffprobe -v error -show_entries format=duration -of default=nw=1:nk=1 "$INPUT" | head -n1)"
is_num "${SRC_DUR:-x}" || SRC_DUR="0"
log "Input: ${SRC_W}x${SRC_H} @ ${SRC_FPS} fps, ${SRC_DUR}s"
awk "BEGIN{exit !($SRC_FPS > 0 && $FPS_DEC <= $SRC_FPS)}" \
  && warn "Target FPS <= FPS sumber: tidak ada frame baru dibuat (cuma drop frame)."
awk "BEGIN{exit !($SRC_FPS <= 0)}" && warn "FPS sumber tidak terbaca (VFR?). Kalau hasil aneh, remux sumber dulu."

# --------------------------- Filter chain ----------------------------
VF=""
[ -n "$PRE_FILTER" ] && VF="${PRE_FILTER},"
[ -n "$SCALE" ] && VF="${VF}scale=${SCALE}:flags=bicubic,"
VF="${VF}minterpolate=fps=${TARGET_FPS}:${MI}"
[ -n "$POST_FILTER" ] && VF="${VF},${POST_FILTER}"
log "-vf \"$VF\""

if ffmpeg -hide_banner -h full 2>/dev/null | grep -q -- '-fps_mode'; then
  FPS_FLAG=(-fps_mode cfr); else FPS_FLAG=(-vsync cfr); fi

BASENAME="$(basename "$INPUT")"; BASENAME="${BASENAME%.*}"
FPS_TAG="$(printf '%s' "$TARGET_FPS" | tr '/.' '__')"
STAGE="$WORK_DIR/${BASENAME}_${FPS_TAG}fps.mkv"
FINAL="$OUT_DIR/${BASENAME}_${FPS_TAG}fps.${CONTAINER}"
LOGFILE="$OUT_DIR/ffmpeg.log"

FF=(ffmpeg -nostdin -hide_banner -y -loglevel warning -stats -stats_period 60)
awk "BEGIN{exit !($START > 0)}"    && FF+=(-ss "$START")
awk "BEGIN{exit !($DURATION > 0)}" && FF+=(-t "$DURATION")
FF+=(-i "$INPUT" -map 0:v:0)
[ "$AUDIO" != "none" ] && FF+=(-map "0:a?")
FF+=(-vf "$VF" -c:v libx264 -preset "$ENCODER_PRESET" -crf "$CRF" -pix_fmt yuv420p)
case "$AUDIO" in copy) FF+=(-c:a copy) ;; aac) FF+=(-c:a aac -b:a 192k) ;; none) FF+=(-an) ;; esac
FF+=("${FPS_FLAG[@]}" -max_muxing_queue_size 1024)

RUNNER=()
if [ "$GUARD_MINUTES" -gt 0 ]; then
  RUNNER=(timeout -k 30s -s INT "${GUARD_MINUTES}m")   # SIGINT → trailer tetap ditulis
  log "Guard waktu: ${GUARD_MINUTES} menit"
fi

log "Perintah: ${FF[*]} \"$STAGE\""
T0=$(date +%s)
set +e
"${RUNNER[@]}" "${FF[@]}" "$STAGE" 2>&1 | tr '\r' '\n' | tee "$LOGFILE"
RC=${PIPESTATUS[0]}
set -e
ELAPSED=$(( $(date +%s) - T0 ))

TRUNC="tidak"
case "$RC" in
  0) log "Encode selesai dalam ${ELAPSED}s" ;;
  124|130) TRUNC="ya"; warn "Guard waktu tercapai (exit $RC). Hasil DIPOTONG tapi tetap valid." ;;
  *) tail -n 40 "$LOGFILE" >&2; die "ffmpeg gagal (exit $RC)." ;;
esac
[ -s "$STAGE" ] || die "Tidak ada file hasil terbentuk."

if [ "$CONTAINER" = "mkv" ]; then
  mv -f "$STAGE" "$FINAL"
else
  log "Remux MKV → MP4 (+faststart, tanpa re-encode video)"
  if ! ffmpeg -nostdin -hide_banner -y -loglevel error -i "$STAGE" \
       -map 0:v:0 -map "0:a?" -c copy -movflags +faststart "$FINAL"; then
    warn "Audio tidak kompatibel MP4 → re-encode AAC."
    ffmpeg -nostdin -hide_banner -y -loglevel error -i "$STAGE" \
      -map 0:v:0 -map "0:a?" -c:v copy -c:a aac -b:a 192k -movflags +faststart "$FINAL" \
      || die "Gagal remux MP4. Coba format=mkv:copy atau mp4:aac."
  fi
  rm -f "$STAGE"
fi

OUT_DUR="$(ffprobe -v error -show_entries format=duration -of default=nw=1:nk=1 "$FINAL" | head -n1)"
is_num "${OUT_DUR:-x}" || OUT_DUR="0"
OUT_FPS="$(rate_to_dec "$(ffprobe -v error -select_streams v:0 -show_entries stream=avg_frame_rate -of default=nw=1:nk=1 "$FINAL")")"
SIZE_B="$(stat -c%s "$FINAL")"
SIZE_MB="$(awk "BEGIN{printf \"%.2f\", $SIZE_B/1048576}")"
EST_FR="$(awk "BEGIN{printf \"%.0f\", $OUT_DUR*$FPS_DEC}")"
SPEED="$(awk "BEGIN{ if ($ELAPSED>0) printf \"%.2f\", ($OUT_DUR*$OUT_FPS)/$ELAPSED; else print \"n/a\" }")"
log "HASIL: $FINAL | ${OUT_DUR}s @ ${OUT_FPS}fps | ±${EST_FR} frame | ${SIZE_MB} MB | ±${SPEED} fps proses"
awk "BEGIN{exit !($SIZE_B > 419430400)}" && warn "File > 400 MB: bisa mentok kuota artifact Free (±500 MB). Naikkan crf / pakai scale."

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
    echo "| Durasi / frame | ${OUT_DUR}s / ±${EST_FR} frame |"
    echo "| Ukuran | ${SIZE_MB} MB |"
    echo "| Preset | \`$PRESET\` → ${RESOLVED[*]} |"
    echo "| Argumen efektif | \`minterpolate=fps=${TARGET_FPS}:${MI}\` |"
    echo "| Filter chain | \`$VF\` |"
    echo "| Encode | x264 crf=${CRF} preset=${ENCODER_PRESET}, audio=${AUDIO}, ${CONTAINER} |"
    echo "| Trim | start=${START}s duration=${DURATION}s (0 = penuh) |"
    echo "| Waktu proses | ${ELAPSED}s (±${SPEED} fps) |"
    echo "| Terpotong guard? | ${TRUNC} |"
    if [ "${#NOTES[@]}" -gt 0 ]; then
      echo ""; echo "### ⚠️ Catatan"; for n in "${NOTES[@]}"; do echo "- $n"; done
    fi
    echo ""; echo "Unduh di bagian **Artifacts**."
  } >> "$GITHUB_STEP_SUMMARY"
fi
log "Selesai ✅"
