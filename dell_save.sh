#!/usr/bin/env bash
# Save everything off the Dell before the A6000s go away (Aryal, 5 December):
# the model hashes and environment, then one archive of runs/, checked.
#
#     bash dell_save.sh                     # hashes + environment, archive, verify
#     bash dell_save.sh /media/USB          # the same, then copy to that drive and check the copy
#     bash dell_save.sh delete-models       # once the archive is safely copied: free the disk
#
# Stop the per-criterion sweep first (Ctrl-C), then bash vllm_per_criterion.sh
# evaluate and publish. The repo is public, so the archive goes to Drive or a
# USB drive, never GitHub. runs/ stays on the Dell, so the sweep can resume once
# the models are downloaded again at the revisions in model-hashes.txt.
set -uo pipefail
cd "$(dirname "$0")"

HUB=${HF_HUB_CACHE:-${HF_HOME:-$HOME/.cache/huggingface}/hub}
ENV=runs/environment
DAY=$(date +%F)
OUT=$HOME/llm-project-runs-$DAY.tar.xz

running() {
    pgrep -f "vllm_offline.py|vllm_per_criterion.py judge" > /dev/null &&
        { echo "a vLLM job is still running; stop it first"; return 0; }
    return 1
}

environment() {
    echo "== model hashes and environment -> $ENV"
    mkdir -p "$ENV"
    local d rev
    for d in "$HUB"/models--*; do
        [ -d "$d" ] || continue
        rev=$(cat "$d/refs/main" 2>/dev/null || ls "$d/snapshots" | tr '\n' ' ')
        echo "$(basename "$d" | sed 's/^models--//; s/--/\//g') $rev"
    done > "$ENV/model-hashes.txt"
    # each weight file links to a blob named by its sha256
    ls -lR "$HUB"/models--*/snapshots > "$ENV/model-files.txt" 2>&1
    pip freeze > "$ENV/pip-freeze.txt" 2>&1
    conda env export > "$ENV/conda-llm.yml" 2>&1
    nvidia-smi > "$ENV/nvidia-smi.txt" 2>&1
    { git log -1 --format='%H %s'; git branch --show-current; git status --short; } > "$ENV/git-head.txt"
    cp vllm-engine.json throughput-*.jsonl "$ENV/" 2>/dev/null
    cat "$ENV/model-hashes.txt"
}

archive() {
    if [ -s "$OUT" ] && [ -s "$OUT.sha256" ]; then
        echo "== $OUT already made; checking it"
    else
        local need free
        need=$(du -sk runs | cut -f1)
        free=$(df -k --output=avail "$HOME" | tail -1)
        echo "== runs/ is $((need / 1048576)) GB, $((free / 1048576)) GB free"
        # jsonl compresses about tenfold; ask for a third to be safe
        [ "$free" -gt $((need / 3)) ] ||
            { echo "not enough room for the archive: delete-models first only if runs/ is copied some other way"; return 1; }
        echo "== archiving runs/ -> $OUT"
        tar -I 'xz -T0' -cf "$OUT.part" runs || { echo "tar failed"; rm -f "$OUT.part"; return 1; }
        mv "$OUT.part" "$OUT"
        (cd "$(dirname "$OUT")" && sha256sum "$(basename "$OUT")") > "$OUT.sha256"
    fi
    xz -t -T0 "$OUT" && (cd "$(dirname "$OUT")" && sha256sum -c "$(basename "$OUT").sha256") ||
        { echo "the archive does not check out; delete it and run this again"; return 1; }
    ls -lh "$OUT"
}

copy() {   # copy <directory on the drive>
    [ -d "$1" ] || { echo "no directory $1: is the drive mounted? (lsblk)"; return 1; }
    echo "== copying to $1"
    cp "$OUT" "$OUT.sha256" "$1/" && sync &&
        (cd "$1" && sha256sum -c "$(basename "$OUT").sha256") &&
        echo "copied and checked: $1/$(basename "$OUT")"
}

delete_models() {
    [ -s "$ENV/model-hashes.txt" ] || { echo "no $ENV/model-hashes.txt: run bash dell_save.sh first"; return 1; }
    ls "$HOME"/llm-project-runs-*.tar.xz > /dev/null 2>&1 || { echo "no archive in $HOME: run bash dell_save.sh first"; return 1; }
    du -sh "$HUB"/models--*
    echo "Only if the archive is copied to Drive or a USB drive and checked."
    read -rp "Type delete to remove these models: " ok
    [ "$ok" = delete ] || { echo "nothing deleted"; return 1; }
    rm -rf "$HUB"/models--*
    df -h "$HOME"
}

case "${1:-}" in
    delete-models)
        running || delete_models ;;
    "")
        running || { environment && archive && echo "now upload $OUT and $OUT.sha256 to Drive, or rerun with a USB path"; } ;;
    *)
        running || { environment && archive && copy "$1"; } ;;
esac
