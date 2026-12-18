#!/bin/bash
#
# Copyright (C) 2016 The CyanogenMod Project
# Copyright (C) 2017 The LineageOS Project
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#      http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.
#

set -e

DEVICE=wt98999
VENDOR=lenovo
DEFAULT_SRC="$HOME/Downloads/system-sign"

# Load extract_utils and do some sanity checks
MY_DIR="${BASH_SOURCE%/*}"
if [[ ! -d "$MY_DIR" ]]; then MY_DIR="$PWD"; fi

CM_ROOT="$MY_DIR"/../../..

HELPER="$CM_ROOT"/vendor/lineage/build/tools/extract_utils.sh
if [ ! -f "$HELPER" ]; then
    echo "Unable to find helper script at $HELPER"
    exit 1
fi
. "$HELPER"

# default to not sanitizing the vendor folder before extraction
clean_vendor=false

while [ "$1" != "" ]; do
    case $1 in
        -p | --path )           shift
                                SRC=$1
                                ;;
        -s | --section )        shift
                                SECTION=$1
                                clean_vendor=false
                                ;;
        -c | --clean-vendor )   clean_vendor=true
                                ;;
    esac
    shift
done

if [ -z "$SRC" ]; then
    SRC="$DEFAULT_SRC"
fi
SRC="${SRC/#\~/$HOME}"

# If a folder was given, look for system.img inside it
if [ -d "$SRC" ] && [ -f "$SRC/system.img" ]; then
    SRC="$SRC/system.img"
fi

STAGING=""
MOUNT_DIR=""
TMP_RAW=""

cleanup() {
    if [ -n "$MOUNT_DIR" ] && mountpoint -q "$MOUNT_DIR"; then
        sudo umount "$MOUNT_DIR"
    fi
    if [ -n "$MOUNT_DIR" ] && [ -d "$MOUNT_DIR" ]; then
        rmdir "$MOUNT_DIR" 2>/dev/null || true
    fi
    if [ -n "$STAGING" ]; then
        rm -rf "$STAGING"
    fi
    if [ -n "$TMP_RAW" ]; then
        rm -f "$TMP_RAW"
    fi
}
trap cleanup EXIT

if [ -f "$SRC" ]; then
    IMG="$SRC"

    # Sparse images (magic 0x3aff26ed, little-endian bytes ed 26 ff 3a) must be converted first
    if [ "$(od -An -tx1 -N4 "$IMG" | tr -d ' ')" = "ed26ff3a" ]; then
        if ! command -v simg2img >/dev/null; then
            echo "simg2img is required for sparse images (install android-sdk-libsparse-utils)"
            exit 1
        fi
        TMP_RAW="$(mktemp -p "$(dirname "$IMG")" system-raw.XXXXXX.img)"
        echo "Converting sparse image to raw..."
        simg2img "$IMG" "$TMP_RAW"
        IMG="$TMP_RAW"
    fi

    MOUNT_DIR="$(mktemp -d "${TMPDIR:-/tmp}/system-mnt.XXXXXX")"
    echo "Mounting $IMG read-only at $MOUNT_DIR (sudo required)..."
    sudo mount -o loop,ro "$IMG" "$MOUNT_DIR"

    # extract_utils expects paths prefixed with system/
    STAGING="$(mktemp -d "${TMPDIR:-/tmp}/system-stage.XXXXXX")"
    ln -s "$MOUNT_DIR" "$STAGING/system"
    SRC="$STAGING"
elif [ ! -d "$SRC" ] && [ "$SRC" != "adb" ]; then
    echo "Source not found: $SRC"
    exit 1
fi

# Initialize the helper
setup_vendor "$DEVICE" "$VENDOR" "$CM_ROOT" false $clean_vendor

extract "$MY_DIR"/proprietary-files.txt "$SRC" "$SECTION"

"$MY_DIR"/setup-makefiles.sh

