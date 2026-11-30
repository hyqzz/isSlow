#!/bin/sh
# isSlow uninstaller for Linux.
set -eu

APP_DIR=${APP_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/isslow}
BIN_DIR=${BIN_DIR:-${XDG_BIN_HOME:-$HOME/.local/bin}}

usage() {
    cat <<'EOF'
Usage: uninstall.sh [options]

Options:
  --install-dir DIR   Application directory (default: XDG data dir/isslow)
  --bin-dir DIR       Directory containing the isslow command (default: XDG bin dir)
  -h, --help          Show this help
EOF
}

while [ $# -gt 0 ]; do
    case "$1" in
        --install-dir) APP_DIR=$2; shift 2 ;;
        --bin-dir) BIN_DIR=$2; shift 2 ;;
        -h|--help) usage; exit 0 ;;
        *) echo "isslow: unknown option: $1" >&2; usage >&2; exit 2 ;;
    esac
done

if [ -z "$APP_DIR" ] || [ "$APP_DIR" = "/" ]; then
    echo "isslow: refusing to use '$APP_DIR' as the install directory" >&2
    exit 1
fi
if [ -z "$BIN_DIR" ] || [ "$BIN_DIR" = "/" ]; then
    echo "isslow: refusing to use '$BIN_DIR' as the bin directory" >&2
    exit 1
fi

if [ -e "$BIN_DIR/isslow" ] || [ -L "$BIN_DIR/isslow" ]; then
    rm -f "$BIN_DIR/isslow"
fi
if [ -d "$APP_DIR" ]; then
    rm -rf "$APP_DIR"
fi

printf 'isSlow removed.\n'
printf 'If you added a PATH line to ~/.profile manually, remove it as well.\n'
