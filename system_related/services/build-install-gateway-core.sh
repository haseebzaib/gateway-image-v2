#!/bin/bash
set -euo pipefail

ROOTFS="${1:?usage: build-install-gateway-core.sh ROOTFS}"

if [ -n "${IGconf_metacrust_services_core_binary:-}" ]; then
  CORE_BINARY="${IGconf_metacrust_services_core_binary}"
  if [[ "${CORE_BINARY}" != /* ]] || [ ! -f "${CORE_BINARY}" ] || [ ! -x "${CORE_BINARY}" ]; then
    echo "Prebuilt gateway_core must be an executable file at an absolute path: ${CORE_BINARY}" >&2
    exit 1
  fi
  install -D -m 0755 "${CORE_BINARY}" "${ROOTFS}/opt/metacrust/gateway_core/gateway-core"
  exit 0
fi

SRCROOT="${SRCROOT:?SRCROOT must point at gateway-image-v2}"
CORE_SRC="${SRCROOT}/../../../metacrust_gateway_v2/gateway_core"

if [ ! -d "${CORE_SRC}" ]; then
  echo "gateway_core source not found: ${CORE_SRC}" >&2
  exit 1
fi

BUILD_ROOT="${ROOTFS}/tmp/gateway-build/gateway_core"
SRC_COPY="${BUILD_ROOT}/src"

cleanup() {
  rm -rf "${BUILD_ROOT}"
}
trap cleanup EXIT

rm -rf "${BUILD_ROOT}"
install -d -m 0755 "${SRC_COPY}"

rsync -a --delete \
  --exclude '.git' \
  --exclude 'build' \
  --exclude 'cmake-build-*' \
  --exclude '.cache' \
  "${CORE_SRC}/" "${SRC_COPY}/"

find "${BUILD_ROOT}" -type d -exec chmod 0777 {} +

# CMake target is named "apps" (see gateway_core/apps/CMakeLists.txt) even
# though the shipped/service-expected binary name is "gateway-core" — rename
# on install below rather than touching the CMake project.
uchroot "${ROOTFS}" bash <<'EOCHROOT'
set -euo pipefail

cmake \
  -S /tmp/gateway-build/gateway_core/src \
  -B /tmp/gateway-build/gateway_core/build \
  -G Ninja \
  -DCMAKE_BUILD_TYPE=RelWithDebInfo

cmake --build /tmp/gateway-build/gateway_core/build --parallel

# Ship a stripped binary, but keep its debug symbols in a separate file next to
# it (linked by .gnu_debuglink). coredumpctl/gdb then show function names and
# source lines for a field crash, without the size cost in the running binary.
BIN="$(find /tmp/gateway-build/gateway_core/build -maxdepth 3 -type f -name apps -perm -u+x | head -n1)"
if [ -n "${BIN}" ]; then
  OUT=/tmp/gateway-build/gateway_core/out
  mkdir -p "${OUT}"
  cp "${BIN}" "${OUT}/gateway-core"
  objcopy --only-keep-debug "${OUT}/gateway-core" "${OUT}/gateway-core.debug"
  strip --strip-debug --strip-unneeded "${OUT}/gateway-core"
  objcopy --add-gnu-debuglink="${OUT}/gateway-core.debug" "${OUT}/gateway-core"
fi
EOCHROOT

OUT_PATH="${BUILD_ROOT}/out"
if [ ! -x "${OUT_PATH}/gateway-core" ]; then
  echo "gateway_core build did not produce an 'apps' executable under ${BUILD_ROOT}/build" >&2
  exit 1
fi

install -D -m 0755 "${OUT_PATH}/gateway-core" "${ROOTFS}/opt/metacrust/gateway_core/gateway-core"
install -D -m 0644 "${OUT_PATH}/gateway-core.debug" "${ROOTFS}/opt/metacrust/gateway_core/gateway-core.debug"
