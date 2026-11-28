#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""Precipice Server installer.

Checks -- and, when the user allows it, installs -- the toolchain that
pre_server needs:

    1. Dart SDK   >= 3.11.0   (pubspec.yaml: sdk: ^3.11.0)
    2. dart_frog CLI          (dart pub global activate dart_frog_cli)

Usage:
    python install.py           check, ask before installing anything
    python install.py --check   check only, touch nothing
    python install.py --yes     check and install without asking
"""

import os
import platform
import re
import secrets
import shutil
import subprocess
import sys
import tempfile
import time
import urllib.request
import zipfile

MIN_DART = (3, 11, 0)                      # keep in sync with pubspec.yaml
MAX_DART = (4, 0, 0)                       # "^3.11.0" is  >=3.11.0  <4.0.0
DART_FROG_PACKAGE = "dart_frog_cli"
SDK_BASE = ("https://storage.googleapis.com/dart-archive"
            "/channels/stable/release/latest/sdk")

IS_WINDOWS = os.name == "nt"


# ---------------------------------------------------------------- helpers ---

def configure_console():
    """Chinese Windows decodes child output as GBK; never die on a stray byte."""
    for stream in (sys.stdout, sys.stderr):
        if hasattr(stream, "reconfigure"):
            try:
                stream.reconfigure(errors="replace")
            except Exception:
                pass


def _symbol(preferred, fallback):
    """Keep the check marks where the console can draw them, fall back if not."""
    try:
        preferred.encode(sys.stdout.encoding or "utf-8")
        return preferred
    except (UnicodeEncodeError, LookupError):
        return fallback


GOOD = _symbol("\u221a", "OK")          # √


def run(cmd, timeout=300):
    """Run a command -> (returncode, stdout+stderr).

    text=True alone is not enough: under a Chinese locale Python decodes the
    child's output as GBK and raises UnicodeDecodeError on UTF-8 bytes, so the
    encoding has to be pinned here.
    """
    if IS_WINDOWS and cmd and str(cmd[0]).lower().endswith((".bat", ".cmd")):
        cmd = ["cmd", "/c"] + list(cmd)
    try:
        proc = subprocess.run(cmd, capture_output=True, text=True,
                              encoding="utf-8", errors="replace", timeout=timeout)
    except FileNotFoundError:
        return 127, ""
    except subprocess.TimeoutExpired:
        return 124, ""
    except OSError as exc:
        return 126, str(exc)
    return proc.returncode, (proc.stdout or "") + (proc.stderr or "")


def ask(question):
    try:
        answer = input("       " + question + " [Y/n] ").strip().lower()
    except (EOFError, KeyboardInterrupt):
        print()
        return False
    return answer in ("", "y", "yes")


def prompt_optional_int(question, current=None, default=None):
    """Ask for an optional positive integer.

    Enter keeps `current`, or leaves the key out entirely when there is no
    current value -- the server already knows the default, so writing it is
    pointless.  Returns None when nothing should be written.
    """
    if current is not None:
        hint = "Enter = keep %d" % current
    elif default is not None:
        hint = "Enter = default %d" % default
    else:
        hint = "Enter = leave unset"

    while True:
        try:
            raw = input("[?] %s (%s): " % (question, hint)).strip()
        except (EOFError, KeyboardInterrupt):
            print()
            return None
        if not raw:
            return current
        try:
            value = int(raw)
        except ValueError:
            print("[!] Please enter a whole number.")
            continue
        if value <= 0:
            print("[!] Please enter a number greater than 0.")
            continue
        return value


def fmt(version):
    return ".".join(str(part) for part in version)


def exe(name):
    return name + (".exe" if IS_WINDOWS else "")


# ------------------------------------------------------- 1. find the SDK ---

def _real_dart_behind(wrapper):
    """Flutter's bin/dart(.bat) is a wrapper: it shells out to pwsh, checks for
    SDK updates and can hang for minutes.  The real binary is in
    <flutter>/bin/cache/dart-sdk/bin/dart(.exe) -- always prefer that one.
    """
    bin_dir = os.path.dirname(os.path.abspath(wrapper))
    candidate = os.path.join(bin_dir, "cache", "dart-sdk", "bin", exe("dart"))
    return candidate if os.path.isfile(candidate) else None


def find_dart():
    """Return (path, source) of a usable dart executable, or (None, None)."""
    candidates = []

    sdk = os.environ.get("DART_SDK")
    if sdk:
        candidates.append((os.path.join(sdk, "bin", exe("dart")), "DART_SDK"))

    on_path = shutil.which("dart")
    if on_path:
        real = None if on_path.lower().endswith(".exe") else _real_dart_behind(on_path)
        if real:
            candidates.append((real, "Flutter SDK cache"))
        candidates.append((on_path, "PATH"))

    for wrapper in ("flutter", "dart"):
        found = shutil.which(wrapper)
        if found:
            real = _real_dart_behind(found)
            if real:
                candidates.append((real, "Flutter SDK"))

    if IS_WINDOWS:
        local = os.environ.get("LOCALAPPDATA") or os.path.expanduser("~")
        candidates.append((os.path.join(local, "Dart", "dart-sdk", "bin", "dart.exe"),
                           "installer default"))
        candidates.append((r"C:\tools\dart-sdk\bin\dart.exe", "chocolatey"))
    else:
        candidates += [
            ("/usr/lib/dart/bin/dart", "system package"),
            ("/usr/local/lib/dart/bin/dart", "system package"),
            ("/opt/dart-sdk/bin/dart", "/opt"),
            (os.path.expanduser("~/.local/dart/dart-sdk/bin/dart"), "user install"),
            (os.path.expanduser("~/dart-sdk/bin/dart"), "user install"),
        ]

    seen = set()
    for path, source in candidates:
        key = os.path.normcase(os.path.abspath(path))
        if key in seen:
            continue
        seen.add(key)
        if os.path.isfile(path):
            return path, source
    return None, None


def dart_version(path):
    """Ask the binary itself -- never parse `where` / `which` output."""
    _, text = run([path, "--version"], timeout=60)
    match = re.search(r"Dart SDK version:\s*(\d+)\.(\d+)\.(\d+)", text)
    return tuple(int(part) for part in match.groups()) if match else None


# ---------------------------------------------------------- 2. install SDK ---

def sdk_url():
    system = platform.system().lower()
    machine = platform.machine().lower()
    arch = "arm64" if machine in ("arm64", "aarch64") else "x64"
    os_name = {"windows": "windows", "darwin": "macos", "linux": "linux"}.get(system)
    if not os_name:
        raise SystemExit("[x] unsupported platform: " + system)
    return SDK_BASE + "/dartsdk-" + os_name + "-" + arch + "-release.zip"


def sdk_dir():
    if IS_WINDOWS:
        base = os.environ.get("LOCALAPPDATA") or os.path.expanduser("~")
        return os.path.join(base, "Dart")
    return os.path.expanduser("~/.local/dart")


def download(url, dest):
    print("       GET " + url)
    request = urllib.request.Request(url, headers={"User-Agent": "precipice-installer"})
    with urllib.request.urlopen(request, timeout=60) as response, open(dest, "wb") as out:
        total = int(response.headers.get("Content-Length") or 0)
        done = 0
        while True:
            chunk = response.read(1 << 20)
            if not chunk:
                break
            out.write(chunk)
            done += len(chunk)
            if total:
                print("\r       %3d%%  %d / %d MiB"
                      % (done * 100 // total, done >> 20, total >> 20),
                      end="", flush=True)
    if total:
        print()


def install_dart(assume_yes):
    """Official SDK zip into the user profile: no admin, no MSI, no system dirs."""
    target = os.path.join(sdk_dir(), "dart-sdk")
    dart_bin = os.path.join(target, "bin", exe("dart"))
    print("       Target: " + target)

    if not assume_yes and not ask("Download and install the Dart SDK now?"):
        return None

    os.makedirs(sdk_dir(), exist_ok=True)
    with tempfile.TemporaryDirectory(prefix="dart-sdk-") as tmp:
        archive = os.path.join(tmp, "dart-sdk.zip")
        try:
            download(sdk_url(), archive)
        except Exception as exc:
            print("[x] download failed: %s" % exc)
            return None

        print("       Extracting...")
        try:
            with zipfile.ZipFile(archive) as zf:
                zf.extractall(tmp)
        except Exception as exc:
            print("[x] extraction failed: %s" % exc)
            return None

        extracted = os.path.join(tmp, "dart-sdk")
        if not os.path.isfile(os.path.join(extracted, "bin", exe("dart"))):
            print("[x] unexpected archive layout, aborting")
            return None

        # Only replace a directory we recognise as a Dart SDK.
        if os.path.isdir(target):
            if not os.path.isfile(dart_bin):
                print("[x] %s exists but is not a Dart SDK, aborting" % target)
                return None
            shutil.rmtree(target, ignore_errors=True)

        shutil.move(extracted, target)

    if not IS_WINDOWS:
        # zipfile does not restore the executable bit.
        for root, _dirs, files in os.walk(target):
            for name in files:
                path = os.path.join(root, name)
                try:
                    os.chmod(path, os.stat(path).st_mode | 0o111)
                except OSError:
                    pass

    ensure_on_path(os.path.dirname(dart_bin))
    return dart_bin if os.path.isfile(dart_bin) else None


# ----------------------------------------------------------- 3. PATH glue ---

def _normalise(path):
    return os.path.normcase(os.path.abspath(path))


def ensure_on_path(directory):
    """Make `directory` usable right now and on the next login."""
    current = os.environ.get("PATH", "")
    entries = [p for p in current.split(os.pathsep) if p]
    if not any(_normalise(p) == _normalise(directory) for p in entries):
        os.environ["PATH"] = directory + os.pathsep + current
        print("       PATH (this process) += " + directory)

    if IS_WINDOWS:
        _add_to_user_path(directory)
    else:
        _add_to_shell_profile(directory)


def _add_to_user_path(directory):
    """Append to HKCU\\Environment\\Path -- no admin needed, survives reboot."""
    try:
        import winreg
    except ImportError:
        return
    key = winreg.OpenKey(winreg.HKEY_CURRENT_USER, "Environment", 0,
                         winreg.KEY_READ | winreg.KEY_WRITE)
    try:
        try:
            value, kind = winreg.QueryValueEx(key, "Path")
        except FileNotFoundError:
            value, kind = "", winreg.REG_EXPAND_SZ
        parts = [p for p in value.split(";") if p]
        if any(_normalise(p) == _normalise(directory) for p in parts if "%" not in p):
            return
        parts.append(directory)
        winreg.SetValueEx(key, "Path", 0, kind or winreg.REG_EXPAND_SZ, ";".join(parts))
        print("       PATH (user, persistent) += " + directory)
    finally:
        winreg.CloseKey(key)
    _broadcast_environment_change()


def _broadcast_environment_change():
    """Tell Explorer/other shells that the environment changed (best effort)."""
    try:
        import ctypes
        ctypes.windll.user32.SendMessageTimeoutW(
            0xFFFF, 0x001A, 0, "Environment", 0x0002, 5000, None)
    except Exception:
        pass


def _add_to_shell_profile(directory):
    line = 'export PATH="$PATH:' + directory + '"'
    for name in (".profile", ".zshrc", ".bashrc"):
        path = os.path.join(os.path.expanduser("~"), name)
        if not os.path.isfile(path):
            continue
        try:
            with open(path, "r", encoding="utf-8", errors="replace") as handle:
                if line in handle.read():
                    return
            with open(path, "a", encoding="utf-8") as handle:
                handle.write("\n# dart (precipice installer)\n" + line + "\n")
            print("       PATH (~/%s) += %s" % (name, directory))
            return
        except OSError:
            continue


# ------------------------------------------------------- 4. dart_frog CLI ---

def pub_cache_dir():
    if os.environ.get("PUB_CACHE"):
        return os.environ["PUB_CACHE"]
    if IS_WINDOWS:
        base = os.environ.get("LOCALAPPDATA") or os.path.expanduser("~")
        return os.path.join(base, "Pub", "Cache")
    return os.path.expanduser("~/.pub-cache")


def pub_bin_dir():
    """`dart pub global activate` drops the shims here -- often NOT on PATH."""
    return os.path.join(pub_cache_dir(), "bin")


def find_dart_frog():
    """Return the dart_frog shim path, or None.

    Do NOT detect it by running the command: on Windows dart_frog.bat spawns
    `dart`, takes seconds, and `dart_frog --version` prints only "1.2.14" --
    there is no "dart_frog" in the output to look for.
    """
    found = shutil.which("dart_frog")
    if found:
        return found
    shim = os.path.join(pub_bin_dir(), "dart_frog" + (".bat" if IS_WINDOWS else ""))
    return shim if os.path.isfile(shim) else None


PACKAGE_LINE = re.compile(r"^([A-Za-z0-9_]+)\s+(\d+\.\d+\.\d+(?:[-+][0-9A-Za-z.\-]+)?)$")


def global_packages(dart):
    """`dart pub global list` -> {"dart_frog_cli": "1.2.14", ...}.

    The command can also spew a stack trace (pub analytics failing to write its
    cache, for instance) and exits non-zero even on success, so only well
    formed "<package> <version>" lines are trusted.
    """
    _, text = run([dart, "pub", "global", "list"], timeout=120)
    packages = {}
    for line in text.splitlines():
        match = PACKAGE_LINE.match(line.strip())
        if match:
            packages[match.group(1)] = match.group(2)
    return packages


def install_dart_frog(dart, assume_yes):
    if not assume_yes and not ask("Install %s now?" % DART_FROG_PACKAGE):
        return None
    print("       Running: dart pub global activate " + DART_FROG_PACKAGE)
    code, text = run([dart, "pub", "global", "activate", DART_FROG_PACKAGE],
                     timeout=900)
    if code != 0:
        print("[x] pub global activate failed (exit %d)" % code)
        for line in text.strip().splitlines()[-8:]:
            print("       " + line)
        return None
    ensure_on_path(pub_bin_dir())
    return find_dart_frog()


# ------------------------------------------------------------- 5. config ---

CONFIG_PATH = os.path.join(os.path.dirname(os.path.abspath(__file__)),
                           "resources", "config.toml")


def generate_download_code(nbytes=32):
    """32 random bytes -> 43 base64url chars (`A-Za-z0-9-_`).

    Same shape as the hand-written sample in config.toml, and safe to paste
    into TOML, a URL or an `Authorization: Bearer` header without escaping.
    `secrets`, not `random`: this string is the only thing guarding
    `/download/*`, so it must not be predictable.
    """
    return secrets.token_urlsafe(nbytes)


def _toml_escape(value):
    return value.replace("\\", "\\\\").replace('"', '\\"')


def _string_pattern(key):
    return re.compile(
        r"^(\s*" + re.escape(key) + r"\s*=\s*)"   # key =
        r'("(?:[^"\\]|\\.)*"|[^\s#]+)'            # "value"
        r"(\s*#.*)?$"                             # optional trailing comment
    )


def _read_toml_token(path, key):
    """Raw right-hand side of a top-level scalar key, or None."""
    pattern = _string_pattern(key)
    with open(path, "r", encoding="utf-8") as handle:
        for line in handle:
            match = pattern.match(line.rstrip("\r\n"))
            if match:
                return match.group(2)
    return None


def read_toml_string(path, key):
    """Current value of a top-level string key, or None."""
    raw = _read_toml_token(path, key)
    if raw is None:
        return None
    if raw[:1] == raw[-1:] and raw[:1] in ("'", '"'):
        return raw[1:-1]
    return raw


def read_toml_int(path, key):
    """Current value of a top-level integer key, or None if absent / not an int."""
    raw = read_toml_string(path, key)
    if raw is None:
        return None
    try:
        return int(raw)
    except ValueError:
        return None


def _set_toml_scalar(path, key, rendered, comment=None):
    """Rewrite one `key = value` line in place; everything else survives.

    A missing key is appended at the end, together with `comment` so the file
    stays as self-documenting as the hand-written sample.
    """
    pattern = _string_pattern(key)

    with open(path, "r", encoding="utf-8") as handle:
        lines = handle.read().splitlines()

    for index, line in enumerate(lines):
        match = pattern.match(line)
        if match:
            lines[index] = match.group(1) + rendered + (match.group(3) or "")
            break
    else:
        suffix = ("  # " + comment) if comment else ""
        lines.append("%s = %s%s" % (key, rendered, suffix))

    with open(path, "w", encoding="utf-8", newline="\n") as handle:
        handle.write("\n".join(lines) + "\n")


def set_toml_string(path, key, value, comment=None):
    _set_toml_scalar(path, key, '"' + _toml_escape(value) + '"', comment)


def set_toml_int(path, key, value, comment=None):
    _set_toml_scalar(path, key, str(int(value)), comment)


def set_toml_array(path, key, values, indent="    "):
    """Rewrite `key = [...]` (it may span several lines) with a fresh array."""
    body = "[\n" + "".join('%s"%s",\n' % (indent, _toml_escape(v)) for v in values) + "]"
    pattern = re.compile(r"^([ \t]*" + re.escape(key) + r"[ \t]*=[ \t]*)\[[^\]]*\]",
                         re.MULTILINE)

    with open(path, "r", encoding="utf-8") as handle:
        text = handle.read()

    if pattern.search(text):
        text = pattern.sub(lambda m: m.group(1) + body, text, count=1)
    else:
        text = text.rstrip("\n") + "\n%s = %s\n" % (key, body)

    with open(path, "w", encoding="utf-8", newline="\n") as handle:
        handle.write(text)


# ------------------------------------------------------------- 6. docker ---

DOCKER_DESKTOP_URL = ("https://desktop.docker.com/win/main/amd64/"
                      "Docker%20Desktop%20Installer.exe")
DOCKER_MANUAL_URL = "https://docs.docker.com/engine/install/"
DOCKER_VERSION_RE = re.compile(r"Docker version\s+(\d+)\.(\d+)\.(\d+)")


def _docker_bin_dirs():
    if IS_WINDOWS:
        program_files = os.environ.get("ProgramFiles", r"C:\Program Files")
        return [os.path.join(program_files, "Docker", "Docker", "resources", "bin")]
    return ["/usr/local/bin", "/usr/bin", "/opt/homebrew/bin",
            os.path.expanduser("~/.docker/bin")]


def find_docker():
    """Return the docker CLI path, or None.

    Docker Desktop only appends its bin directory to PATH at login, so a fresh
    install is invisible to a process that started earlier -- check the well
    known directories as well.
    """
    found = shutil.which("docker")
    if found:
        return found
    for directory in _docker_bin_dirs():
        candidate = os.path.join(directory, exe("docker"))
        if os.path.isfile(candidate):
            return candidate
    return None


def docker_version(path):
    _, text = run([path, "--version"], timeout=60)
    match = DOCKER_VERSION_RE.search(text)
    return tuple(int(part) for part in match.groups()) if match else None


def docker_daemon_running(path):
    """`docker --version` works without a daemon; `docker info` does not.

    "installed but Docker Desktop is not started" is the most common state on
    Windows, and it is not the same thing as "not installed".
    """
    code, _ = run([path, "info", "--format", "{{.ServerVersion}}"], timeout=45)
    return code == 0


def check_docker():
    """-> (path or None, ready: bool, message or None)."""
    path = find_docker()
    if not path:
        return None, False, None

    version = docker_version(path)
    if version is None:
        return path, False, "%s did not report a Docker version" % path

    label = "Docker is installed. %s  (%s)" % (fmt(version), path)
    if not docker_daemon_running(path):
        return path, False, ("Docker is installed but the daemon is not running: %s"
                             % path)
    return path, True, label


def _run_elevated(path, params):
    """Trigger a UAC prompt and return immediately (the installer keeps running)."""
    try:
        import ctypes
        result = ctypes.windll.shell32.ShellExecuteW(
            None, "runas", path, params, None, 1)
        return result > 32          # <= 32 means the user declined / it failed
    except Exception:
        return False


def _wait_for_docker(seconds):
    """Docker Desktop installs for several minutes; poll for the CLI."""
    deadline = time.time() + seconds
    while time.time() < deadline:
        docker = find_docker()
        if docker:
            return docker
        try:
            time.sleep(10)
            print(".", end="", flush=True)
        except KeyboardInterrupt:
            print()
            return None
    return None


def _install_docker_windows():
    winget = shutil.which("winget")
    if winget:
        print("       Running: winget install --id Docker.DockerDesktop -e")
        code, text = run([winget, "install", "--id", "Docker.DockerDesktop", "-e",
                          "--accept-package-agreements",
                          "--accept-source-agreements"], timeout=1800)
        docker = find_docker()
        if docker:
            return docker
        print("[!] winget did not get Docker installed (exit %d)." % code)
        for line in text.strip().splitlines()[-5:]:
            print("       " + line)

    print("       Falling back to the official installer (~595 MiB, needs admin).")
    target = os.path.join(tempfile.gettempdir(), "DockerDesktopInstaller.exe")
    try:
        download(DOCKER_DESKTOP_URL, target)
    except Exception as exc:
        print("[x] download failed: %s" % exc)
        return None

    if not _run_elevated(target, "install --quiet --accept-license"):
        print("[x] the installer could not be started (UAC declined?).")
        print("    Download it manually: " + DOCKER_MANUAL_URL)
        return None

    print("       Waiting for Docker to appear (up to 5 minutes)")
    docker = _wait_for_docker(300)
    print()

    # The installer is ~600 MiB; do not leave it behind if the install worked.
    if docker:
        try:
            os.remove(target)
        except OSError:
            print("       Installer left at: " + target)
    else:
        print("       Installer kept at: " + target)
        print("       Run it manually if the silent install did not finish.")
    return docker


def install_docker(assume_yes):
    if not assume_yes and not ask("Download and install Docker now?"):
        return None

    system = platform.system().lower()
    if IS_WINDOWS:
        return _install_docker_windows()

    if system == "darwin" and shutil.which("brew"):
        print("       Running: brew install --cask docker")
        code, _ = run(["brew", "install", "--cask", "docker"], timeout=1800)
        return find_docker() if code == 0 else None

    if system == "linux" and hasattr(os, "geteuid") and os.geteuid() == 0:
        print("       Running: curl -fsSL https://get.docker.com | sh")
        code, _ = run(["sh", "-c", "curl -fsSL https://get.docker.com | sh"],
                      timeout=1800)
        return find_docker() if code == 0 else None

    print("       Install Docker manually, then run this script again:")
    print("         " + DOCKER_MANUAL_URL)
    if system == "linux":
        print("         curl -fsSL https://get.docker.com | sudo sh")
    return None


# --------------------------------------------------------------- 7. flow ---

def check_dart():
    """-> (path or None, message)."""
    path, source = find_dart()
    if not path:
        return None, None
    version = dart_version(path)
    if version is None:
        return None, path + " did not report a Dart version"
    if not (MIN_DART <= version < MAX_DART):
        return None, "Dart %s is out of range (need >= %s < %s): %s" % (
            fmt(version), fmt(MIN_DART), fmt(MAX_DART), path)
    return path, "Dart is installed. %s  (%s, via %s)" % (fmt(version), path, source)


def check_dart_frog(dart):
    """-> (shim or None, message).

    The shim on disk is the proof of installation; `pub global list` is only
    used to show a version, because it can fail for unrelated reasons.
    """
    shim = find_dart_frog()
    if not shim:
        return None, None
    packages = global_packages(dart) if dart else {}
    return shim, "Dart Frog is installed. %s  (%s)" % (
        packages.get(DART_FROG_PACKAGE, "version unknown"), shim)


def main():
    configure_console()
    flags = set(sys.argv[1:])
    check_only = "--check" in flags
    assume_yes = "--yes" in flags or "-y" in flags

    print("""
