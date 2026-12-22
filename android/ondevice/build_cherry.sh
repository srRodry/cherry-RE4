#!/bin/bash
# Build the combined Cherry packer stage from the two shipped source trees.
# Usage: bash android/ondevice/build_cherry.sh <work directory>
# The two translators must remain distinct: Prepare checks their tree digests.
set -euo pipefail
ROOT="$(cd "$(dirname "$0")/../.." && pwd)"
WORK="${1:?usage: build_cherry.sh <work directory>}"
mkdir -p "$WORK"
WORK="$(cd "$WORK" && pwd)"
: "${ANDROID_NDK_HOME:?set ANDROID_NDK_HOME to the Android NDK}"

# Keep the existing Switch 2 stage intact; the S1 Python build also makes its
# native helpers and lz4.frame. Build it separately to avoid replacing the
# Switch 2 JNI library, translator, validator or Python runtime.
zsh "$ROOT/android/ondevice/build.sh" "$WORK" all
S1_WORK="$WORK/s1"
zsh "$ROOT/s1/android/ondevice/build.sh" "$S1_WORK" python
zsh "$ROOT/s1/dm/gfx/tools/dmsh_xlate_android/build.sh" "$S1_WORK/xlate" lib
sh "$ROOT/s1/dm/peanuts/pack_worker/build.sh" "$S1_WORK/stage" "$S1_WORK/py/prefix/include/python3.14"

STAGE="$WORK/stage"
S1_STAGE="$S1_WORK/stage"
cp "$S1_WORK/xlate/lib/libdmsh_xlate.so" "$STAGE/lib/libdmsh_xlate_s1.so"
for lib in libdmsh_spvn.so libdmsh_rwspin.so libunoodle.so; do
    cp "$S1_STAGE/lib/$lib" "$STAGE/lib/$lib"
done
PY_REL=python/lib/python3.14
mkdir -p "$STAGE/python/bin" "$STAGE/$PY_REL/site-packages/lz4/frame"
cp "$S1_STAGE/python/bin/nxpack_worker" "$STAGE/python/bin/"
cp -R "$S1_STAGE/$PY_REL/site-packages/lz4/frame/." "$STAGE/$PY_REL/site-packages/lz4/frame/"
for mod in _nxyaz0 _nxaes; do
    cp "$S1_STAGE/$PY_REL/lib-dynload/$mod.cpython-314-aarch64-linux-android.so" "$STAGE/$PY_REL/lib-dynload/"
done

# Match Gradle's required files and also verify the compiled Python extension.
for path in \
    lib/libpython3.14.so lib/libnxpack.so lib/libzbicdec.so lib/libcra.so \
    lib/libdmsh_xlate.so lib/libSPIRV-Tools-shared.so lib/libdmsh_xlate_s1.so \
    lib/libdmsh_spvn.so lib/libdmsh_rwspin.so lib/libunoodle.so \
    python/bin/nxpack_worker "$PY_REL/os.py" \
    "$PY_REL/site-packages/lz4/frame/__init__.py" \
    "$PY_REL/site-packages/lz4/frame/_frame.cpython-314-aarch64-linux-android.so" \
    "$PY_REL/lib-dynload/_nxyaz0.cpython-314-aarch64-linux-android.so" \
    "$PY_REL/lib-dynload/_nxaes.cpython-314-aarch64-linux-android.so"; do
    if [[ ! -s "$STAGE/$path" ]]; then
        echo "[RED] combined packer stage missing $path" >&2
        exit 1
    fi
done
python3 "$ROOT/dm/gfx/tools/xlate_tree.py" --check-lib "$STAGE/lib/libdmsh_xlate.so"
python3 "$ROOT/s1/dm/gfx/tools/xlate_tree.py" --check-lib "$STAGE/lib/libdmsh_xlate_s1.so"
echo "Combined Cherry packer stage: $STAGE"
