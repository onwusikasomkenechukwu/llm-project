#!/usr/bin/env bash
# dell_wrapup.sh: the last steps on the Dell (11 December), in order.
#   1. empty ~/.cache with dell_save.sh purge-cache: it checks that runs/ and the model hashes are saved, lists what
#      goes, and waits for you to type purge
#   2. look for Dr. Aryal's 82 GB bundle: every file over 10 GB on this machine, outside ~/.cache and the plugged-in
#      drives (sudo asks for the password, so other people's folders are searched too)
#
#     cd ~/llm-project && git checkout main && git pull --ff-only && bash dell_wrapup.sh
#
# Then copy the bundle's folder with bash copy_to_ssd.sh <folder>, or a second drive's files with bash ssd_to_ssd.sh.
set -uo pipefail
cd "$(dirname "$0")"

b=$(git branch --show-current)
[ "$b" = main ] || { echo "on branch $b, not main: git checkout main && git pull --ff-only, then run this again"; exit 1; }

echo "== 1. ~/.cache"
bash dell_save.sh purge-cache

echo "== 2. files over 10 GB (the bundle is tar archives of about 39 GB, 82 GB in all)"
sudo find / \( -path /proc -o -path /sys -o -path /dev -o -path /run -o -path /snap -o -path /media \
    -o -path "$HOME/.cache" \) -prune -o -type f -size +10G ! -name 'swap*' -printf '%TY-%Tm-%Td %s %p\n' 2> /dev/null |
    sort | numfmt --field=2 --to=iec
echo "Nothing above that looks like the bundle? It is on the 4090 box, a second drive, or Dr. Aryal's computer."
