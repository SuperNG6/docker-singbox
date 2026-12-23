#!/usr/bin/env bash
set -euo pipefail
: "${DIGEST_DIR:?}" "${DOCKER_IMAGE:?}" "${GHCR_IMAGE:?}" "${VERSION:?}" "${CHANNEL:?}"
die() { echo "$*" >&2; exit 1; }
[[ "${#VERSION}" -le 128 && "$VERSION" =~ ^v[0-9][a-zA-Z0-9._-]*$ ]] || die "Invalid version tag"
case "$CHANNEL" in latest) track=stable ;; dev) track=pre ;; *) die "Invalid channel" ;; esac
[[ -d "$DIGEST_DIR" && ! -L "$DIGEST_DIR" ]] || die "Digest directory missing or invalid"
shopt -s nullglob dotglob
platforms=(linux/amd64 linux/amd64/v2 linux/amd64/v3 linux/arm/v7 linux/arm64 linux/ppc64le linux/s390x)
dirs=("$DIGEST_DIR"/*)
[[ ${#dirs[@]} -eq ${#platforms[@]} ]] || die "Expected seven platform artifacts; got ${#dirs[@]}"
tmp=$(mktemp -d)
trap 'rm -rf -- "$tmp"' EXIT
declare -A seen=()
digests=()
# Retain artifact directory names so that a valid digest in the wrong platform slot cannot pass.
for platform in "${platforms[@]}"; do
  dir="$DIGEST_DIR/digests-$track-${platform//\//-}"
  [[ -d "$dir" && ! -L "$dir" ]] || die "Missing platform artifact: $platform"
  files=("$dir"/*)
  [[ ${#files[@]} -eq 1 ]] || die "Expected exactly one digest in $platform"
  name=${files[0]##*/}
  [[ -f "${files[0]}" && ! -L "${files[0]}" && "$name" =~ ^[0-9a-f]{64}$ ]] || die "Invalid digest file in $platform"
  [[ ! ${seen[$name]+x} ]] || die "Duplicate build digest in $platform"
  seen[$name]=1
  digests+=("sha256:$name")
  printf '%s\tsha256:%s\n' "$platform" "$name" >> "$tmp/pairs.tsv"
done
expected=$(jq -Rn '[inputs | split("\t") | {key:.[0],value:.[1]}] | from_entries' < "$tmp/pairs.tsv")
validate_index() {
  jq -se --argjson expected "$expected" '
    def platform:
      .platform as $p |
      ($p.os + "/" + $p.architecture) as $base |
      if ($p.variant // "") == "" or ($base == "linux/amd64" and $p.variant == "v1") or ($base == "linux/arm64" and $p.variant == "v8")
      then $base else $base + "/" + $p.variant end;
    length == 1 and (.[0] |
      .schemaVersion == 2 and
      (.mediaType == "application/vnd.oci.image.index.v1+json" or .mediaType == "application/vnd.docker.distribution.manifest.list.v2+json") and
      (.manifests | type == "array" and length == ($expected | length)) and
      ([.manifests[] | {key:platform,value:.digest}] | from_entries) == $expected)
  ' "$1" >/dev/null || die "Unexpected index or platform-to-digest mapping: $1"
}
sources_for() {
  local image="$1" digest
  sources=()
  for digest in "${digests[@]}"; do sources+=("$image@$digest"); done
}
# Preflight both registries before touching version or floating tags.
images=("$DOCKER_IMAGE" "$GHCR_IMAGE")
for i in 0 1; do
  sources_for "${images[i]}"
  docker buildx imagetools create --dry-run "${sources[@]}" > "$tmp/preview-$i.json"
  validate_index "$tmp/preview-$i.json"
  jq -Sc . "$tmp/preview-$i.json" > "$tmp/preview-$i.canonical"
done
cmp -s "$tmp/preview-0.canonical" "$tmp/preview-1.canonical" || die "Registry previews differ"
for i in 0 1; do
  image=${images[i]}
  sources_for "$image"
  docker buildx imagetools create --tag "$image:$VERSION" --tag "$image:$CHANNEL" "${sources[@]}"
done
# Each tag must match the validated dry-run; all four published indexes must also be byte-identical.
for i in 0 1; do
  image=${images[i]}
  for tag in "$VERSION" "$CHANNEL"; do
    file="$tmp/$i-$tag.json"
    docker buildx imagetools inspect --raw "$image:$tag" > "$file"
    validate_index "$file"
    jq -Sc . "$file" > "$tmp/current.canonical"
    cmp -s "$tmp/preview-$i.canonical" "$tmp/current.canonical" || die "Published index differs from preview: $image:$tag"
    cmp -s "$tmp/0-$VERSION.json" "$file" || die "Published raw indexes differ: $image:$tag"
  done
done
echo "Verified seven platform/digest pairs and all four tags: $VERSION, $CHANNEL"
