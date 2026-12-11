#!/usr/bin/env bash
# Save everything off the Dell before the A6000s go away (Aryal, 5 December).
#
#     bash dell_save.sh                   # everything below, in order
#     bash dell_save.sh delete-models     # last, once the laptop has the archive: free the disk
#     bash dell_save.sh purge-cache       # or empty all of ~/.cache instead (Aryal, 11 December)
#     bash dell_save.sh usb /media/USB    # optional second copy on a USB drive
#
# 1. compare and publish the per-criterion sweep (results/per-criterion)
# 2. record the model revisions and weight hashes, and the environment, in runs/environment
# 3. archive runs/ to ~/llm-project-runs-<date>.tar.xz and check it
# 4. upload it, split into parts under GitHub's 2 GB limit, as a release of a
#    PRIVATE repo, llm-project-data (made if missing). llm-project is public,
#    so the raw runs never go there.
#
# Run inside tmux and the llm conda env, signed in with gh auth login; the
# upload takes a while. Safe to rerun: a finished archive is only re-checked,
# and parts already uploaded are replaced. runs/ stays on the Dell, so the
# sweep can be resumed once the models are downloaded again at the revisions
# in runs/environment/model-hashes.txt.
set -uo pipefail
cd "$(dirname "$0")"

HUB=${HF_HUB_CACHE:-${HF_HOME:-$HOME/.cache/huggingface}/hub}
ENV=runs/environment
# the archive already made, if any, so a rerun on a later day finds it
OUT=$(ls -t "$HOME"/llm-project-runs-*.tar.xz 2> /dev/null | head -1)
OUT=${OUT:-$HOME/llm-project-runs-$(date +%F).tar.xz}
DAY=$(basename "$OUT" .tar.xz | sed 's/^llm-project-runs-//')
REPO=llm-project-data
TAG=runs-$DAY

running() {
    pgrep -f "vllm_offline.py|vllm_per_criterion.py judge" > /dev/null &&
        { echo "a vLLM job is still running; stop it first"; return 0; }
    return 1
}

signed_in() {
    gh auth status > /dev/null 2>&1 || { echo "sign in first: gh auth login"; return 1; }
}

per_criterion() {
    echo "== the per-criterion sweep"
    bash vllm_per_criterion.sh evaluate && bash vllm_per_criterion.sh publish
}

model_hashes() {   # "<model id> <revision>" for every model in the cache
    local d rev
    for d in "$HUB"/models--*; do
        [ -d "$d" ] || continue
        rev=$(cat "$d/refs/main" 2>/dev/null || ls "$d/snapshots" | tr '\n' ' ')
        echo "$(basename "$d" | sed 's/^models--//; s/--/\//g') $rev"
    done
}

environment() {
    echo "== model hashes and environment -> $ENV"
    mkdir -p "$ENV"
    model_hashes > "$ENV/model-hashes.txt"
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
        # jsonl compresses about tenfold, and the parts need the same room again
        [ "$free" -gt $((need / 2)) ] || { echo "not enough room for the archive and its parts"; return 1; }
        echo "== archiving runs/ -> $OUT"
        tar -I 'xz -T0' -cf "$OUT.part" runs || { echo "tar failed"; rm -f "$OUT.part"; return 1; }
        mv "$OUT.part" "$OUT"
        (cd "$(dirname "$OUT")" && sha256sum "$(basename "$OUT")") > "$OUT.sha256"
    fi
    xz -t -T0 "$OUT" && (cd "$(dirname "$OUT")" && sha256sum -c "$(basename "$OUT").sha256") ||
        { echo "the archive does not check out; delete it and run this again"; return 1; }
    ls -lh "$OUT"
}

upload() {
    local me parts
    me=$(gh api user -q .login) || return 1
    echo "== uploading to $me/$REPO, release $TAG"
    if ! gh repo view "$me/$REPO" > /dev/null 2>&1; then
        gh repo create "$REPO" --private --description "Raw runs from the Dell; private" || return 1
    fi
    [ "$(gh repo view "$me/$REPO" --json visibility -q .visibility)" = PRIVATE ] ||
        { echo "$me/$REPO is not private; not uploading"; return 1; }
    # a release needs a commit to point at
    gh api "repos/$me/$REPO/contents/README.md" > /dev/null 2>&1 ||
        gh api -X PUT "repos/$me/$REPO/contents/README.md" -f message="Add a README" \
            -f content="$(printf 'Raw runs from the Dell, one release per archive.\n\n    cat llm-project-runs-*.tar.xz.part-* > runs.tar.xz && tar -xJf runs.tar.xz\n' | base64 -w0)" \
            > /dev/null || return 1
    rm -f "$OUT".part-*
    split -b 1900M -d -a 2 "$OUT" "$OUT.part-" || return 1
    parts=("$OUT".part-* "$OUT.sha256" "$ENV/model-hashes.txt")
    if gh release view "$TAG" -R "$me/$REPO" > /dev/null 2>&1; then
        gh release upload "$TAG" -R "$me/$REPO" --clobber "${parts[@]}" || return 1
    else
        gh release create "$TAG" -R "$me/$REPO" --title "runs/ on $DAY" \
            --notes "runs/ from abl-workstation2, split into parts. Join with cat, then check against the .sha256." \
            "${parts[@]}" || return 1
    fi
    uploaded || return 1
    rm -f "$OUT".part-*
    echo "uploaded. On the laptop: gh release download $TAG -R $me/$REPO -D runs-$DAY"
}

