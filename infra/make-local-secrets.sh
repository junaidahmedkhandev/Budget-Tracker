#!/usr/bin/env bash
# Appends the API's secrets for local containers to infra/.env, without printing them (PLAN §10.2):
#   JWT_SIGNING_KEY_PEM      a P-256 private key (PKCS#8 PEM)
#   EMAIL_HASH_KEY           32 random bytes, base64
#   DP_CERTIFICATE_PFX       a self-signed RSA 3072 certificate, PKCS#12, base64 (two years)
#   DP_CERTIFICATE_PASSWORD  its password
# For local containers and CI only; never reuse them for staging or production. Run once from the
# repository root after copying infra/.env.example to infra/.env. Needs openssl and GNU base64.
set -euo pipefail

env_file="${1:-infra/.env}"
[[ -f "$env_file" ]] || { echo "error: $env_file doesn't exist; copy infra/.env.example first" >&2; exit 1; }
if grep -q '^JWT_SIGNING_KEY_PEM=' "$env_file"; then
  echo "error: $env_file already has the secrets; nothing written" >&2
  exit 1
fi

work="$(mktemp -d)"
trap 'rm -rf "$work"' EXIT
# On Git Bash for Windows, openssl is a native program: give it a C:/... path (cygpath -m). Linux has
# no cygpath and keeps the plain path.
work="$(cygpath -m "$work" 2>/dev/null || echo "$work")"

password="$(openssl rand -hex 16)"
# MSYS_NO_PATHCONV: Git Bash on Windows would otherwise turn "/CN=..." into a file path. openssl's
# messages here hold no key material, so they're shown on failure.
if ! MSYS_NO_PATHCONV=1 openssl req -x509 -newkey rsa:3072 -sha256 -days 730 -nodes \
  -subj "/CN=Kitaab Data Protection (local)" -keyout "$work/dp.key" -out "$work/dp.crt" 2>"$work/req.log"; then
  cat "$work/req.log" >&2
  exit 1
fi
openssl pkcs12 -export -inkey "$work/dp.key" -in "$work/dp.crt" -passout "pass:$password" -out "$work/dp.pfx"

printf 'JWT_SIGNING_KEY_PEM="%s"\nEMAIL_HASH_KEY=%s\nDP_CERTIFICATE_PFX=%s\nDP_CERTIFICATE_PASSWORD=%s\n' \
  "$(openssl genpkey -algorithm EC -pkeyopt ec_paramgen_curve:P-256)" \
  "$(openssl rand -base64 32)" \
  "$(base64 -w0 "$work/dp.pfx")" \
  "$password" >>"$env_file"
echo "make-local-secrets: 4 secrets appended to $env_file (not shown)"
