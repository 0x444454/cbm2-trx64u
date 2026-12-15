#!/usr/bin/env bash
# Select and protect a raw synthesis DCP, then invoke the original full build.
set -euo pipefail
core_dir=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")" && pwd -P)
root=$(cd -- "$core_dir/../.." && pwd -P)
if (( $# > 1 )) || [[ ${1:-} == -* ]]; then
    echo 'Usage: ./cores/cbm2/build.sh --resume [path/to/cbm2_post_synth_raw.dcp]' >&2
    exit 2
fi
# Relative explicit paths are resolved against the invoking directory.
# Select only patch-03 raw DCPs, never routed/partial/static host DCPs.
selected=$(python3 - "$root" "${1:-}" <<'PY'
from pathlib import Path
import sys, zipfile
root = Path(sys.argv[1]); arg = sys.argv[2]
name = 'cbm2_post_synth_raw.dcp'
if arg:
    paths = [Path(arg).expanduser().resolve()]
    if paths[0].name != name:
        sys.exit(f'Resume requires a raw patch-03 checkpoint named {name}')
else:
    paths = sorted((root/'build/cbm2/runs').rglob(name),
                   key=lambda p:p.stat().st_mtime_ns, reverse=True)
for p in paths:
    if p.is_file() and zipfile.is_zipfile(p):
        print(p.resolve()); break
else:
    sys.exit('No usable raw synthesis checkpoint found; run --synth-only first or provide its explicit path.')
PY
)
# The build may recreate its stage or clean old runs. Keep an independent
# copy outside build/ for the lifetime of this invocation.
resume_dir=$(mktemp -d "${TMPDIR:-/tmp}/cbm2-resume.XXXXXXXX")
trap 'rm -rf -- "$resume_dir"' EXIT
export CBM2_RESUME_DCP="$resume_dir/cbm2_post_synth_raw.dcp"
cp -- "$selected" "$CBM2_RESUME_DCP"
python3 - "$CBM2_RESUME_DCP" <<'PY'
import sys, zipfile
with zipfile.ZipFile(sys.argv[1]) as z:
    bad = z.testzip()
    if bad is not None:
        sys.exit(f'Corrupt DCP member: {bad}')
    if not z.namelist():
        sys.exit('Empty DCP')
PY
printf 'CBM2: resume checkpoint: %s\n' "$selected"
printf 'CBM2: use only with unchanged HDL, ROMs, constraints, FPGA target and Vivado version.\n'
cd -- "$root"
# No --synth-only: continue to normal implementation/bitstream generation.
# Do not exec: the EXIT trap must remove our private copy afterwards.
bash "$core_dir/build.sh"
