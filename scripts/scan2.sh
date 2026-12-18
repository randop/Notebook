#!/usr/bin/env bash
# -*- mode: shell-script; indent-tabs-mode: nil; sh-basic-offset: 4; -*-
# ex: ts=8 sw=4 sts=4 et filetype=sh
#
#  scan2.sh
#
#  Copyright © 2010 — 2026 Randolph Ledesma
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#    http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.
#

# required debian packages:
# sudo apt install -y --no-install-recommends sane-utils imagemagick
#
# or arch packages:
# sudo pacman -Syy sane imagemagick

set -euo pipefail

readonly VERSION="2.0.0"
readonly BUILD="2026-12-18 build 2"
readonly PROG="${0##*/}"

#############################################################################
#
# Options specific to device `pixma:04A91912_4B8E1E':
#  Scan mode:
#    --resolution auto||75|150|300|600|1200|2400|4800dpi [75]
#        Sets the resolution of the scanned image.
#    --mode auto|Color|Gray|48 bits color|16 bits gray|Lineart [Color]
#        Selects the scan mode (e.g., lineart, monochrome, or color).
#    --source Flatbed [Flatbed]
#        Selects the scan source (such as a document-feeder). Set source before
#        mode and resolution. Resets mode and resolution to auto values.
#    --button-controlled[=(yes|no)] [no]
#        When enabled, scan process will not start immediately. To proceed,
#        press "SCAN" button (for MP150) or "COLOR" button (for other models).
#        To cancel, press "GRAY" button.
#  Gamma:
#    --custom-gamma[=(auto|yes|no)] [no]
#        Determines whether a builtin or a custom gamma-table should be used.
#    --gamma-table auto|0..65535,... [inactive]
#        Gamma-correction table with 1024 entries. In color mode this option
#        equally affects the red, green, and blue channels simultaneously (i.e.,
#        it is an intensity gamma table).
#    --gamma auto|0.299988..5 [2.2]
#        Changes intensity of midtones
#  Geometry:
#    -l auto|0..216.069mm [0]
#        Top-left x position of scan area.
#    -t auto|0..297.011mm [0]
#        Top-left y position of scan area.
#    -x auto|0..216.069mm [216.069]
#        Width of scan-area.
#    -y auto|0..297.011mm [297.011]
#        Height of scan-area.
#  Buttons:
#    --button-update
#        Update button state
#  Extras:
#    --threshold auto|0..100% (in steps of 1) [inactive]
#        Select minimum-brightness to get a white point
#    --threshold-curve auto|0..127 (in steps of 1) [inactive]
#        Dynamic threshold curve, from light to dark, normally 50-65
#    --adf-wait auto|0..3600 (in steps of 1) [inactive]
#        When set, the scanner waits upto the specified time in seconds for a
#        new document inserted into the automatic document feeder.
#
#############################################################################

# Defaults: override with environment variables or command-line options.
DEVICE="${SCANNER_DEVICE:-pixma:04A91912_4B8E1E}"
RESOLUTION="${SCANNER_RESOLUTION:-1200}"
MODE="${SCANNER_MODE:-auto}"
OUTDIR="${SCANNER_OUTDIR:-${HOME}/Documents/scans}"
MAX_SCANS="${SCANNER_MAX_SCANS:-5000}"
FLIP=1

# Runtime state
SCANIMAGE=""
IM_CMD=()
PARTFILE=""
C_BLUE=""
C_YELLOW=""
C_RED=""
C_RESET=""

#############################################################################
# Helpers
#############################################################################

setup_colors() {
    if [[ -t 1 && -t 2 && -z "${NO_COLOR:-}" ]]; then
        C_BLUE=$'\e[38;5;111m'
        C_YELLOW=$'\e[33m'
        C_RED=$'\e[31m'
        C_RESET=$'\e[39m'
    fi
}

info() { printf '%s\n' "$*"; }
warn() { printf '%sWARNING:%s %s\n' "${C_YELLOW}" "${C_RESET}" "$*" >&2; }
die() {
    printf '%sERROR:%s %s\n' "${C_RED}" "${C_RESET}" "$*" >&2
    exit 1
}

