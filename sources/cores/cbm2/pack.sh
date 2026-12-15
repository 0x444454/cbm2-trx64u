#!/usr/bin/env bash
# SPDX-License-Identifier: GPL-3.0-or-later
# Package an existing full bitstream; application-only changes need no Vivado.
set -euo pipefail
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd -P)
[[ $# == 1 && -s $1 ]] || { echo 'Usage: cores/cbm2/pack.sh /path/to/cbm2.bit' >&2; exit 2; }
bit=$(realpath -e -- "$1")
out=$(dirname -- "$bit")
cd -- "$root"
# Default to the pinned SDK container (Newlib). Native is explicitly opt-in.
if [[ ${CBM2_PACK_DOCKER:-1} == 0 ]]; then
    command -v riscv32-unknown-elf-g++ >/dev/null || { echo 'Native packaging requires the original RV32/Newlib toolchain' >&2; exit 1; }
    printf '#include <stdio.h>\n#include <reent.h>\n' | riscv32-unknown-elf-g++ -E -x c++ - >/dev/null
    tools/pack_core.sh cbm2 --app-only
else
    source ci/images.env
    command -v docker >/dev/null 2>&1 || { echo 'Packaging requires Docker' >&2; exit 1; }
    docker run --rm -u "$(id -u):$(id -g)" -v "$root:$root" -w "$root" "$BUILD_IMAGE" \
        bash tools/pack_core.sh cbm2 --app-only
fi
version=$(python3 -c 'import tomllib; print(tomllib.load(open("cores/cbm2/core.toml", "rb"))["version"])')
sdk=$(python3 tools/sdk_pin.py --path)
python3 "$sdk/tools/cor_pack.py" pack-large -o "$out/cbm2.cor" --id cbm2 --name CBM-II --version "$version" \
    --bit "$bit" --app build/cbm2/app/app.bin --heap 0 \
    --sizes cores/cbm2/app/sdk.toml --desc cores/cbm2/app/desc.toml --toml-a cores/cbm2/app/gateware.toml \
    --icon cores/cbm2/logo/icon.rgb565 --short CBM2
python3 "$sdk/tools/cor_pack.py" check "$out/cbm2.cor"
printf 'Core package: %s/cbm2.cor\n' "$out"
