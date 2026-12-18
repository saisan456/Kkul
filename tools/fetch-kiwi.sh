#!/bin/zsh
# Fetches Kiwi (the Korean morphological analyzer, github.com/bab2min/Kiwi) for building Kkul:
# the official Kiwi.xcframework, pinned to one release and checked against its SHA-256.
# The model is not bundled: Kkul downloads it when someone picks Kiwi. --model also fetches the
# model into Vendor/ for tests and the self-test.
set -eu
here="${0:A:h}/.."
version=v0.24.1
framework_sha=450236d499ed150d39deded4ec1676b607dcd8bfe111806cb9a8b450870f1384
model_sha=50d163e1af817444ef21f7ec5ea07ef69fb347282d57a6b49260f2039d4dc346
vendor="$here/Vendor"
mkdir -p "$vendor"

fetch() { # url sha out
  local tmp="$3.download"
  curl -fsSL "$1" -o "$tmp"
  local got=$(shasum -a 256 "$tmp" | cut -d' ' -f1)
  if [[ "$got" != "$2" ]]; then rm -f "$tmp"; echo "fetch-kiwi: checksum mismatch for $1" >&2; exit 1; fi
  mv "$tmp" "$3"
}

if [[ ! -d "$vendor/Kiwi.xcframework" ]]; then
  echo "fetch-kiwi: downloading Kiwi.xcframework $version"
  fetch "https://github.com/bab2min/Kiwi/releases/download/$version/Kiwi.xcframework.zip" $framework_sha "$vendor/Kiwi.xcframework.zip"
  (cd "$vendor" && ditto -x -k Kiwi.xcframework.zip . && rm Kiwi.xcframework.zip)
fi

if [[ " $* " == *" --model "* && ! -d "$vendor/kiwi-model" ]]; then
  echo "fetch-kiwi: downloading the base model $version"
  fetch "https://github.com/bab2min/Kiwi/releases/download/$version/kiwi_model_${version}_base.tgz" $model_sha "$vendor/kiwi-model.tgz"
  mkdir -p "$vendor/kiwi-model.tmp"
  tar -xzf "$vendor/kiwi-model.tgz" -C "$vendor/kiwi-model.tmp"
  rm "$vendor/kiwi-model.tgz"
  # The archive holds models/base/...; keep just the model folder.
  model_dir=$(dirname "$(find "$vendor/kiwi-model.tmp" -name 'sj.morph' -o -name '*.mdl' | head -1)")
  mv "$model_dir" "$vendor/kiwi-model"
  rm -rf "$vendor/kiwi-model.tmp"
fi
