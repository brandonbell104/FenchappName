#!/usr/bin/env bash
# Downloads the open data the word list is built from into tools/sources (not committed).
#   Lexique 3.83  (CC BY-SA 4.0)  via the pylexique package on PyPI
#   Tatoeba pairs (CC BY 2.0 FR)  via a GitHub mirror of the manythings.org export
#   Fluent Emoji  (MIT)           via @lobehub/fluent-emoji-3d on npm
set -euo pipefail
cd "$(dirname "$0")"; mkdir -p sources && cd sources

if [ ! -f Lexique383.txt ]; then
  tmp="$(mktemp -d)"
  pip download --quiet --no-deps -d "$tmp" pylexique==1.5.1
  unzip -qo -j "$tmp"/*.whl 'pylexique/Lexique383/Lexique383.txt' -d .
  rm -rf "$tmp"
fi
if [ ! -f fra.txt ]; then
  tmp="$(mktemp -d)"
  git clone -q --depth 1 https://github.com/franciscomendez114/french-english-translation-transformer "$tmp/r"
  cp "$tmp/r/data/fra.txt" .
  rm -rf "$tmp"
fi
if [ ! -d emoji ]; then
  mkdir emoji
  curl -fsSL https://registry.npmjs.org/@lobehub/fluent-emoji-3d/-/fluent-emoji-3d-1.1.0.tgz | tar xz -C emoji --strip-components=2 package/assets
fi
ls | head; echo "Sources ready."
