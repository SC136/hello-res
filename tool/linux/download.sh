# Verify both cached and freshly downloaded packaging inputs.
download() {
  local file=$1 checksum=$2 url=$3
  if ! echo "$checksum  $file" | sha256sum --check --status 2>/dev/null; then
    curl --fail --location --silent --show-error --retry 3 \
      -H 'Accept: application/octet-stream' "$url" -o "$file.part"
    echo "$checksum  $file.part" | sha256sum --check
    mv "$file.part" "$file"
  fi
}
