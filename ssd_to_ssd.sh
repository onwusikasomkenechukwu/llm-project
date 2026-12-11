#!/usr/bin/env bash
# ssd_to_ssd.sh: copy files from a second external drive (Dr. Aryal's) onto mine, the one labelled SSD, into
# <SSD>/from-<other drive>/, then check every file read back off my SSD against its sha256 on the other drive.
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

echo "== sha256 of the files on $OTHER"
(cd "$OTHER" && find "${items[@]}" -type f -print0 | LC_ALL=C sort -z | xargs -0 -r sha256sum) > "$SUM.part" &&
    mv "$SUM.part" "$SUM" || { echo "could not read every file on $OTHER"; exit 1; }
echo "$(wc -l < "$SUM") files"

echo "== copying"
if command -v rsync > /dev/null; then
    # exFAT keeps no owners, permissions or links: copy contents and times only, under the same paths
    (cd "$OTHER" && rsync -rtR --copy-links --partial --modify-window=2 --info=progress2 -- "${items[@]}" "$TO/") ||
        { echo "copy failed; run this again"; exit 1; }
else
    (cd "$OTHER" && cp -rL --parents --no-preserve=all -- "${items[@]}" "$TO/") || { echo "copy failed; run this again"; exit 1; }
fi
echo "== writing it out to the disk"
sync

echo "== reading every file back off $MINE"
# drop the copies still held in memory, so the check reads the disk itself
(cd "$TO" && find "${items[@]}" -type f -exec dd if={} iflag=nocache count=0 status=none \; ) 2> /dev/null
(cd "$TO" && sha256sum -c --quiet "$SUM") || { echo "the copy does not match: run this again"; exit 1; }
echo "verified: $(wc -l < "$SUM") files, $((need / G)) GB in $TO"
for d in "$OTHER" "$MINE"; do
    v=$(device "$d")
    [ -n "$v" ] && echo "eject: udisksctl unmount -b $v && udisksctl power-off -b $v"
done
echo "Eject both drives before unplugging them."
