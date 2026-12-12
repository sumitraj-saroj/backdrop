#!/usr/bin/env bash
set -euo pipefail

usage() {
  cat <<'EOF'
Usage: ./install.sh [OPTIONS]

Build and install Backdrop, desktop integration, and (when Omarchy is present)
the sumit.backdrop bar widget plugin.

Options:
  --system     Install system-wide under /usr/local (default: ~/.local)
  --uninstall  Remove installed Backdrop files and the bar plugin
  --purge      Uninstall and also delete saved state and custom sounds
  -h, --help   Show this help and exit
EOF
}

system_mode=0
action="install"
purge=0

while [[ $# -gt 0 ]]; do
  case "$1" in
    --system)
      system_mode=1
      ;;
    --uninstall)
      action="uninstall"
      ;;
    --purge)
      action="uninstall"
      purge=1
      ;;
    -h|--help)
      usage
      exit 0
      ;;
    *)
      printf 'install.sh: unknown option: %s\n' "$1" >&2
      usage >&2
      exit 1
      ;;
  esac
  shift
done

root="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"

resolve_user_home() {
  if [[ "$EUID" -eq 0 && -n "${SUDO_USER:-}" ]]; then
    local entry
    entry="$(getent passwd "$SUDO_USER" || true)"
    if [[ -n "$entry" ]]; then
      printf '%s\n' "${entry}" | cut -d: -f6
      return
    fi
  fi
  printf '%s\n' "$HOME"
}

user_home="$(resolve_user_home)"
if [[ "$EUID" -eq 0 && -n "${SUDO_USER:-}" ]]; then
  user_config="${user_home}/.config"
  user_data="${user_home}/.local/share"
else
  user_config="${XDG_CONFIG_HOME:-${user_home}/.config}"
  user_data="${XDG_DATA_HOME:-${user_home}/.local/share}"
fi

if [[ "$system_mode" -eq 1 ]]; then
  prefix="/usr/local"
else
  prefix="${user_home}/.local"
fi

run_privileged() {
  if [[ "$system_mode" -eq 1 && "$EUID" -ne 0 ]]; then
    sudo "$@"
  else
    "$@"
  fi
}

ensure_dependencies() {
  if ! command -v pacman >/dev/null 2>&1; then
    return
  fi

  local -a deps=(
    base-devel
    cmake
    qt6-base
    qt6-declarative
    qt6-multimedia
    qt6-svg
    qt6-wayland
    libsndfile
  )
  local -a missing=()
  mapfile -t missing < <(pacman -T "${deps[@]}" 2>/dev/null || true)

  if [[ ${#missing[@]} -eq 0 ]]; then
    return
  fi

  printf 'Missing dependencies: %s\n' "${missing[*]}"
  if [[ ! -t 0 ]]; then
    printf 'install.sh: install missing packages with pacman before continuing.\n' >&2
    exit 1
  fi

  local reply=""
  read -r -p "Install missing packages with pacman? [y/N] " reply
  case "$reply" in
    [yY]|[yY][eE][sS])
      if [[ "$EUID" -eq 0 ]]; then
        pacman -S --needed "${missing[@]}"
      else
        sudo pacman -S --needed "${missing[@]}"
      fi
      ;;
    *)
      printf 'install.sh: aborted; missing dependencies were not installed.\n' >&2
      exit 1
      ;;
  esac
}

refresh_caches() {
  local datadir="$1"
  if [[ -d "${datadir}/icons/hicolor" ]] && command -v gtk-update-icon-cache >/dev/null 2>&1; then
    run_privileged gtk-update-icon-cache -f -t -q "${datadir}/icons/hicolor" || true
  fi
  if [[ -d "${datadir}/applications" ]] && command -v update-desktop-database >/dev/null 2>&1; then
    run_privileged update-desktop-database -q "${datadir}/applications" || true
  fi
}

install_plugin() {
  local src="${root}/plugin/sumit.backdrop"
  local omarchy_dir="${user_config}/omarchy"
  if [[ ! -d "$src" ]]; then
    return
  fi
  if [[ ! -d "$omarchy_dir" ]] && ! command -v omarchy >/dev/null 2>&1; then
    return
  fi

  local dest_parent="${omarchy_dir}/plugins"
  local dest="${dest_parent}/sumit.backdrop"
  mkdir -p "$dest_parent"
  rm -rf "$dest"
  cp -a "$src" "$dest"

  if [[ "$EUID" -eq 0 && -n "${SUDO_USER:-}" ]]; then
    local user_group
    user_group="$(id -gn "$SUDO_USER")"
    chown -R "${SUDO_USER}:${user_group}" "$dest"
  fi
  printf 'Installed Omarchy bar plugin to %s\n' "$dest"
  if command -v omarchy >/dev/null 2>&1; then
    printf "Enable it on the bar with: omarchy plugin enable sumit.backdrop\n"
  fi
}

uninstall_plugin() {
  local dest="${user_config}/omarchy/plugins/sumit.backdrop"
  if [[ -e "$dest" || -L "$dest" ]]; then
    rm -rf "$dest"
    printf 'Removed Omarchy bar plugin from %s\n' "$dest"
  fi
}

do_install() {
  ensure_dependencies
  "$root/bin/build"
  run_privileged cmake --install "$root/build" --prefix "$prefix"
  refresh_caches "${prefix}/share"
  install_plugin
  printf 'Installed Backdrop to %s\n' "$prefix"

  if [[ "$system_mode" -eq 0 && ":${PATH}:" != *":${prefix}/bin:"* ]]; then
    printf 'Note: %s/bin is not in your PATH.\n' "$prefix"
  fi
}

do_uninstall() {
  local manifest="${root}/build/install_manifest.txt"
  if [[ -f "$manifest" ]]; then
    while IFS= read -r installed_file; do
      [[ -n "$installed_file" ]] || continue
      if [[ "$installed_file" == "${prefix}/"* && -e "$installed_file" ]]; then
        run_privileged rm -f "$installed_file"
      fi
    done < "$manifest"
  fi

  local -a known_files=(
    "${prefix}/bin/backdrop"
    "${prefix}/share/applications/backdrop.desktop"
    "${prefix}/share/icons/hicolor/scalable/apps/backdrop.svg"
    "${prefix}/share/metainfo/io.omarchy.backdrop.metainfo.xml"
  )
  local path
  for path in "${known_files[@]}"; do
    if [[ -e "$path" || -L "$path" ]]; then
      run_privileged rm -f "$path"
    fi
  done

  local -a known_dirs=(
    "${prefix}/share/licenses/backdrop"
    "${prefix}/share/backdrop"
  )
  for path in "${known_dirs[@]}"; do
    if [[ -d "$path" ]]; then
      run_privileged rm -rf "$path"
    fi
  done

  refresh_caches "${prefix}/share"
  uninstall_plugin
  printf 'Uninstalled Backdrop from %s\n' "$prefix"

  if [[ "$purge" -eq 1 ]]; then
    rm -rf "${user_config}/backdrop" "${user_data}/backdrop"
    printf 'Purged user state and custom sounds from %s/backdrop and %s/backdrop\n' "$user_config" "$user_data"
  fi
}

if [[ "$action" == "install" ]]; then
  do_install
else
  do_uninstall
fi
