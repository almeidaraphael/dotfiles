#!/bin/bash

# Brightness control script for external monitors using ddcutil
#
# Usage:
#   brightness.sh set <0-100>      apply and persist as the new chosen level
#   brightness.sh dim <0-100>      apply without persisting (idle dimming)
#   brightness.sh up|down [step]   step the persisted level (default step 10)
#   brightness.sh restore          re-apply the persisted level
#   brightness.sh get              print the persisted level
#   brightness.sh <0-100>          alias for `set`
#
# The persisted level lives in Quickshell's config.json, so the Settings ->
# Display slider and this script share a single source of truth. This script
# reads that file directly rather than going through `quickshell ipc`, so a
# login or idle-resume restore still works while Quickshell is restarting or
# hasn't started yet.

set -e

# Configuration
CONFIG_FILE="${XDG_CONFIG_HOME:-$HOME/.config}/quickshell/config.json"
DEFAULT_BRIGHTNESS=100
STEP_FLOOR=5
CACHE_FILE="/tmp/brightness_buses.cache"
LOG_FILE="/tmp/brightness.log"
ENABLE_LOGGING=false
TIMEOUT=5

# Logging function
log() {
    if [ "$ENABLE_LOGGING" = true ]; then
        echo "[$(date '+%Y-%m-%d %H:%M:%S')] $*" >> "$LOG_FILE"
    fi
}

# Read the persisted level, falling back to the default if config.json is
# missing, unreadable, or has no numeric `brightness` key yet.
read_persisted() {
    local value=""
    if command -v jq &> /dev/null && [ -r "$CONFIG_FILE" ]; then
        value="$(jq -r 'if (.brightness | type) == "number" then .brightness else empty end' \
                    "$CONFIG_FILE" 2>/dev/null || true)"
    fi
    if [[ "$value" =~ ^[0-9]+$ ]]; then
        echo "$value"
    else
        echo "$DEFAULT_BRIGHTNESS"
    fi
}

write_persisted() {
    local value="$1"
    if ! command -v jq &> /dev/null; then
        log "WARNING: jq not installed, not persisting brightness"
        return 0
    fi
    if [ ! -f "$CONFIG_FILE" ]; then
        log "WARNING: $CONFIG_FILE missing, not persisting brightness"
        return 0
    fi

    local tmp
    tmp="$(mktemp)"
    if jq --argjson b "$value" '.brightness = $b' "$CONFIG_FILE" > "$tmp"; then
        # Copy over the existing file rather than `mv`-ing the temp file into
        # place: config.json is a stow symlink into the dotfiles repo, and a
        # rename would replace that symlink with a regular file.
        cp "$tmp" "$CONFIG_FILE"
        rm -f "$tmp"
    else
        rm -f "$tmp"
        log "ERROR: failed to write brightness to $CONFIG_FILE"
        return 1
    fi
}

# Best effort: sync a running Quickshell's in-memory level (what the Settings
# slider binds to) and raise the OSD. Failing here is harmless — the file on
# disk stays the source of truth.
#
# Called *before* the ddcutil writes rather than after: setvcp takes a few
# hundred ms per panel, and waiting for it would make the OSD visibly lag the
# keypress compared to the volume one. Trade-off is that a DDC write that then
# fails leaves the in-memory level optimistic while config.json (written only
# on success) stays correct — it self-corrects on the next successful set.
notify_shell() {
    timeout 2 quickshell ipc call brightness handle "$1" &> /dev/null || true
}

clamp_step() {
    local value="$1"
    if [ "$value" -lt "$STEP_FLOOR" ]; then
        # Never let a keybind walk the panels down to black — at that point you
        # can't see the screen well enough to step back up.
        echo "$STEP_FLOOR"
    elif [ "$value" -gt 100 ]; then
        echo 100
    else
        echo "$value"
    fi
}

# Parse the requested action before touching ddcutil, so `get` works on a
# machine with no DDC/CI monitors attached.
PERSIST=false
case "${1:-}" in
    set)
        BRIGHTNESS_VALUE="${2:-}"
        PERSIST=true
        ;;
    dim)
        BRIGHTNESS_VALUE="${2:-}"
        ;;
    restore)
        BRIGHTNESS_VALUE="$(read_persisted)"
        ;;
    get)
        read_persisted
        exit 0
        ;;
    up)
        BRIGHTNESS_VALUE="$(clamp_step $(($(read_persisted) + ${2:-10})))"
        PERSIST=true
        ;;
    down)
        BRIGHTNESS_VALUE="$(clamp_step $(($(read_persisted) - ${2:-10})))"
        PERSIST=true
        ;;
    *)
        BRIGHTNESS_VALUE="${1:-$DEFAULT_BRIGHTNESS}"
        PERSIST=true
        ;;
esac

# Validate brightness value
if ! [[ "$BRIGHTNESS_VALUE" =~ ^[0-9]+$ ]] || [ "$BRIGHTNESS_VALUE" -lt 0 ] || [ "$BRIGHTNESS_VALUE" -gt 100 ]; then
    log "ERROR: Invalid brightness value: $BRIGHTNESS_VALUE (must be 0-100)"
    exit 1
fi

# Check if ddcutil is installed
if ! command -v ddcutil &> /dev/null; then
    log "ERROR: ddcutil is not installed"
    exit 1
fi

# Raise the OSD up front so it tracks the keypress, not the DDC round-trip.
# Only the persisting verbs do this, so idle dimming, login restores and the
# Settings slider stay silent.
if [ "$PERSIST" = true ]; then
    notify_shell "$BRIGHTNESS_VALUE"
fi

# Function to get monitor buses
get_monitor_buses() {
    if [ -f "$CACHE_FILE" ] && [ $(($(date +%s) - $(stat -c %Y "$CACHE_FILE"))) -lt 3600 ]; then
        # Use cached buses if file is less than 1 hour old
        cat "$CACHE_FILE"
    else
        # Detect buses and cache them
        ddcutil detect --brief 2>/dev/null | grep -oP 'I2C bus:\s+/dev/i2c-\K\d+' | tee "$CACHE_FILE"
    fi
}

# Get monitor buses
BUSES=($(get_monitor_buses))

if [ ${#BUSES[@]} -eq 0 ]; then
    log "ERROR: No monitors detected via DDC/CI"
    exit 1
fi

log "Setting brightness to $BRIGHTNESS_VALUE% on ${#BUSES[@]} monitor(s)"

# Set brightness on one monitor, retrying since DDC/CI can be unresponsive
# right after a monitor wakes from DPMS off.
set_brightness_with_retry() {
    local bus="$1"
    local attempt
    for attempt in 1 2 3; do
        if timeout "$TIMEOUT" ddcutil setvcp 10 "$BRIGHTNESS_VALUE" --noverify --bus "$bus" &> /dev/null; then
            log "Bus $bus set on attempt $attempt"
            return 0
        fi
        log "WARNING: Bus $bus attempt $attempt failed, retrying"
        sleep 1
    done
    log "ERROR: Bus $bus failed after 3 attempts"
    return 1
}

# Set brightness on all monitors in parallel
pids=()
for bus in "${BUSES[@]}"; do
    set_brightness_with_retry "$bus" &
    pids+=($!)
done

# Wait for all commands to complete
for pid in "${pids[@]}"; do
    wait "$pid" 2>/dev/null || log "WARNING: bus retry loop for pid $pid still failed"
done

# Persist only after the panels actually took the value, so a failed DDC write
# doesn't leave config.json claiming a level the monitors never reached.
if [ "$PERSIST" = true ]; then
    write_persisted "$BRIGHTNESS_VALUE"
fi

log "Brightness set successfully"
