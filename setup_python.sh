#!/usr/bin/env bash
# =====================================================================
#  setup_python.sh
#  uv + Python + Quarto + TinyTeX setup (macOS and Linux, no password needed)
#
#  To run (in Terminal, in the folder that contains the file):
#      bash setup_python.sh
#
#  The script can be run again: it skips what is already installed.
#  Positron is installed by hand (the download page opens at the end).
# =====================================================================

# ---- Settings you may change ---------------------------------------
install_path="$HOME/tools"      # folder for Quarto
work_path="$HOME/work"          # folder for the course folders
python_version="3.14"
# ---------------------------------------------------------------------

set -e

say()  { printf '\n==> %s\n' "$1"; }
ok()   { printf '    [OK] %s\n' "$1"; }
warn() { printf '    [!]  %s\n' "$1"; }

os="$(uname -s)"
arch="$(uname -m)"

# Shell settings files (PATH lines are added here)
rc_files=()
case "$(basename "${SHELL:-}")" in
    zsh)  rc_files+=("$HOME/.zshrc") ;;
    bash) if [ "$os" = "Darwin" ]; then rc_files+=("$HOME/.bash_profile"); else rc_files+=("$HOME/.bashrc"); fi ;;
esac
[ "$os" = "Darwin" ] && rc_files+=("$HOME/.zshrc")
[ "$os" = "Linux" ]  && rc_files+=("$HOME/.bashrc")

add_path() {   # $1: folder
    local line="export PATH=\"$1:\$PATH\""
    local rc
    for rc in $(printf '%s\n' "${rc_files[@]}" | sort -u); do
        touch "$rc"
        if grep -qF "$line" "$rc"; then ok "already there ($rc): $1"
        else printf '\n%s\n' "$line" >> "$rc"; ok "added ($rc): $1"; fi
    done
    export PATH="$1:$PATH"
}

# ---- 1. Folders ------------------------------------------------------
say "1/6 Folders"
mkdir -p "$install_path" "$work_path"
ok "install_path = $install_path"
ok "work_path    = $work_path"

# ---- 2. uv -------------------------------------------------------------
say "2/6 uv"
export PATH="$HOME/.local/bin:$PATH"
if command -v uv >/dev/null 2>&1; then
    ok "already installed: $(command -v uv)"
else
    curl -LsSf https://astral.sh/uv/install.sh | sh
    command -v uv >/dev/null 2>&1 || { echo "uv could not be installed."; exit 1; }
    ok "installed: $(command -v uv)"
fi

# ---- 3. Python -----------------------------------------------------------
say "3/6 Python $python_version"
uv python install "$python_version"
uv run --no-project --python "$python_version" python --version

# ---- 4. Quarto -----------------------------------------------------------
say "4/6 Quarto"
quarto_dir="$install_path/quarto"
quarto="$quarto_dir/bin/quarto"
if [ -x "$quarto" ]; then
    ok "already installed: $quarto"
else
    case "$os-$arch" in
        Darwin-*)               pattern="macos.tar.gz" ;;
        Linux-x86_64)           pattern="linux-amd64.tar.gz" ;;
        Linux-aarch64|Linux-arm64) pattern="linux-arm64.tar.gz" ;;
        *) echo "Unsupported system: $os-$arch"; exit 1 ;;
    esac
    url="$(curl -fsSL https://api.github.com/repos/quarto-dev/quarto-cli/releases/latest \
          | grep -o '"browser_download_url": *"[^"]*"' \
          | grep -- "$pattern" | head -n 1 | sed 's/.*"\(https[^"]*\)"/\1/')"
    [ -n "$url" ] || { echo "Quarto download URL not found."; exit 1; }
    tmp="$(mktemp -d)"
    echo "    downloading: $(basename "$url")"
    curl -fL --progress-bar -o "$tmp/quarto.tar.gz" "$url"
    mkdir -p "$quarto_dir"
    tar -xzf "$tmp/quarto.tar.gz" -C "$quarto_dir"
    if [ ! -x "$quarto" ]; then
        # if the archive contains an intermediate folder, move its contents up
        sub="$(find "$quarto_dir" -mindepth 1 -maxdepth 1 -type d -exec test -x '{}/bin/quarto' ';' -print | head -n 1)"
        if [ -n "$sub" ]; then
            (shopt -s dotglob; mv "$sub"/* "$quarto_dir"/)
            rmdir "$sub"
        fi
    fi
    rm -rf "$tmp"
    [ -x "$quarto" ] || { echo "Quarto could not be installed."; exit 1; }
    ok "installed: $quarto"
fi

# ---- 5. TinyTeX ----------------------------------------------------------
say "5/6 TinyTeX"
if [ "$os" = "Darwin" ]; then tinytex_root="$HOME/Library/TinyTeX"; else tinytex_root="$HOME/.TinyTeX"; fi
find_tinytex_bin() { find "$tinytex_root/bin" -mindepth 1 -maxdepth 1 -type d 2>/dev/null | head -n 1; }
tinytex_bin="$(find_tinytex_bin)"
if [ -n "$tinytex_bin" ] && [ -x "$tinytex_bin/xelatex" ]; then
    ok "already installed: $tinytex_bin"
else
    echo "    installing (may take a few minutes)..."
    "$quarto" install tinytex --no-prompt || warn "quarto install tinytex failed."
    tinytex_bin="$(find_tinytex_bin)"
    if [ -n "$tinytex_bin" ] && [ -x "$tinytex_bin/xelatex" ]; then ok "installed: $tinytex_bin"
    else warn "TinyTeX could not be installed. Ask the instructor about PDF output."; tinytex_bin=""; fi
fi

# ---- 6. PATH -------------------------------------------------------------
say "6/6 PATH"
add_path "$quarto_dir/bin"
[ -n "$tinytex_bin" ] && add_path "$tinytex_bin"

# ---- Positron --------------------------------------------------------------
say "Positron"
if [ "$os" = "Darwin" ] && [ -d "/Applications/Positron.app" -o -d "$HOME/Applications/Positron.app" ]; then
    ok "already installed"
elif [ "$os" = "Linux" ] && command -v positron >/dev/null 2>&1; then
    ok "already installed: $(command -v positron)"
else
    warn "Positron is not installed: https://positron.posit.co/download"
    if [ "$os" = "Darwin" ]; then open "https://positron.posit.co/download" || true
    else xdg-open "https://positron.posit.co/download" >/dev/null 2>&1 || true; fi
fi

# ---- Summary --------------------------------------------------------------------
say "Done. CLOSE AND REOPEN Terminal, then check:"
echo "    uv --version"
echo "    quarto --version"
echo "    quarto check"
