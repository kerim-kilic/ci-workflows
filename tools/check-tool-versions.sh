#!/usr/bin/env bash
# Checks that the reusable workflows use the tool versions in tools/<tool>/Dockerfile (container images) and
# tools/<tool>/requirements.txt (Python packages).
#
# The workflows can't read those files at run time (a caller only checks out its own repository), so each version is
# written in two places. Dependabot bumps the file in tools/; this check then fails until the workflow says the same.
# Run from the repository root.
set -euo pipefail

workflows=(.github/workflows/terraform.yml .github/workflows/repo-checks.yml .github/workflows/secrets.yml
  .github/workflows/ansible.yml)
status=0

for dockerfile in tools/*/Dockerfile; do
  tool=$(basename "$(dirname "$dockerfile")")
  image_ref=$(sed -n 's/^FROM[[:space:]]\{1,\}\([^[:space:]]*\).*/\1/p' "$dockerfile" | head -n 1)
  if [ -z "$image_ref" ]; then
    echo "::error file=$dockerfile::No FROM line found."
    status=1
    continue
  fi
  image=${image_ref%:*}
  tag=${image_ref##*:}

  if [ "$tool" = "tflint" ]; then
    # Installed by setup-tflint, so the workflow names the version, not the image.
    pattern='tflint_version: [^[:space:]]+'
    expected="tflint_version: $tag"
  else
    escaped=$(printf '%s' "$image" | sed 's/[][\.*^$/]/\\&/g')
    pattern="${escaped}:[^[:space:]\"']+"
    expected=$image_ref
  fi

  # A workflow may pull a Docker Hub image through Google's mirror (mirror.gcr.io/<image>), while the Dockerfile keeps
  # the Docker Hub name so Dependabot can see new tags (the mirror lists none). Both name the same image.
  found=$(grep -ohE "(mirror\.gcr\.io/)?$pattern" "${workflows[@]}" | sed 's#^mirror\.gcr\.io/##' | sort -u || true)
  if [ -z "$found" ]; then
    echo "::error file=$dockerfile::$tool isn't used in ${workflows[*]}. Remove $dockerfile or use the tool."
    status=1
  elif [ "$found" != "$expected" ]; then
    echo "::error file=$dockerfile::$tool: $dockerfile has '$expected', the workflows have '$(echo "$found" | paste -sd ' ')'. Make them match."
    status=1
  else
    echo "$tool: $expected"
  fi
done

# Python packages, installed with pip in the workflow: "name==version" must appear there exactly as pinned here.
for requirements in tools/*/requirements.txt; do
  [ -e "$requirements" ] || continue
  tool=$(basename "$(dirname "$requirements")")
  pin=$(grep -E '^[A-Za-z0-9._-]+==[^[:space:]]+' "$requirements" | head -n 1 || true)
  if [ -z "$pin" ]; then
    echo "::error file=$requirements::No name==version pin found."
    status=1
    continue
  fi
  package=${pin%%==*}

  escaped=$(printf '%s' "$package" | sed 's/[][\.*^$/]/\\&/g')
  found=$(grep -ohE "(^|[[:space:]\"'])${escaped}==[^[:space:]\"']+" "${workflows[@]}" | sed -E "s/^[[:space:]\"']//" | sort -u || true)
  if [ -z "$found" ]; then
    echo "::error file=$requirements::$tool isn't used in ${workflows[*]}. Remove $requirements or use the tool."
    status=1
  elif [ "$found" != "$pin" ]; then
    echo "::error file=$requirements::$tool: $requirements has '$pin', the workflows have '$(echo "$found" | paste -sd ' ')'. Make them match."
    status=1
  else
    echo "$tool: $pin"
  fi
done

exit "$status"
