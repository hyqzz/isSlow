#!/bin/sh
# isSlow installer for Linux.
#
# One line:
#   curl -fsSL https://raw.githubusercontent.com/hyqzz/isSlow/main/install.sh | sh
#
# Installs into ${XDG_DATA_HOME:-$HOME/.local/share}/isslow:
#   bin/isslow
#   lib/isslow.ps1
#   lib/cpu-turbo.json
# and links the command into ${XDG_BIN_HOME:-$HOME/.local/bin}.
#
# Uses PowerShell 7 (pwsh) when available. If it is missing, the installer
# automatically downloads and verifies a portable copy in the app directory.
set -eu

REPO=${REPO:-hyqzz/isSlow}
BRANCH=${BRANCH:-main}
APP_DIR=${APP_DIR:-${XDG_DATA_HOME:-$HOME/.local/share}/isslow}
BIN_DIR=${BIN_DIR:-${XDG_BIN_HOME:-$HOME/.local/bin}}
NO_PATH=0
ADD_PATH=0
VERIFY=1
PWSH_VERSION=${PWSH_VERSION:-7.7.0}

usage() {
    cat <<'EOF'
Usage: install.sh [options]

Options:
  --install-dir DIR   Application directory (default: XDG data dir/isslow)
  --bin-dir DIR       Directory for the isslow command (default: XDG bin dir)
  --no-path           Do not print PATH instructions
  --add-path          Append the bin directory to ~/.profile when missing
  --no-verify         Skip the post-install smoke tests
  --repo OWNER/REPO   GitHub repository (default: hyqzz/isSlow)
  --branch NAME       Git branch to download (default: main)
  -h, --help          Show this help
EOF
}

while [ $# -gt 0 ]; do
    case "$1" in
        --install-dir) APP_DIR=$2; shift 2 ;;
        --bin-dir) BIN_DIR=$2; shift 2 ;;
        --with-pwsh) shift ;; # Compatibility; portable PowerShell is now automatic.
        --no-path) NO_PATH=1; shift ;;
        --add-path) ADD_PATH=1; shift ;;
        --no-verify) VERIFY=0; shift ;;
        --repo) REPO=$2; shift 2 ;;
        --branch) BRANCH=$2; shift 2 ;;
        -h|--help) usage; exit 0 ;;
        *) echo "isslow: unknown option: $1" >&2; usage >&2; exit 2 ;;
    esac
done

say() { printf '%s\n' "$*"; }
die() { printf 'isslow: %s\n' "$*" >&2; exit 1; }

[ -n "$APP_DIR" ] && [ "$APP_DIR" != "/" ] || die "refusing to use '$APP_DIR' as the install directory"
[ -n "$BIN_DIR" ] && [ "$BIN_DIR" != "/" ] || die "refusing to use '$BIN_DIR' as the bin directory"

download() {
    url=$1
    out=$2
    if command -v curl >/dev/null 2>&1; then
        curl -fsSL "$url" -o "$out"
    elif command -v wget >/dev/null 2>&1; then
        wget -qO "$out" "$url"
    else
        die "curl or wget is required"
    fi
}

sha256_of() {
    if command -v sha256sum >/dev/null 2>&1; then
        sha256sum "$1" | awk '{print $1}'
    elif command -v shasum >/dev/null 2>&1; then
        shasum -a 256 "$1" | awk '{print $1}'
    else
        return 1
    fi
}

extract_tar() {
    # Some WSL1 filesystems return ENOSYS for modern tar syscalls; Python is a fallback.
    if tar -xzf "$1" -C "$2" 2>/dev/null; then
        return 0
    fi
    if command -v python3 >/dev/null 2>&1; then
        python3 -c 'import tarfile,sys; tarfile.open(sys.argv[1]).extractall(sys.argv[2])' "$1" "$2"
        return $?
    fi
    return 1
}

