#!/usr/bin/env bash
# ssd_to_ssd.sh: copy files from a second external drive (Dr. Aryal's) onto mine, the one labelled SSD, into
# <SSD>/from-<other drive>/, then check every file read back off my SSD against its sha256 on the other drive.
# The other drive is read once: each file's sha256 is taken while it is copied. Shows each drive's USB speed and
# stops to warn if one is on a slow (USB 2) port.
#
#   bash ssd_to_ssd.sh                        # show both drives and what is on the other one; copies nothing
#   bash ssd_to_ssd.sh all                    # copy everything on the other drive
#   bash ssd_to_ssd.sh <path> [<path> ...]    # copy only these (paths on the other drive, or from its top)
#
# Nothing is deleted from either drive, and nothing on mine outside from-<other drive>/ is touched. Run it inside
# tmux. Safe to rerun: files already copied are skipped. With a third drive plugged in, or if both drives are
# labelled SSD, name them: MINE=/media/<you>/SSD OTHER=/media/<you>/<other> bash ssd_to_ssd.sh ...
# Eject both drives before unplugging them; the commands are printed at the end.
set -uo pipefail
G=1073741824

skip() {   # the drive's own system folders, never copied
    case "$1" in 'System Volume Information' | '$RECYCLE.BIN' | .Trashes | .Spotlight-V100 | .fseventsd | \
        .TemporaryItems | lost+found | .Trash-*) return 0 ;; esac
    return 1
}
mounted() { ! command -v findmnt > /dev/null || findmnt -n --mountpoint "$1" > /dev/null; }
device() { findmnt -n -o SOURCE --mountpoint "$1" 2> /dev/null; }
speed() {   # the USB link speed, in Mbit/s, of the drive mounted at $1 (nothing if it is not on USB)
    local d
    d=$(basename "$(device "$1")")
    d=$(readlink -e "/sys/class/block/${d%%[0-9]*}/device" 2> /dev/null) || return 0
    while [ -n "$d" ] && [ "$d" != / ]; do
        [ -f "$d/speed" ] && { cat "$d/speed"; return 0; }
        d=$(dirname "$d")
    done
}

