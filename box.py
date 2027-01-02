"""Locks a file with a random key, or opens it again: box.py lock|open <in> <out>. The key comes from BUILD_KEY."""
import hashlib, hmac, os, pathlib, shutil, subprocess, sys


def _keys():
    key = os.environ["BUILD_KEY"].strip()
    if len(key) < 64:
        raise SystemExit("BUILD_KEY is missing or too short.")
    return [hmac.new(key.encode(), use, hashlib.sha256).hexdigest() for use in (b"lock", b"tag")]


def openssl():
    """On Windows it comes with Git, which only Git's own window knows."""
    found = shutil.which("openssl")
    if not found and shutil.which("git"):
        place = pathlib.Path(subprocess.run(["git", "--exec-path"], capture_output=True, text=True).stdout.strip())
        for folder in place.parents:
            for inside in ("usr/bin/openssl.exe", "mingw64/bin/openssl.exe", "bin/openssl.exe"):
                if (folder / inside).exists():
                    return str(folder / inside)
    return found


def _cipher(data, how):
    # The key is random already, so stretching it would add nothing.
    done = subprocess.run([openssl() or "openssl", "enc", how, "-aes-256-cbc", "-pbkdf2", "-iter", "1", "-md", "sha256", "-salt", "-pass", "env:BOX_PASS"], input=data, capture_output=True, env={**os.environ, "BOX_PASS": _keys()[0]})
    if done.returncode:
        raise SystemExit("openssl failed.")
    return done.stdout


def lock(data):
    body = _cipher(data, "-e")
    return hmac.new(_keys()[1].encode(), body, hashlib.sha256).digest() + body


def open_(data):
    if not hmac.compare_digest(data[:32], hmac.new(_keys()[1].encode(), data[32:], hashlib.sha256).digest()):
        raise SystemExit("Changed, or locked with another key.")
    return _cipher(data[32:], "-d")


if __name__ == "__main__":
    what, given, out = sys.argv[1:]
    pathlib.Path(out).write_bytes((lock if what == "lock" else open_)(pathlib.Path(given).read_bytes()))
