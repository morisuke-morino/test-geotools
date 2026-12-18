#!/usr/bin/env bash
# [オンライン環境で実行]
# エアギャップ用 Dev Container イメージをビルドし、tar.gz に書き出す。
#
# 使い方:
#   .devcontainer/scripts/build-image.sh [options]
#
# options:
#   --platform <p>        対象プラットフォーム (default: linux/amd64)
#   --vscode-commit <id>  エアギャップ側 VS Code の commit id
#                         (エアギャップ側で `code --version` の 2 行目)
#                         省略時はこのマシンの `code --version` から取得
#   --no-vscode           VS Code Server を同梱しない
#   --uid <uid> --gid <gid>  コンテナ内ユーザーの UID/GID (default: 1000)
#   --tag <tag>           イメージタグ (default: geotools-airgap-dev:latest)
#   --mvn-args "<args>"   prefetch ビルド時の追加 Maven 引数 (例: "-Pjts")
#   --drop-gt-artifacts   GeoTools 自身の SNAPSHOT (org/geotools) をイメージに含めない
#                         (エアギャップ側では必ずルートで、または -am 付きでビルドすること)
#   --no-verify           ビルド中のオフライン検証 (mvn -o clean install -DskipTests) を省略する
set -euo pipefail

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
REPO_ROOT="$(cd "${SCRIPT_DIR}/../.." && pwd)"
DIST_DIR="${REPO_ROOT}/.devcontainer/dist"

PLATFORM="linux/amd64"
TAG="geotools-airgap-dev:latest"
VSCODE_COMMIT=""
WITH_VSCODE=1
USER_UID=1000
USER_GID=1000
MVN_EXTRA_ARGS=""
KEEP_GEOTOOLS_ARTIFACTS=true
VERIFY_OFFLINE=true

while [[ $# -gt 0 ]]; do
  case "$1" in
    --platform) PLATFORM="$2"; shift 2 ;;
    --vscode-commit) VSCODE_COMMIT="$2"; shift 2 ;;
    --no-vscode) WITH_VSCODE=0; shift ;;
    --uid) USER_UID="$2"; shift 2 ;;
    --gid) USER_GID="$2"; shift 2 ;;
    --tag) TAG="$2"; shift 2 ;;
    --mvn-args) MVN_EXTRA_ARGS="$2"; shift 2 ;;
    --drop-gt-artifacts) KEEP_GEOTOOLS_ARTIFACTS=false; shift ;;
    --no-verify) VERIFY_OFFLINE=false; shift ;;
    -h|--help) sed -n '2,23p' "$0"; exit 0 ;;
    *) echo "unknown option: $1" >&2; exit 1 ;;
  esac
done

if [[ ${WITH_VSCODE} -eq 1 && -z "${VSCODE_COMMIT}" ]]; then
  if command -v code >/dev/null 2>&1; then
    VSCODE_COMMIT="$(code --version | sed -n 2p)"
    echo "VS Code commit (local): ${VSCODE_COMMIT}"
  else
    echo "WARN: code コマンドが見つからないため VS Code Server を同梱しません (--vscode-commit で指定可)" >&2
  fi
fi
[[ ${WITH_VSCODE} -eq 0 ]] && VSCODE_COMMIT=""

echo "==> docker build (${PLATFORM}, ${TAG})"
DOCKER_BUILDKIT=1 docker build \
  --platform "${PLATFORM}" \
  --file "${REPO_ROOT}/.devcontainer/Dockerfile" \
  --target final \
  --build-arg VSCODE_COMMIT="${VSCODE_COMMIT}" \
  --build-arg USER_UID="${USER_UID}" \
  --build-arg USER_GID="${USER_GID}" \
  --build-arg MVN_EXTRA_ARGS="${MVN_EXTRA_ARGS}" \
  --build-arg KEEP_GEOTOOLS_ARTIFACTS="${KEEP_GEOTOOLS_ARTIFACTS}" \
  --build-arg VERIFY_OFFLINE="${VERIFY_OFFLINE}" \
  --tag "${TAG}" \
  --load \
  "${REPO_ROOT}"

mkdir -p "${DIST_DIR}"
SAFE_NAME="$(echo "${TAG}" | tr '/:' '__')"
ARCH_NAME="$(echo "${PLATFORM}" | tr '/' '-')"
OUT="${DIST_DIR}/${SAFE_NAME}-${ARCH_NAME}.tar.gz"

echo "==> docker save -> ${OUT}"
docker save "${TAG}" | gzip -c > "${OUT}"
( cd "${DIST_DIR}" && shasum -a 256 "$(basename "${OUT}")" > "$(basename "${OUT}").sha256" )

cat <<EOF

完了しました。以下をエアギャップ環境へ持ち込んでください:
  ${OUT}
  ${OUT}.sha256
  (リポジトリ本体 一式。.devcontainer/ を含む)

エアギャップ側:
  .devcontainer/scripts/load-image.sh ${OUT#${REPO_ROOT}/}
EOF