usage() {
    cat <<EOF
Usage: ${PROG} [options]

Scan pages one at a time from a SANE flatbed scanner into JPEG files.

Options:
  -d DEVICE   SANE device name, or "auto" for the first detected scanner
              (default: ${DEVICE})
  -r DPI      Scan resolution in dpi (default: ${RESOLUTION}). Values the
              scanner does not support are rounded UP to the next supported
              step (e.g. 800 becomes 1200 on a Pixma)
  -m MODE     Scan mode, e.g. auto, Color, Gray (default: ${MODE})
  -o DIR      Output directory (default: ${OUTDIR})
  -n COUNT    Stop after COUNT pages (default: ${MAX_SCANS})
  -F          Do not flip scanned images vertically
  -h          Show this help and exit
  -V          Show version and exit

Environment overrides:
  SCANNER_DEVICE, SCANNER_RESOLUTION, SCANNER_MODE, SCANNER_OUTDIR,
  SCANNER_MAX_SCANS, NO_COLOR

At the prompt, press any key to scan the next page, or q to quit.
EOF
}

cleanup() {
    if [[ -n "${PARTFILE}" ]]; then
        rm -f -- "${PARTFILE}"
    fi
}

on_interrupt() {
    echo >&2
    warn "Interrupted."
    exit 130
}

print_banner() {
    local line
    while IFS= read -r line; do
        printf '%s%s%s\n' "${C_BLUE}" "${line}" "${C_RESET}"
    done <<'BANNER'
 ███████╗  ██████╗  █████╗  ███╗   ██╗ ███╗   ██╗ ███████╗ ██████╗ 
 ██╔════╝ ██╔════╝ ██╔══██╗ ████╗  ██║ ████╗  ██║ ██╔════╝ ██╔══██╗
 ███████╗ ██║      ███████║ ██╔██╗ ██║ ██╔██╗ ██║ █████╗   ██████╔╝
 ╚════██║ ██║      ██╔══██║ ██║╚██╗██║ ██║╚██╗██║ ██╔══╝   ██╔══██╗
 ███████║ ╚██████╗ ██║  ██║ ██║ ╚████║ ██║ ╚████║ ███████╗ ██║  ██║
 ╚══════╝  ╚═════╝ ╚═╝  ╚═╝ ╚═╝  ╚═══╝ ╚═╝  ╚═══╝ ╚══════╝ ╚═╝  ╚═╝
BANNER
    echo
}

#############################################################################
# Setup
#############################################################################