uploaded() {   # every part is on the release at its full size
    local me want have p
    me=$(gh api user -q .login) || return 1
    want=$(cd "$(dirname "$OUT")" && for p in "$(basename "$OUT")".part-*; do echo "$p $(stat -c %s "$p")"; done)
    have=$(gh release view "$TAG" -R "$me/$REPO" --json assets -q '.assets[] | "\(.name) \(.size)"' | sort)
    if [ -n "$want" ] && [ -z "$(comm -23 <(echo "$want" | sort) <(echo "$have"))" ]; then
        echo "all $(echo "$want" | wc -l) parts are on the release"
        return 0
    fi
    echo "parts missing or short on the release; run this again"
    return 1
}

delete_models() {
    [ -s "$ENV/model-hashes.txt" ] || { echo "no $ENV/model-hashes.txt: run bash dell_save.sh first"; return 1; }
    local me
    me=$(gh api user -q .login) || return 1
    gh release view "$TAG" -R "$me/$REPO" > /dev/null 2>&1 ||
        { echo "no release $TAG on $me/$REPO: run bash dell_save.sh first"; return 1; }
    du -sh "$HUB"/models--*
    echo "Only once the laptop has downloaded the archive and its sha256 checks out."
    read -rp "Type delete to remove these models: " ok
    [ "$ok" = delete ] || { echo "nothing deleted"; return 1; }
    rm -rf "$HUB"/models--*
    df -h "$HOME"
    echo "done. Sign out with: gh auth logout"
}

purge_cache() {   # empty ~/.cache, but only once nothing in it or in runs/ is unrecorded
    local c=$HOME/.cache new list
    [ -d "$c" ] || { echo "no $c: nothing to purge"; return 0; }
    [ -s "$ENV/model-hashes.txt" ] && [ -s "$OUT" ] ||
        { echo "no $ENV/model-hashes.txt or archive: run bash dell_save.sh first"; return 1; }
    new=$(find runs -path "$ENV" -prune -o -type f -newer "$OUT" -print | head)
    [ -z "$new" ] || { printf 'not in %s (newer than it):\n%s\nnothing deleted\n' "$OUT" "$new"; return 1; }
    new=$(comm -13 <(sort -u "$ENV/model-hashes.txt") <(model_hashes | sort -u))
    [ -z "$new" ] || { printf 'models not in model-hashes.txt:\n%s\nnothing deleted\n' "$new"; return 1; }
    # what goes, kept outside ~/.cache: sizes, model revisions, and the sha256 of torch hub weights
    list=$HOME/cache-before-purge-$(date +%F).txt
    {
        echo "# $c on $(hostname), $(date -Iseconds)"
        du -sh "$c"/* "$c"/.[!.]* 2> /dev/null | sort -h
        echo "# Hugging Face models"
        model_hashes
        echo "# torch hub weights"
        find "$c/torch" -type f \( -name '*.pt' -o -name '*.pth' -o -name '*.ckpt' -o -name '*.safetensors' \) \
            -exec sha256sum {} + 2> /dev/null
    } > "$list"
    cat "$list"
    echo "Saved to $list. All of the above goes, the Hugging Face login with it."
    read -rp "Type purge to empty $c: " ok
    [ "$ok" = purge ] || { echo "nothing deleted"; return 1; }
    find "$c" -mindepth 1 -maxdepth 1 -exec rm -rf {} +
    df -h "$HOME"
}

usb() {   # usb <directory on the drive>
    [ -d "${1:-}" ] || { echo "no directory ${1:-}: is the drive mounted? (lsblk)"; return 1; }
    archive || return 1
    echo "== copying to $1"
    cp "$OUT" "$OUT.sha256" "$1/" && sync &&
        (cd "$1" && sha256sum -c "$(basename "$OUT").sha256") &&
        echo "copied and checked: $1/$(basename "$OUT")"
}

case "${1:-all}" in
    all)
        running || { signed_in && per_criterion && environment && archive && upload; } ;;
    delete-models)
        running || { signed_in && delete_models; } ;;
    purge-cache)
        running || purge_cache ;;
    usb)
        usb "${2:-}" ;;
    *)
        echo "usage: bash dell_save.sh [delete-models | purge-cache | usb DIR]"; exit 1 ;;
esac