if [ -z "${MINE:-}" ]; then
    mapfile -t m < <(findmnt -ln -o TARGET -S LABEL=SSD 2> /dev/null)
    [ ${#m[@]} -eq 1 ] || { echo "found ${#m[@]} drives labelled SSD (${m[*]}): name yours with MINE=<mount point>"; exit 1; }
    MINE=${m[0]}
fi
if [ -z "${OTHER:-}" ]; then
    mapfile -t o < <(findmnt -ln -o TARGET 2> /dev/null | grep -E '^(/media|/run/media)/' | grep -vxF "$MINE")
    [ ${#o[@]} -eq 1 ] ||
        { echo "found ${#o[@]} other drives (${o[*]}): plug in just the one, or name it with OTHER=<mount point>"; exit 1; }
    OTHER=${o[0]}
fi
for d in "$MINE" "$OTHER"; do
    [ -d "$d" ] && mounted "$d" || { echo "$d is not mounted (lsblk -f lists the drives)"; exit 1; }
done
[ "$MINE" != "$OTHER" ] || { echo "MINE and OTHER are the same drive"; exit 1; }
TO=$MINE/from-$(basename "$OTHER")
SUM=$MINE/from-$(basename "$OTHER").sha256
echo "== from: $OTHER"
echo "== to:   $TO"
df -h --output=fstype,size,avail,target "$OTHER" "$MINE"
slow=
for d in "$OTHER" "$MINE"; do
    sp=$(speed "$d")
    echo "$d: USB link ${sp:-?} Mbit/s"
    [ -n "$sp" ] && [ "$sp" -le 480 ] && slow=1
done

if [ $# -eq 0 ]; then
    echo "== on $OTHER"
    (cd "$OTHER" && for e in * .[!.]*; do [ -e "$e" ] && ! skip "$e" && du -sh -- "$e" 2> /dev/null; done)
    echo "== files over 5 GB on it"
    find "$OTHER" -type f -size +5G -printf '%s %P\n' 2> /dev/null | numfmt --field=1 --to=iec
    echo "Copy with: bash ssd_to_ssd.sh all, or bash ssd_to_ssd.sh <folder> [<folder> ...]"
    exit 0
fi

items=()
if [ "$1" = all ]; then
    while IFS= read -r -d '' e; do e=${e#./}; skip "$e" || items+=("$e"); done < <(cd "$OTHER" && find . -mindepth 1 -maxdepth 1 -print0)
else
    for p in "$@"; do
        p=${p#"$OTHER"/}
        p=${p%/}
        [ -e "$OTHER/$p" ] || { echo "no $p on $OTHER"; exit 1; }
        items+=("$p")
    done
fi
[ ${#items[@]} -gt 0 ] || { echo "nothing to copy on $OTHER"; exit 1; }

need=$(cd "$OTHER" && du -sbc -- "${items[@]}" | tail -1 | cut -f1)
have=$(du -sb "$TO" 2> /dev/null | cut -f1)
free=$(df -B1 --output=avail "$MINE" | tail -1)
echo "$((need / G)) GB to copy, $((${have:-0} / G)) GB already there, $((free / G)) GB free on $MINE"
[ $((free + ${have:-0})) -gt $((need + G)) ] ||
    { echo "not enough room: free $(((need + G - free - ${have:-0}) / G + 1)) GB more on $MINE"; exit 1; }
mkdir -p "$TO" || exit 1

if [ -n "$slow" ]; then
    echo "A drive is on a USB 2 port (480 Mbit/s): about 10 times slower. Move it to a blue USB 3 or a USB-C port."
    read -rp "Enter copies anyway, Ctrl-C stops: " _
fi

echo "== copying; each file's sha256 is taken as it is read, so $OTHER is read only once"
old=$(cat "$SUM" "$SUM.part" 2> /dev/null)
: > "$SUM.part"
start=$(date +%s)
while IFS= read -r -d '' f; do
    s=$(stat -c %s "$OTHER/$f")
    line=$(awk -v f="$f" 'substr($0, 67) == f { print; exit }' <<< "$old")
    if [ -n "$line" ] && [ "$(stat -c %s "$TO/$f" 2> /dev/null)" = "$s" ]; then
        echo "$line" >> "$SUM.part"   # copied by an earlier run; checked again below
        continue
    fi
    mkdir -p "$TO/$(dirname "$f")" || exit 1
    [ "$s" -lt "$G" ] || echo "  $f, $((s / G)) GB"
    t=$(date +%s)
    if [ "$s" -ge "$G" ] && command -v pv > /dev/null; then   # pv, if installed, shows a live progress bar
        h=$(pv -s "$s" "$OTHER/$f" | tee "$TO/$f" | sha256sum)
    else
        h=$(tee "$TO/$f" < "$OTHER/$f" | sha256sum)
    fi || { echo "copy of $f failed; run this again"; exit 1; }
    echo "${h%% *}  $f" >> "$SUM.part"
    touch -r "$OTHER/$f" "$TO/$f"
    t=$(($(date +%s) - t))
    [ "$s" -lt "$G" ] || echo "    done in ${t} s, $((s / 1048576 / (t > 0 ? t : 1))) MB/s"
done < <(cd "$OTHER" && find -L "${items[@]}" -type f -print0 | LC_ALL=C sort -z)
mv "$SUM.part" "$SUM"
echo "$(wc -l < "$SUM") files in $((($(date +%s) - start) / 60)) min"
echo "== writing it out to the disk"
sync

echo "== reading every file back off $MINE (about as long as the copy)"
# drop the copies still held in memory, so the check reads the disk itself
(cd "$TO" && find "${items[@]}" -type f -exec dd if={} iflag=nocache count=0 status=none \; ) 2> /dev/null
if ! out=$(cd "$TO" && sha256sum -c --quiet "$SUM" 2>&1); then
    echo "$out" | head -20
    # forget the bad copies, so the next run copies them again instead of skipping them
    bad=$(sed -n 's/: FAILED.*$//p' <<< "$out")
    if [ -n "$bad" ]; then
        awk 'NR == FNR { bad[$0]; next } !(substr($0, 67) in bad)' <(echo "$bad") "$SUM" > "$SUM.part" && mv "$SUM.part" "$SUM"
    else
        rm -f "$SUM"
    fi
    echo "the copy does not match: run this again, and the bad files are copied again"
    exit 1
fi
echo "verified: $(wc -l < "$SUM") files, $((need / G)) GB in $TO"
for d in "$OTHER" "$MINE"; do
    v=$(device "$d")
    [ -n "$v" ] && echo "eject: udisksctl unmount -b $v && udisksctl power-off -b $v"
done
echo "Eject both drives before unplugging them."
