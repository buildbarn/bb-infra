#!/usr/bin/env bash
set -euo pipefail

ref="refs/ci/${CI_REF_NAME:?Set CI_REF_NAME to the name under refs/ci}"
git check-ref-format "${ref}"
ref_path="$(python3 -c 'import sys, urllib.parse; print(urllib.parse.quote(sys.argv[1]))' "${ref#refs/}")"

# Default app ID from https://github.com/settings/apps/changes-sh
app_id="$(buildkite-agent secret get changes_github_app_id 2>/dev/null || true)"
app_id="${app_id:-5292389}"
if ! app_key="$(buildkite-agent secret get changes_github_app_private_key 2>/dev/null)"; then
  echo "Skipping ref update: Changes.sh GitHub App private key is not configured."
  exit 0
fi

repo="${BUILDKITE_REPO#https://github.com/}"
repo="${repo%.git}"
repo_name="${repo##*/}"
temp_dir="$(mktemp -d)"
trap 'rm -rf "${temp_dir}"' EXIT
chmod 700 "${temp_dir}"
printf '%s\n' "${app_key}" > "${temp_dir}/app.pem"
chmod 600 "${temp_dir}/app.pem"
unset app_key

now="$(date +%s)"
issued_at="$((${now} - 60))"
expires_at="$((${now} + 540))"
header_b64="$(printf '%s' '{"alg":"RS256","typ":"JWT"}' | openssl base64 -A | tr '+/' '-_' | tr -d '=')"
payload_b64="$(printf '{"iat":%s,"exp":%s,"iss":"%s"}' \
  "${issued_at}" "${expires_at}" "${app_id}" | openssl base64 -A | tr '+/' '-_' | tr -d '=')"
unsigned_jwt="${header_b64}.${payload_b64}"
signature="$(printf '%s' "${unsigned_jwt}" | openssl dgst -sha256 -sign "${temp_dir}/app.pem" | openssl base64 -A | tr '+/' '-_' | tr -d '=')"
jwt="${unsigned_jwt}.${signature}"
unset app_id header_b64 payload_b64 unsigned_jwt signature

printf 'header = "Authorization: Bearer %s"\nheader = "Accept: application/vnd.github+json"\nheader = "X-GitHub-Api-Version: 2022-11-28"\n' \
  "${jwt}" > "${temp_dir}/app.curlrc"
unset jwt
status="$(curl --silent --show-error --config "${temp_dir}/app.curlrc" \
  --output "${temp_dir}/installation.json" --write-out '%{http_code}' \
  "https://api.github.com/orgs/buildbarn/installation")"
if [ "${status}" != "200" ]; then
  cat "${temp_dir}/installation.json" >&2
  exit 1
fi
installation_id="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["id"])' "${temp_dir}/installation.json")"
status="$(curl --silent --show-error --config "${temp_dir}/app.curlrc" \
  --request POST --header 'Content-Type: application/json' \
  --data "{\"repositories\":[\"${repo_name}\"],\"permissions\":{\"contents\":\"write\"}}" \
  --output "${temp_dir}/token.json" --write-out '%{http_code}' \
  "https://api.github.com/app/installations/${installation_id}/access_tokens")"
if [ "${status}" != "201" ]; then
  cat "${temp_dir}/token.json" >&2
  exit 1
fi
installation_token="$(python3 -c 'import json,sys; print(json.load(open(sys.argv[1]))["token"])' "${temp_dir}/token.json")"
printf 'header = "Authorization: Bearer %s"\nheader = "Accept: application/vnd.github+json"\nheader = "X-GitHub-Api-Version: 2022-11-28"\n' \
  "${installation_token}" > "${temp_dir}/api.curlrc"
unset installation_token installation_id
api_url="https://api.github.com/repos/${repo}/git"

status="$(curl --silent --show-error --config "${temp_dir}/api.curlrc" \
  --output "${temp_dir}/response.json" --write-out '%{http_code}' \
  "${api_url}/ref/${ref_path}")"
payload="{\"sha\":\"${BUILDKITE_COMMIT}\",\"force\":false}"
if [ "${status}" = "200" ]; then
  status="$(curl --silent --show-error --config "${temp_dir}/api.curlrc" \
    --request PATCH --header 'Content-Type: application/json' \
    --data "${payload}" --output "${temp_dir}/response.json" \
    --write-out '%{http_code}' "${api_url}/refs/${ref_path}")"
  if [ "${status}" = "200" ]; then
    echo "Advanced ${ref} to ${BUILDKITE_COMMIT}."
  elif [ "${status}" = "422" ]; then
    echo "Ref is already ahead or this commit is not a fast-forward; leaving it unchanged."
  else
    cat "${temp_dir}/response.json" >&2
    exit 1
  fi
elif [ "${status}" = "404" ]; then
  payload="$(python3 -c 'import json, sys; print(json.dumps({"ref": sys.argv[1], "sha": sys.argv[2]}))' \
    "${ref}" "${BUILDKITE_COMMIT}")"
  status="$(curl --silent --show-error --config "${temp_dir}/api.curlrc" \
    --request POST --header 'Content-Type: application/json' \
    --data "${payload}" --output "${temp_dir}/response.json" \
    --write-out '%{http_code}' "${api_url}/refs")"
  if [ "${status}" = "201" ]; then
    echo "Created ${ref} at ${BUILDKITE_COMMIT}."
  elif [ "${status}" = "422" ]; then
    echo "Ref already exists; leaving it unchanged."
  else
    cat "${temp_dir}/response.json" >&2
    exit 1
  fi
else
  cat "${temp_dir}/response.json" >&2
  exit 1
fi
