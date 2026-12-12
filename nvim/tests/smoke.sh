#!/usr/bin/env bash
set -euo pipefail
root=$(cd -- "$(dirname -- "${BASH_SOURCE[0]}")/../.." && pwd)
cd "$root"
test=${1:-smoke}
case "$test" in
  smoke) ;;
  dap)
    tools=()
    for spec in cc:gcc tsc:typescript_5; do
      if ! command -v "${spec%:*}" >/dev/null; then
        tools+=("${spec#*:}")
      fi
    done
    if ((${#tools[@]})); then
      nixpkgs=$(nix eval --raw --no-write-lock-file "path:$root#nixosConfigurations.Niko.pkgs.path")
      printf -v run '%q ' bash "$root/nvim/tests/smoke.sh" dap
      # Keep failed test logs outside nix-shell's disposable TMPDIR.
      export NVIM_AUDIT_TMPDIR="${TMPDIR:-/tmp}"
      exec nix-shell -I "nixpkgs=$nixpkgs" -p "${tools[@]}" --run "$run"
    fi
    ;;
  *) printf 'Usage: bash nvim/tests/smoke.sh [smoke|dap]\n' >&2; exit 2 ;;
esac
# Use the same Git-backed input as nixos-rebuild --flake .; path: masks missing Git files.
package=$(nix build ".#nixosConfigurations.Niko.config.programs.nvf.finalPackage" --no-write-lock-file --no-link --print-out-paths)
tmp=$(mktemp -d "${NVIM_AUDIT_TMPDIR:-${TMPDIR:-/tmp}}/nvim-audit.XXXXXXXX")
cleanup() {
  local status=$?
  if ((status == 0)); then
    rm -rf -- "$tmp"
  else
    printf 'Test failed; isolated files and DAP logs retained at %s\n' "$tmp" >&2
  fi
}
trap cleanup EXIT
export NVIM_AUDIT_TMP="$tmp"
export NVIM_AUDIT_TEST="$root/nvim/tests/$test.lua"
export HOME="$tmp/home"
export XDG_CONFIG_HOME="$tmp/config"
export XDG_CACHE_HOME="$tmp/cache"
export XDG_STATE_HOME="$tmp/state"
export XDG_DATA_HOME="$tmp/data"
mkdir -p "$HOME"
# A cold Zig build runner can take several minutes on a busy machine.
limit=240s
if [[ "$test" == dap ]]; then limit=540s; fi
# Discord presence requires a real UI and must not connect during headless tests.
timeout "$limit" "$package/bin/nvim" --headless -i NONE \
  --cmd 'lua package.preload["neocord"] = function() return { setup = function() end } end' \
  -c 'lua dofile(vim.env.NVIM_AUDIT_TEST)'
