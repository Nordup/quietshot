#!/usr/bin/env bash
# quietshot — install manifest (sourced by installer.sh).
#
# A small append-only TSV of facts uninstall needs MEMORY for (everything else
# lives at known locations and is reversed by known logic):
#   permstore <app-id>     a Screenshot grant WE added (revoke on uninstall)
#   consumer  <name>       a consumer we wired (run its recipe 'uninstall')
# Self-contained pieces (sound override, extension, CLI symlink, prefix) are
# removed by their own known-location logic in installer.sh.

qs_manifest_init() {
  QS_MANIFEST="${QS_PREFIX}/install-manifest.tsv"
  mkdir -p "$QS_PREFIX"
  [ -f "$QS_MANIFEST" ] || : > "$QS_MANIFEST"
}

# qs_manifest_add TYPE FIELD...   (idempotent: never writes a duplicate line)
qs_manifest_add() {
  local line; line="$(printf '%s\t' "$@")"; line="${line%$'\t'}"
  grep -qxF -- "$line" "$QS_MANIFEST" 2>/dev/null || printf '%s\n' "$line" >> "$QS_MANIFEST"
}

# qs_manifest_get TYPE -> prints field-2 of each matching line (one per line)
qs_manifest_get() {
  [ -f "$QS_MANIFEST" ] || return 0
  awk -F'\t' -v t="$1" '$1==t{print $2}' "$QS_MANIFEST"
}
