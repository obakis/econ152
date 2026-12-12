# =====================================================================
#  setup_python.ps1
#  uv + Python + Quarto + TinyTeX setup (Windows, no admin rights needed)
#
#  To run (in the folder that contains the file, normal PowerShell):
#      powershell -ExecutionPolicy Bypass -File .\setup_python.ps1
#
#  The script can be run again: it skips what is already installed.
#  Positron is installed by hand (the download page opens at the end).
# =====================================================================

# ---- Settings you may change ---------------------------------------
$install_path   = "C:\tools"                  # folder for the tools
$work_path      = "C:\work"                   # folder for the course folders
$fallback_inst  = "$env:ProgramData\tools"    # if C:\ cannot be written
$fallback_work  = "$env:USERPROFILE\work"
$python_version = "3.14"
$tinytex_timeout_sec = 900                    # maximum wait for TinyTeX
# ---------------------------------------------------------------------

$ErrorActionPreference = "Stop"
[Net.ServicePointManager]::SecurityProtocol = [Net.SecurityProtocolType]::Tls12

function Say($msg)  { Write-Host "`n==> $msg" -ForegroundColor Cyan }
function Ok($msg)   { Write-Host "    [OK] $msg" -ForegroundColor Green }
function Warn($msg) { Write-Host "    [!]  $msg" -ForegroundColor Yellow }

# ---- 1. install_path / work_path ------------------------------------
Say "1/6 Folders"
try {
    New-Item -ItemType Directory -Force $install_path, $work_path | Out-Null
    $t = Join-Path $install_path "write_test.txt"
    Set-Content $t "ok"
    Remove-Item $t
} catch {
    Warn "$install_path cannot be written; using the fallback folders."
    $install_path = $fallback_inst
    $work_path    = $fallback_work
    New-Item -ItemType Directory -Force $install_path, $work_path | Out-Null
}
[Environment]::SetEnvironmentVariable("INSTALL_PATH", $install_path, "User")
[Environment]::SetEnvironmentVariable("WORK_PATH", $work_path, "User")
$env:INSTALL_PATH = $install_path
$env:WORK_PATH    = $work_path
Ok "install_path = $install_path"
Ok "work_path    = $work_path"

# ---- 2. uv ------------------------------------------------------------
Say "2/6 uv"
$uv = Join-Path $install_path "uv\uv.exe"
if (Test-Path $uv) {
    Ok "already installed: $uv"
} else {
    $env:UV_INSTALL_DIR = Join-Path $install_path "uv"
    powershell -NoProfile -ExecutionPolicy Bypass -Command "irm https://astral.sh/uv/install.ps1 | iex"
    if (-not (Test-Path $uv)) { throw "uv could not be installed." }
    Ok "installed: $uv"
}

# ---- 3. Python ----------------------------------------------------------
Say "3/6 Python $python_version"
& $uv python install $python_version
& $uv run --no-project --python $python_version python --version
Warn "Ignore the '.local\bin is not on your PATH' warning."

# ---- 4. Quarto ----------------------------------------------------------
Say "4/6 Quarto"
$quarto_dir = Join-Path $install_path "quarto"
$quarto = Join-Path $quarto_dir "bin\quarto.exe"
if (Test-Path $quarto) {
    Ok "already installed: $quarto"
} else {
    $rel = Invoke-RestMethod "https://api.github.com/repos/quarto-dev/quarto-cli/releases/latest" -UseBasicParsing
    $asset = $rel.assets | Where-Object { $_.name -like "quarto-*-win.zip" } | Select-Object -First 1
    if (-not $asset) { throw "Quarto ZIP file not found." }
    $zip = Join-Path $env:TEMP $asset.name
    Write-Host "    downloading: $($asset.name)"
    Invoke-WebRequest $asset.browser_download_url -OutFile $zip -UseBasicParsing
    Expand-Archive -Path $zip -DestinationPath $quarto_dir -Force
    if (-not (Test-Path $quarto)) {
        # if the ZIP contains an intermediate folder, move its contents up
        $sub = Get-ChildItem $quarto_dir -Directory | Where-Object { Test-Path (Join-Path $_.FullName "bin\quarto.exe") } | Select-Object -First 1
        if ($sub) {
            Get-ChildItem $sub.FullName | Move-Item -Destination $quarto_dir -Force
            Remove-Item $sub.FullName -Recurse -Force
        }
    }
    if (-not (Test-Path $quarto)) { throw "Quarto could not be installed." }
    Ok "installed: $quarto"
}

# ---- 5. TinyTeX ---------------------------------------------------------
Say "5/6 TinyTeX"
$env:TEXLIVE_PREFER_OWN = "1"
[Environment]::SetEnvironmentVariable("TEXLIVE_PREFER_OWN", "1", "User")
$tinytex_bin = Join-Path $env:APPDATA "TinyTeX\bin\windows"
if (Test-Path (Join-Path $tinytex_bin "xelatex.exe")) {
    Ok "already installed: $tinytex_bin"
} else {
    Write-Host "    installing (may take a few minutes)..."
    $p = Start-Process -FilePath $quarto -ArgumentList "install", "tinytex", "--no-prompt" -NoNewWindow -PassThru
    $p | Wait-Process -Timeout $tinytex_timeout_sec -ErrorAction SilentlyContinue
    if (-not $p.HasExited) {
        Warn "Timeout; stopping the installer."
        $p | Stop-Process -Force -ErrorAction SilentlyContinue
        Get-Process | Where-Object { $_.Path -like "$env:APPDATA\TinyTeX*" } | Stop-Process -Force -ErrorAction SilentlyContinue
    }
    if (Test-Path (Join-Path $tinytex_bin "xelatex.exe")) { Ok "installed: $tinytex_bin" }
    else { Warn "TinyTeX could not be installed. Ask the instructor about PDF output." }
}

# ---- 6. User PATH ---------------------------------------------------------
Say "6/6 User PATH"
$add = @((Join-Path $install_path "uv"), (Join-Path $quarto_dir "bin"), $tinytex_bin)
$list = @([Environment]::GetEnvironmentVariable("Path", "User") -split ";" | Where-Object { $_ -ne "" })
$changed = $false
foreach ($y in $add) {
    if (-not (Test-Path $y)) { Warn "folder missing, skipped: $y"; continue }
    if ($list -notcontains $y) { $list += $y; $changed = $true; Ok "added: $y" }
    else { Ok "already there: $y" }
}
if ($changed) { [Environment]::SetEnvironmentVariable("Path", ($list -join ";"), "User") }

# ---- Positron ---------------------------------------------------------------
Say "Positron"
$pos = Get-ItemProperty HKCU:\Software\Microsoft\Windows\CurrentVersion\Uninstall\*, HKLM:\Software\Microsoft\Windows\CurrentVersion\Uninstall\* -ErrorAction SilentlyContinue |
       Where-Object { $_.DisplayName -like "*Positron*" } | Select-Object -First 1
if ($pos) {
    Ok "already installed: $($pos.DisplayName) $($pos.DisplayVersion)"
} else {
    Warn "Positron is not installed. Opening the download page: choose the Windows 'User' installation."
    Start-Process "https://positron.posit.co/download"
}

# ---- Summary ---------------------------------------------------------------------
Say "Done. CLOSE AND REOPEN PowerShell, then check:"
Write-Host "    uv --version"
Write-Host "    quarto --version"
Write-Host "    quarto check"
