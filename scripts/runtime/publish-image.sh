#!/usr/bin/env bash
set -euo pipefail

target=${1:?usage: publish-image.sh <registry-ref> <build-digest> [expected-tag]}
index=${2:?missing build digest}
layout="$RUNNER_TEMP/iib"
blobs="$layout/blobs/sha256"
source_ref="oci:$layout"

# BuildKit stores the runnable manifest and its provenance in the same index.
test "$(jq -er '.manifests[].digest' "$layout/index.json")" = "$index"
image=$(jq -er '.manifests[] | select(.platform.os == "linux" and .platform.architecture == "amd64") | .digest' "$blobs/${index#sha256:}")
attestation=$(jq -er --arg image "$image" '
  .manifests[] | select(.annotations["vnd.docker.reference.digest"] == $image)
  | .digest' "$blobs/${index#sha256:}")
provenance=$(jq -er '.layers[] | select(.annotations["in-toto.io/predicate-type"]
  | startswith("https://slsa.dev/provenance/")) | .digest' "$blobs/${attestation#sha256:}")
jq -e --arg hash "${image#sha256:}" '
  (.predicateType | startswith("https://slsa.dev/provenance/")) and
  any(.subject[]; .digest.sha256 == $hash)' "$blobs/${provenance#sha256:}" >/dev/null
echo "Verified provenance $provenance for $image in index $index"

# The config digest covers the runtime configuration and the ordered layer hashes.
skopeo copy "$source_ref" docker-daemon:iib-smoke:local
config=$(jq -er '.config.digest' "$blobs/${image#sha256:}")
skopeo inspect --config --raw docker-daemon:iib-smoke:local | sha256sum -c <(echo "${config#sha256:}  -")
sh scripts/runtime/verify-image.sh iib-smoke:local "${3:-}"

# Publish from the original layout, never from the daemon's single-platform copy.
skopeo copy --all --preserve-digests "$source_ref" "docker://$target"
skopeo inspect --raw "docker://$target" | sha256sum -c <(echo "${index#sha256:}  -")
echo "Verified published $target at $index with provenance $provenance"