install_portable_pwsh() {
    case "$(uname -m)" in
        x86_64|amd64) arch=x64 ;;
        aarch64|arm64) arch=arm64 ;;
        *) die "unsupported CPU architecture for portable PowerShell: $(uname -m)" ;;
    esac
    name="powershell-$PWSH_VERSION-linux-$arch.tar.gz"
    url="https://github.com/PowerShell/PowerShell/releases/download/v$PWSH_VERSION/$name"
    say "PowerShell 7 was not found; a portable copy will be installed automatically."
    say "Downloading portable PowerShell $PWSH_VERSION ($arch)..."
    download "$url" "$TMP/$name"
    download "https://github.com/PowerShell/PowerShell/releases/download/v$PWSH_VERSION/hashes.sha256" "$TMP/hashes.sha256" || die "failed to download PowerShell checksums"
    if command -v iconv >/dev/null 2>&1; then
        iconv -f UTF-16LE -t UTF-8 "$TMP/hashes.sha256" 2>/dev/null > "$TMP/hashes.txt" || cp "$TMP/hashes.sha256" "$TMP/hashes.txt"
    else
        tr -d '\000' < "$TMP/hashes.sha256" > "$TMP/hashes.txt"
    fi
    want=$(grep "$name" "$TMP/hashes.txt" 2>/dev/null | awk '{print $1}' | head -n 1)
    [ -n "$want" ] || die "PowerShell checksum entry was not found"
    got=$(sha256_of "$TMP/$name") || die "sha256sum/shasum is required to verify PowerShell"
    [ "$want" = "$got" ] || die "PowerShell checksum mismatch"

    runtime_stage="$TMP/runtime"
    mkdir -p "$runtime_stage"
    extract_tar "$TMP/$name" "$runtime_stage" || die "failed to extract PowerShell"
    chmod +x "$runtime_stage/pwsh"
    mkdir -p "$APP_DIR"
    rm -rf "$APP_DIR/runtime"
    mv "$runtime_stage" "$APP_DIR/runtime"
}

SCRIPT_DIR=$(CDPATH= cd -- "$(dirname -- "$0")" && pwd)
TMP=$(mktemp -d 2>/dev/null || mktemp -d -t isslow)
cleanup() { [ -n "$TMP" ] && rm -rf "$TMP"; }
trap cleanup EXIT INT TERM

SRC=""
if [ -f "$SCRIPT_DIR/isslow.ps1" ] && [ -f "$SCRIPT_DIR/isslow" ]; then
    SRC=$SCRIPT_DIR
else
    say "Downloading isSlow ($REPO @ $BRANCH)..."
    archive="$TMP/src.tar.gz"
    download "https://codeload.github.com/$REPO/tar.gz/refs/heads/$BRANCH" "$archive"
    mkdir -p "$TMP/src"
    extract_tar "$archive" "$TMP/src" || die "failed to extract isSlow archive"
    for d in "$TMP"/src/*; do
        if [ -f "$d/isslow.ps1" ]; then SRC=$d; break; fi
    done
    [ -n "$SRC" ] || die "downloaded archive does not contain isslow.ps1"
fi

PWSH=""
if command -v pwsh >/dev/null 2>&1; then
    PWSH=$(command -v pwsh)
else
    install_portable_pwsh
    PWSH="$APP_DIR/runtime/pwsh"
fi

say "Installing to $APP_DIR"
mkdir -p "$APP_DIR/bin" "$APP_DIR/lib" "$BIN_DIR"
cp "$SRC/isslow" "$APP_DIR/bin/isslow"
cp "$SRC/isslow.ps1" "$SRC/cpu-turbo.json" "$APP_DIR/lib/"
chmod +x "$APP_DIR/bin/isslow"
for f in README.md README.zh-CN.md FAQ.md ROADMAP.md SUPPORT.md SECURITY.md CODE_OF_CONDUCT.md CHANGELOG.md LICENSE; do
    if [ -f "$SRC/$f" ]; then cp "$SRC/$f" "$APP_DIR/"; fi
done

cat > "$BIN_DIR/isslow" <<EOF
#!/bin/sh
exec "$APP_DIR/bin/isslow" "\$@"
EOF
chmod +x "$BIN_DIR/isslow"

if [ "$NO_PATH" -eq 0 ]; then
    case ":$PATH:" in
        *":$BIN_DIR:"*) ;;
        *)
            say ""
            say "Add this directory to PATH, or open a new login shell:"
            say "  export PATH=\"$BIN_DIR:\$PATH\""
            if [ "$ADD_PATH" -eq 1 ]; then
                profile="$HOME/.profile"
                if ! grep -q '^# isSlow$' "$profile" 2>/dev/null; then
                    if [ -f "$profile" ]; then cp "$profile" "$profile.isslow-backup"; fi
                    {
                        printf '\n# isSlow\n'
                        printf 'case ":$PATH:" in *":%s:"*) ;; *) export PATH="%s:$PATH" ;; esac\n' "$BIN_DIR" "$BIN_DIR"
                    } >> "$profile"
                    say "Added to $profile (backup: $profile.isslow-backup)"
                fi
            fi
            ;;
    esac
fi

if [ "$VERIFY" -eq 1 ]; then
    "$APP_DIR/bin/isslow" -Version >/dev/null || die "installed launcher failed to run"
    "$APP_DIR/bin/isslow" -Once -Cols 80 -Rows 20 -NoGpu >/dev/null || die "installed launcher smoke test failed"
fi

say ""
say "isSlow installed successfully."
say "Run: $BIN_DIR/isslow"
say "Or open a new terminal and run: isslow"
