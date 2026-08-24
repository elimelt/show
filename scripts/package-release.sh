#!/usr/bin/env bash
set -euo pipefail

if [[ $# -ne 1 ]]; then
  echo "usage: $0 VERSION" >&2
  exit 2
fi

release_version="$1"
binary_version="${BINARY_VERSION:-$release_version}"
if [[ ! "$release_version" =~ ^[A-Za-z0-9][A-Za-z0-9._+-]*$ ]]; then
  echo "invalid release version: $release_version" >&2
  exit 2
fi
if [[ ! "$binary_version" =~ ^[A-Za-z0-9][A-Za-z0-9._+-]*$ ]]; then
  echo "invalid binary version: $binary_version" >&2
  exit 2
fi

repo_root="$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)"
dist_dir="$repo_root/dist"
stage_dir="$dist_dir/.stage"

rm -rf "$dist_dir"
mkdir -p "$stage_dir"
trap 'rm -rf "$stage_dir"' EXIT

targets=(
  linux/amd64
  linux/arm64
  darwin/amd64
  darwin/arm64
)

create_archive() {
  local package_name="$1"
  local archive="$dist_dir/$package_name.tar.gz"

  if tar --version 2>/dev/null | head -n 1 | grep -q 'GNU tar'; then
    tar --sort=name \
      --mtime='@0' \
      --owner=0 \
      --group=0 \
      --numeric-owner \
      -C "$stage_dir" -czf "$archive" "$package_name"
  else
    tar -C "$stage_dir" -czf "$archive" "$package_name"
  fi
}

for target in "${targets[@]}"; do
  goos="${target%/*}"
  goarch="${target#*/}"
  package_name="show_${release_version}_${goos}_${goarch}"
  package_dir="$stage_dir/$package_name"

  mkdir -p "$package_dir/share/man/man1"
  (
    cd "$repo_root"
    CGO_ENABLED=0 GOOS="$goos" GOARCH="$goarch" \
      go build -trimpath \
      -ldflags "-s -w -buildid= -X main.version=$binary_version" \
      -o "$package_dir/show" ./cmd/show
  )
  cp "$repo_root/man/show.1" "$package_dir/share/man/man1/show.1"
  cp "$repo_root/LICENSE" "$repo_root/README.md" "$package_dir/"
  create_archive "$package_name"
done

(
  cd "$dist_dir"
  if command -v sha256sum >/dev/null 2>&1; then
    sha256sum show_*.tar.gz > checksums.txt
  elif command -v shasum >/dev/null 2>&1; then
    shasum -a 256 show_*.tar.gz > checksums.txt
  else
    echo "sha256sum or shasum is required" >&2
    exit 1
  fi
)

rm -rf "$stage_dir"
trap - EXIT