parse_args() {
    local opt
    while getopts ':d:r:m:o:n:FhV' opt; do
        case "${opt}" in
        d) DEVICE="${OPTARG}" ;;
        r) RESOLUTION="${OPTARG}" ;;
        m) MODE="${OPTARG}" ;;
        o) OUTDIR="${OPTARG}" ;;
        n) MAX_SCANS="${OPTARG}" ;;
        F) FLIP=0 ;;
        h)
            usage
            exit 0
            ;;
        V)
            printf '%s %s (%s)\n' "${PROG}" "${VERSION}" "${BUILD}"
            exit 0
            ;;
        :) die "option -${OPTARG} requires an argument" ;;
        *)
            usage >&2
            die "unknown option: -${OPTARG}"
            ;;
        esac
    done
    shift $((OPTIND - 1))
    [[ $# -eq 0 ]] || die "unexpected argument: $1"

    [[ "${RESOLUTION}" =~ ^[0-9]+$ ]] || die "resolution must be a positive integer: ${RESOLUTION}"
    [[ "${MAX_SCANS}" =~ ^[1-9][0-9]*$ ]] || die "count must be a positive integer: ${MAX_SCANS}"
    [[ -n "${DEVICE}" ]] || die "device must not be empty"
}

require_tools() {
    SCANIMAGE="$(command -v scanimage)" ||
        die "scanimage not found; install sane-utils (Debian) or sane (Arch)"

    if ((FLIP)); then
        # ImageMagick 7 provides `magick`; v6 provides `convert`.
        if command -v magick >/dev/null 2>&1; then
            IM_CMD=(magick)
        elif command -v convert >/dev/null 2>&1; then
            IM_CMD=(convert)
        else
            warn "ImageMagick not found; images will not be flipped"
            FLIP=0
        fi
    fi
}

resolve_device() {
    if [[ "${DEVICE}" == "auto" ]]; then
        DEVICE="$("${SCANIMAGE}" -f '%d%n' 2>/dev/null | sed -n '1p')"
        [[ -n "${DEVICE}" ]] || die "no scanner detected"
        info "Using detected device: ${DEVICE}"
    fi
}

# Snap the requested resolution to something the scanner really supports.
# scanimage silently rounds unsupported values (800 -> 600 on a Pixma), which
# can lower quality; here we round UP instead and say so.
resolve_resolution() {
    local help line spec v best="" max=0 lo hi

    help="$("${SCANIMAGE}" -d "${DEVICE}" --help 2>/dev/null)" || return 0
    line="$(grep -m1 -- '--resolution' <<<"${help}")" || return 0

    spec="${line#*--resolution }"
    spec="${spec%% \[*}"
    spec="${spec%dpi}"
    spec="${spec#auto|}"

    if [[ "${spec}" == *'|'* ]]; then
        # Discrete list, e.g. 75|150|300|600|1200|2400|4800
        local -a vals
        IFS='|' read -r -a vals <<<"${spec}"
        for v in "${vals[@]}"; do
            [[ "${v}" =~ ^[0-9]+$ ]] || continue
            ((v > max)) && max="${v}"
            if ((v >= RESOLUTION)) && { [[ -z "${best}" ]] || ((v < best)); }; then
                best="${v}"
            fi
        done
        if [[ -z "${best}" ]]; then
            ((max > 0)) || return 0
            best="${max}"
        fi
    elif [[ "${spec}" =~ ^([0-9]+)\.\.([0-9]+)$ ]]; then
        # Continuous range, e.g. 50..1200
        lo="${BASH_REMATCH[1]}"
        hi="${BASH_REMATCH[2]}"
        best="${RESOLUTION}"
        ((best < lo)) && best="${lo}"
        ((best > hi)) && best="${hi}"
    else
        return 0
    fi

    if ((best != RESOLUTION)); then
        warn "${RESOLUTION} dpi is not supported by this scanner; using ${best} dpi"
        RESOLUTION="${best}"
    fi
}

#############################################################################
# Scanning
#############################################################################

# Scan to a temporary file and move it into place only on success, so an
# aborted or failed scan never leaves a truncated JPEG behind.
scan_page() {
    local dest="$1"
    PARTFILE="${dest}.part"

    if "${SCANIMAGE}" -d "${DEVICE}" -p -v \
        --format=jpeg --gamma=auto --mode="${MODE}" --resolution="${RESOLUTION}" \
        -o "${PARTFILE}"; then
        mv -f -- "${PARTFILE}" "${dest}"
        PARTFILE=""
        return 0
    fi

    rm -f -- "${PARTFILE}"
    PARTFILE=""
    return 1
}

flip_image() {
    local file="$1"
    local tmp="${file}.flip.tmp"

    if "${IM_CMD[@]}" "${file}" -flip "jpeg:${tmp}"; then
        mv -f -- "${tmp}" "${file}"
    else
        rm -f -- "${tmp}"
        return 1
    fi
}

# Returns non-zero when the user wants to stop (q) or stdin is closed.
prompt_continue() {
    local msg="$1" key
    printf '%s' "${msg}"
    if ! IFS= read -r -n 1 -s key; then
        echo
        return 1
    fi
    printf '\n\n'
    [[ "${key}" != [qQ] ]]
}

#############################################################################
# Main
#############################################################################

main() {
    setup_colors
    parse_args "$@"
    require_tools

    trap cleanup EXIT
    trap on_interrupt INT TERM

    print_banner
    info "Image Scanner version ${VERSION} (${BUILD})"
    info "Initializing..."
    echo

    mkdir -p -- "${OUTDIR}"

    "${SCANIMAGE}" -L || warn "could not list scanners"
    echo
    resolve_device
    resolve_resolution

    local now_ts filename dest
    local scanned=0
    now_ts="$(date '+%Y-%m-%dT%H-%M-%S')"

    info "Device:     ${DEVICE}"
    info "Resolution: ${RESOLUTION} dpi"
    info "Mode:       ${MODE}"
    info "Output:     ${OUTDIR}"
    echo

    while ((scanned < MAX_SCANS)); do
        printf -v filename '%s_%05d.jpg' "${now_ts}" "$((scanned + 1))"
        dest="${OUTDIR}/${filename}"
        info "File: ${filename}"

        if scan_page "${dest}"; then
            scanned=$((scanned + 1))
            if ((FLIP)) && ! flip_image "${dest}"; then
                warn "could not flip ${filename}; left as scanned"
            fi
            prompt_continue "Press any key to scan the next page (q to quit): " || break
        else
            warn "scan failed for ${filename}"
            prompt_continue "Press any key to retry (q to quit): " || break
        fi
    done

    info "DONE! ${scanned} page(s) saved to ${OUTDIR}"
}

main "$@"
