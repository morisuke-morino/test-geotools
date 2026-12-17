#!/usr/bin/env bash
# [エアギャップ環境で実行]
# build-image.sh で作成したイメージ tar.gz を docker にロードする。
#
# 使い方:
#   .devcontainer/scripts/load-image.sh <image.tar.gz>
set -euo pipefail

if [[ $# -ne 1 ]]; then
  echo "usage: $0 <image.tar.gz>" >&2
  exit 1
fi

ARCHIVE="$1"

if [[ -f "${ARCHIVE}.sha256" ]]; then
  echo "==> checksum"
  ( cd "$(dirname "${ARCHIVE}")" && \
    if command -v sha256sum >/dev/null 2>&1; then sha256sum -c "$(basename "${ARCHIVE}").sha256"; \
    else shasum -a 256 -c "$(basename "${ARCHIVE}").sha256"; fi )
fi

echo "==> docker load"
gunzip -c "${ARCHIVE}" | docker load

docker image ls geotools-airgap-dev
echo
echo "VS Code でリポジトリを開き「Dev Containers: Reopen in Container」を実行してください。"