Welcome to use Precipice Server Installer.
[1] Checking for Precipice Server requirements...""")

    dart, message = check_dart()
    if dart:
        print("[%s] %s" % (GOOD, message))
    else:
        if message:
            print("[!] " + message)
        print("[x] Dart is not installed.")

    shim = None
    if dart:
        shim, message = check_dart_frog(dart)
        if shim:
            print("[%s] %s" % (GOOD, message))
        else:
            print("[x] Dart Frog is not installed.")
    else:
        print("[x] Dart Frog is not installed.")

    docker, docker_ready, message = check_docker()
    if docker_ready:
        print("[%s] %s" % (GOOD, message))
    elif docker:
        print("[!] " + message)
        print("[x] Docker is not ready.")
    else:
        print("[x] Docker is not installed.")

    if dart and shim and docker_ready:
        print("[%s] Precipice Server requirements are met." % GOOD)
        return 0

    if check_only:
        print("[x] Precipice Server requirements are not met.")
        return 1

    if assume_yes:
        allow = "y"
    else:
        try:
            allow = input("[?] Do you want to install the missing requirements? (y/n): ")
        except (EOFError, KeyboardInterrupt):
            print()
            return 1
    if allow.strip().lower() != "y":
        print("[x] Precipice Server requirements are not met.")
        return 1

    print("[2] Installing Precipice Server requirements...")

    # -- Dart ---------------------------------------------------------------
    if not dart:
        dart = install_dart(assume_yes)
        if not dart:
            print("[x] Dart installation failed.")
            return 1
        # No new shell needed: install_dart() already fixed os.environ["PATH"].
        version = dart_version(dart)
        if not version:
            print("[x] freshly installed Dart does not run: " + dart)
            return 1
        print("[%s] Dart is installed. %s  (%s)" % (GOOD, fmt(version), dart))

    # -- dart_frog ----------------------------------------------------------
    if not shim:
        shim = install_dart_frog(dart, assume_yes)
        if not shim:
            print("[x] Dart Frog installation failed.")
            return 1
        packages = global_packages(dart)
        print("[%s] Dart Frog is installed. %s  (%s)" % (
            GOOD, packages.get(DART_FROG_PACKAGE, "?"), shim))

    # -- Docker -------------------------------------------------------------
    if not docker_ready:
        if docker:
            print("[!] Docker is installed but not running.")
            print("    Start Docker Desktop, wait for the whale icon, then re-run.")
        else:
            docker = install_docker(assume_yes)
            if docker:
                docker_ready = docker_daemon_running(docker)
                if docker_ready:
                    print("[%s] Docker is installed. %s  (%s)" % (
                        GOOD, fmt(docker_version(docker) or (0, 0, 0)), docker))
                else:
                    print("[!] Docker is installed but the daemon is not running yet.")
                    print("    Start Docker Desktop once, then run this script again.")
            else:
                print("[!] Docker was not installed. The server still runs with")
                print("    `dart pub global run dart_frog_cli:dart_frog dev`,")
                print("    but `dart_frog build` needs Docker.")

    if docker_ready:
        print("[%s] Precipice Server requirements are met." % GOOD)
    else:
        print("[!] Dart and Dart Frog are ready; Docker still needs attention.")
    print("    Next: dart pub get")

    print("[3] Configuring the server...")
    if not os.path.isfile(CONFIG_PATH):
        print("[!] %s is missing. Copy config.example.toml to config.toml first."
              % CONFIG_PATH)
        return 1

    password = input("[?] Enter the server password: ").strip()
    if password:
        set_toml_string(CONFIG_PATH, "password", password)

    mc_dir = input("[?] Enter the Minecraft server directory: ").strip()
    if mc_dir:
        if os.path.isdir(mc_dir):
            set_toml_string(CONFIG_PATH, "minecraftDir", mc_dir)
        else:
            print("[!] %s does not exist, keeping the current value." % mc_dir)

    covered = [part.strip() for part in input(
        "[?] Enter the directories to cover (comma-separated): ").split(",")
        if part.strip()]
    if covered:
        set_toml_array(CONFIG_PATH, "coveredDirs", covered)

    # Optional: sync.dart falls back to 4 threads when the key is missing.
    threads = prompt_optional_int("Copy thread count",
                                  read_toml_int(CONFIG_PATH, "copyThreadCount"),
                                  default=4)
    if threads is not None:
        cores = os.cpu_count() or 1
        if threads > cores:
            print("[!] %d threads is more than the %d CPU cores on this machine."
                  % (threads, cores))
        set_toml_int(CONFIG_PATH, "copyThreadCount", threads,
                     comment="The number of threads used for copying files.")

    current = read_toml_string(CONFIG_PATH, "downloadCode")
    if current:
        answer = input("[?] Download code (press Enter to keep the current one): ").strip()
        download_code = answer or current
    else:
        answer = input("[?] Download code (press Enter to generate one): ").strip()
        download_code = answer or generate_download_code()
    set_toml_string(CONFIG_PATH, "downloadCode", download_code)

    if not answer:
        print("[*] Download code: %s" % download_code)
        print("    Clients send it as the header: Authorization: Bearer <code>")

    # Optional: routes/download/index.dart imposes no limit when the key is absent.
    max_packs = prompt_optional_int("Max download pack count",
                                    read_toml_int(CONFIG_PATH, "maxDownloadPackCount"))
    if max_packs is not None:
        set_toml_int(CONFIG_PATH, "maxDownloadPackCount", max_packs,
                     comment="Files per /download request; omit for no limit.")

    print("[%s] Configuration written to %s" % (GOOD, CONFIG_PATH))

    print("[!] The settings also need to be set in the Minecraft client mod.")
    return 0


if __name__ == "__main__":
    sys.exit(main())
