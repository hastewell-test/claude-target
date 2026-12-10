#!/bin/bash
# E2E (test only): builds the image of a dev container with the real build script of company-workflow-blocks, on this
# runner's Docker, and checks that the built image is the given image plus one layer that holds only our folder.
set -euo pipefail

build_script=${1:?}
image=${2:?}
version=${3:?}
folder=/opt/pinned-claude-code
failures=0

fail() {
  echo "::error::$image: $*"
  failures=$((failures + 1))
}

listing_of() {
  local container
  container=$(docker create "$1" /none)
  docker export "$container" | tar --list --verbose --numeric-owner --file - | awk '{ $4 = ""; $5 = ""; print }' | sort
  docker rm "$container" > /dev/null
}

docker pull --quiet "$image" > /dev/null
echo "Image $image: $(docker image inspect --format '{{index .RepoDigests 0}} {{.Os}}/{{.Architecture}} user={{.Config.User}}' "$image")"

start=$(date +%s)
built_json=$(bash "$build_script" docker "$image" "$version")
echo "First build took $(( $(date +%s) - start )) s; result $built_json"
built=$(jq --raw-output .image <<< "$built_json")

start=$(date +%s)
second_json=$(bash "$build_script" docker "$image" "$version" 2> second-build.log)
echo "Second build took $(( $(date +%s) - start )) s; CACHED steps: $(grep --count ' CACHED' second-build.log || true)"
[[ $second_json == "$built_json" ]] || fail "second build gave $second_json"

base_layers=$(docker image inspect --format '{{json .RootFS.Layers}}' "$image")
built_layers=$(docker image inspect --format '{{json .RootFS.Layers}}' "$built")
if [[ $(jq --compact-output '.[:-1]' <<< "$built_layers") != "$(jq --compact-output . <<< "$base_layers")" ]]; then
  fail "the built image's layers do not start with the given image's layers"
fi
echo "Layers: given $(jq length <<< "$base_layers"), built $(jq length <<< "$built_layers")"
[[ $(jq length <<< "$built_layers") == $(( $(jq length <<< "$base_layers") + 1 )) ]] || fail "more than one layer added"

# Equal in meaning: the legacy Image field (empty from BuildKit) and an empty entrypoint list or none.
config_in_meaning='del(.Image) | if .Entrypoint == [] then .Entrypoint = null else . end'
base_config=$(docker image inspect --format '{{json .Config}}' "$image" | jq --sort-keys "$config_in_meaning")
built_config=$(docker image inspect --format '{{json .Config}}' "$built" | jq --sort-keys "$config_in_meaning")
if [[ $base_config != "$built_config" ]]; then
  fail "the image configuration changed"
  diff <(echo "$base_config") <(echo "$built_config") || true
fi
# Equal in meaning: arm64 with variant v8 or with none (v8 is arm64's default variant).
platform_in_meaning() {
  docker image inspect --format '{{.Os}}/{{.Architecture}}{{with .Variant}}/{{.}}{{end}}' "$1" | sed 's#^linux/arm64/v8$#linux/arm64#'
}
echo "Platform: given $(docker image inspect --format '{{.Os}}/{{.Architecture}} variant={{.Variant}}' "$image"), built $(docker image inspect --format '{{.Os}}/{{.Architecture}} variant={{.Variant}}' "$built")"
[[ $(platform_in_meaning "$image") == $(platform_in_meaning "$built") ]] || fail "the platform changed"

listing_of "$image" > base-listing.txt
listing_of "$built" > built-listing.txt
other_changes=$(diff base-listing.txt built-listing.txt | grep '^[<>]' | grep -v " ${folder#/}/" | grep -v " opt/\$" || true)
if [[ -n $other_changes ]]; then
  fail "files outside $folder differ"
  echo "$other_changes" | head -40
fi
echo "Files added under $folder: $(grep -c " ${folder#/}/" built-listing.txt)"
grep " ${folder#/}/" built-listing.txt | grep -v "/lib/node_modules/.*/node_modules/\|/vendor/" | head -20

user=$(docker image inspect --format '{{.Config.User}}' "$image")
reported=$(docker run --rm --network none --entrypoint "$folder/bin/claude" --env DISABLE_UPDATES=1 "$built" --version)
echo "claude --version as the image's user (${user:-root by default}): $reported"
[[ $reported == "$version (Claude Code)" ]] || fail "Claude Code reports $reported"
bash_report=$(docker run --rm --network none --entrypoint "$folder/shell/bash" "$built" -c \
  'echo "$BASH_VERSION $MACHTYPE"; for p in bash zsh; do command -v $p || echo "no $p on the path"; done')
echo "Our bash in the built image: $bash_report"

if (( failures > 0 )); then
  exit 1
fi
echo "PASS $image"
