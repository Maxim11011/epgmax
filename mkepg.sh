#!/bin/bash
set -e

: "${EPGX_URL_API:?Set the EPGX_URL_API environment variable (for GitHub Actions, map it from the repository secret)}"

# Build each download URL from the base URL in EPGX_URL_API and the path in ch2.txt.
# If ch2.txt still contains full URLs, keep only their path and replace the host
# with EPGX_URL_API.
url_list=$(mktemp)
trap 'rm -f "$url_list"' EXIT
while IFS= read -r entry || [ -n "$entry" ]; do
    entry=${entry%$'\r'}
    [ -z "$entry" ] && continue
    case "$entry" in
        http://*://*) path=${entry#*://}; path=${path#*/} ;;
        https://*) path=${entry#https://}; path=${path#*/} ;;
        /*) path=${entry#/} ;;
        *) path=$entry ;;
    esac
    [ -z "$path" ] && continue
    printf '%s/%s\n' "${EPGX_URL_API%/}" "${path#/}" >> "$url_list"
done < ch2.txt

wget --no-check-certificate --header="Accept-encoding: gzip" -i "$url_list"

# Rename all .json files to .json.gz
for file in *.json; do
    if [ -f "$file" ]; then
        mv "$file" "${file%.json}.json.gz"
    fi
done

# Decompress all .json.gz files
for file in *.json.gz; do
    if [ -f "$file" ]; then
        gunzip -f "$file"
    fi
done

if [ -e channels.xml ]; then
    echo "File for channels exists, skipping..."
else
    echo "File for channels does not exist, creating..."
    for f in ./*.json; do
        echo "Processing $f file for channel..."
        jq -r -f channels.jq "$f" >> channels.xml
    done
fi

if [ -e ./prog.xml ]; then
    rm ./prog.xml
fi
for f in ./*.json; do
    echo "Processing $f file for programme..."
    jq -r -f prog.jq "$f" | awk -f prog.awk >> prog.xml
done
echo '<?xml version="1.0" encoding="utf-8" ?>' > epg.xml
echo '<!DOCTYPE tv SYSTEM "xmltv.dtd">' >> epg.xml
echo '<tv generator-info-name="Vladimir">' >> epg.xml
cat channels.xml >> epg.xml
cat prog.xml >> epg.xml
echo '</tv>' >> epg.xml
