#!/bin/bash
# pictures.sh <name>: takes the pictures out of use.xcresult and attaches them to the pre-release as one zip
set -e
xcrun xcresulttool export attachments --path use.xcresult --output-path out
mkdir -p "$1"
jq -r '.[].attachments[] | [.exportedFileName, .suggestedHumanReadableName] | @tsv' out/manifest.json | while IFS=$'\t' read -r file name; do
  case "$file" in *.png | *.heic | *.jpg | *.jpeg) sips -s format png -Z 1100 "out/$file" --out "$1/${name%%_*}.png" >/dev/null ;; esac
done
ls "$1"
zip -qr "pictures-$1.zip" "$1"
gh release upload ios-latest "pictures-$1.zip" --clobber
