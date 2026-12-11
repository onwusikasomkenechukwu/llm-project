#!/usr/bin/env bash
# copy_to_ssd.sh: copy a large folder or file onto the external SSD, then prove the copy
# by reading every file back off the disk and checking its sha256 against the source.
#
#   bash copy_to_ssd.sh /path/to/bundle                                # the SSD is found by its label, SSD
#   bash copy_to_ssd.sh /path/to/bundle /media/abl-workstation2/SSD    # or give its mount point
#
# It lands in <SSD>/<name of the source>, with <name>.sha256 beside it. Run it inside tmux. Safe to rerun: files
# already copied are skipped. It stops before copying if the SSD is not mounted, is FAT32 (4 GB file limit), or
# lacks room. Linux only (the lab machines). Eject the SSD before unplugging it; the command is printed at the end.
set -uo pipefail

SRC=${1:?usage: bash copy_to_ssd.sh SOURCE [SSD mount point]}
SRC=$(cd "$(dirname "$SRC")" && pwd)/$(basename "$SRC")
[ -e "$SRC" ] || { echo "no $SRC"; exit 1; }
DEST=${2:-$(findmnt -rn -o TARGET -S LABEL=SSD 2> /dev/null | head -1)}
[ -n "$DEST" ] && [ -d "$DEST" ] ||
    { echo "SSD not mounted: find it with lsblk -f, then udisksctl mount -b /dev/<it>, or give its mount point"; exit 1; }
if command -v findmnt > /dev/null; then
    # an empty /media/<user>/SSD left behind after unplugging would fill the internal disk instead
    findmnt -n --mountpoint "$DEST" > /dev/null || { echo "$DEST is not a mount point: is the SSD plugged in?"; exit 1; }
    FS=$(findmnt -n -o FSTYPE --mountpoint "$DEST")
    DEV=$(findmnt -n -o SOURCE --mountpoint "$DEST")
fi
NAME=$(basename "$SRC")
SUM=$DEST/$NAME.sha256
echo "== $SRC -> $DEST/$NAME (${FS:-unknown} filesystem)"

if [ "${FS:-}" = vfat ] && [ -n "$(find "$SRC" -type f -size +4095M -print -quit)" ]; then
    echo "the SSD is FAT32, which cannot hold files over 4 GB: reformat it as exFAT first"; exit 1
fi
need=$(du -sb "$SRC" | cut -f1)
have=$(du -sb "$DEST/$NAME" 2> /dev/null | cut -f1)
free=$(df -B1 --output=avail "$DEST" | tail -1)
G=1073741824
echo "$((need / G)) GB to copy, $((${have:-0} / G)) GB already there, $((free / G)) GB free on the SSD"
[ $((free + ${have:-0})) -gt $((need + G)) ] ||
    { echo "not enough room: free $(((need + G - free - ${have:-0}) / G + 1)) GB more on the SSD"; exit 1; }

echo "== sha256 of the source"
(cd "$(dirname "$SRC")" && find "$NAME" -type f -print0 | LC_ALL=C sort -z | xargs -0 -r sha256sum) > "$SUM.part" &&
    mv "$SUM.part" "$SUM" || { echo "could not hash $SRC"; exit 1; }
echo "$(wc -l < "$SUM") files"

echo "== copying"
if command -v rsync > /dev/null; then
    # exFAT keeps no owners, permissions or links: copy contents and times only
    rsync -rt --copy-links --partial --modify-window=2 --info=progress2 "$SRC" "$DEST/" || { echo "copy failed; run this again"; exit 1; }
else
    cp -rL --no-preserve=all "$SRC" "$DEST/" || { echo "copy failed; run this again"; exit 1; }
fi
echo "== writing it out to the disk"
sync

echo "== reading every file back off the SSD"
# drop the copies still held in memory, so the check reads the disk itself
(cd "$DEST" && find "$NAME" -type f -exec dd if={} iflag=nocache count=0 status=none \; ) 2> /dev/null
(cd "$DEST" && sha256sum -c --quiet "$NAME.sha256") ||
    { echo "the copy does not match the source: run this again"; exit 1; }
echo "verified: $(wc -l < "$SUM") files, $((need / G)) GB in $DEST/$NAME"
if [ -n "${DEV:-}" ]; then
    echo "Eject before unplugging: udisksctl unmount -b $DEV && udisksctl power-off -b $DEV"
else
    echo "Eject before unplugging (Eject in Files)"
fi
