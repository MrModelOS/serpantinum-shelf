"""Read a JSON list of local file URLs on stdin. Publish one ZIP and print its URL."""

import errno
import json
import os
import re
import secrets
import shutil
import signal
import stat
import sys
import time
import zipfile
from contextlib import contextmanager
from pathlib import Path
from urllib.parse import unquote


class UnsafeEntry(ValueError):
    pass


def check_name(name):
    # Backslashes and drive prefixes can change the extraction path on other systems.
    if name in ("", ".", "..") or "\0" in name or "\\" in name or re.match(r"^[a-zA-Z]:", name):
        raise UnsafeEntry


def local_path(url):
    if not isinstance(url, str):
        raise UnsafeEntry
    match = re.fullmatch(r"file://(?:localhost)?(/[^?#\x00-\x1f\x7f]*)", url, re.I | re.ASCII)
    if not match or re.search(r"%(?![\da-fA-F]{2})|%2[fF]", url, re.ASCII):
        raise UnsafeEntry
    path = unquote(match[1], errors="strict")
    if path.endswith("/"):
        path = path[:-1]
    for part in path.split("/")[1:]:
        check_name(part)
    if not path:
        raise UnsafeEntry
    return Path(path)


@contextmanager
def directory(path, *, create=False):
    # Walk by descriptor so even intermediate symlinks can't redirect a request.
    flags = os.O_PATH | os.O_DIRECTORY | os.O_NOFOLLOW
    fd = os.open("/", flags)
    try:
        for part in path.parts[1:]:
            check_name(part)
            try:
                child = os.open(part, flags, dir_fd=fd)
            except FileNotFoundError:
                if not create:
                    raise
                try:
                    os.mkdir(part, mode=0o700, dir_fd=fd)
                except FileExistsError:
                    pass  # Another session created it. Still reopen without following links.
                child = os.open(part, flags, dir_fd=fd)
            except NotADirectoryError as error:
                raise UnsafeEntry from error
            os.close(fd)
            fd = child
        yield fd
    finally:
        os.close(fd)


def unique_name(name, is_dir, used):
    stem, suffix = (name, "") if is_dir else os.path.splitext(name)
    candidate = name
    while candidate in used:
        used[name] += 1
        candidate = f"{stem} ({used[name]}){suffix}"
    used[candidate] = 1
    return candidate


def add_entry(archive, parent, name, prefix, output, roots=None):
    check_name(name)
    info = os.stat(name, dir_fd=parent, follow_symlinks=False)
    is_dir = stat.S_ISDIR(info.st_mode)
    if os.path.samestat(info, output) or not (is_dir or stat.S_ISREG(info.st_mode)):
        raise UnsafeEntry
    member = prefix + (unique_name(name, is_dir, roots) if roots is not None else name)
    flags = os.O_RDONLY | os.O_NOFOLLOW | os.O_NONBLOCK | os.O_NOCTTY
    fd = os.open(name, flags, dir_fd=parent)
    try:
        if not os.path.samestat(info, os.fstat(fd)):
            raise UnsafeEntry
        if is_dir:
            member += "/"
            archive.writestr(member, b"")
            with os.scandir(fd) as children:
                for child in children:
                    add_entry(archive, fd, child.name, member, output)
        else:
            entry = zipfile.ZipInfo(member)
            modified = time.localtime(info.st_mtime)
            if 1980 <= modified.tm_year <= 2107:
                entry.date_time = modified[:6]
            entry.external_attr = (stat.S_IFREG | (info.st_mode & 0o777)) << 16
            entry.file_size = info.st_size
            entry.compress_type = zipfile.ZIP_DEFLATED
            with os.fdopen(fd, "rb", closefd=False) as source, archive.open(entry, "w") as target:
                shutil.copyfileobj(source, target, 256 * 1024)
    finally:
        os.close(fd)
    return is_dir


@contextmanager
def pending_archive(folder):
    # The session directory is normally tmpfs. With O_TMPFILE a shell crash
    # or SIGKILL releases the space without exposing an incomplete archive.
    name = None
    try:
        fd = os.open(".", os.O_TMPFILE | os.O_WRONLY, 0o600, dir_fd=folder)
    except OSError as error:
        if error.errno not in (errno.EOPNOTSUPP, errno.EISDIR, errno.EINVAL):
            raise
        name = ".Shelf-" + secrets.token_hex(6) + ".part"
        fd = os.open(name, os.O_CREAT | os.O_EXCL | os.O_WRONLY, 0o600, dir_fd=folder)
    try:
        with os.fdopen(fd, "wb") as stream:
            yield stream, name or f"/proc/self/fd/{fd}"
    finally:
        if name:
            os.unlink(name, dir_fd=folder)


def publish(folder, partial, stem):
    # Link only a complete file. If another job won the name, try the next suffix.
    dated = time.strftime("Shelf %Y-%m-%d %H-%M-%S")
    stem = stem or dated
    number = 1
    while True:
        final = f"{stem}.zip" if number == 1 else f"{stem} ({number}).zip"
        try:
            os.link(partial, final, src_dir_fd=folder, dst_dir_fd=folder)
            return final
        except FileExistsError:
            number += 1
        except OSError as error:
            if error.errno != errno.ENAMETOOLONG or stem == dated:
                raise
            stem = dated
            number = 1


def pack(destination, urls):
    if not destination.is_absolute() or not isinstance(urls, list) or not urls:
        raise UnsafeEntry
    paths = [local_path(url) for url in urls]
    if any(path == destination or path in destination.parents for path in paths):
        raise UnsafeEntry

    with directory(destination, create=True) as folder:
        output = os.fstat(folder)
        if output.st_uid != os.getuid() or output.st_mode & 0o077:
            raise UnsafeEntry
        with pending_archive(folder) as (stream, partial):
            with zipfile.ZipFile(stream, "w") as archive:
                roots = {}
                stem = None
                for path in paths:
                    with directory(path.parent) as parent:
                        is_dir = add_entry(archive, parent, path.name, "", output, roots)
                    if len(paths) == 1:
                        stem = path.name if is_dir else path.stem
            stream.flush()
            final = publish(folder, partial, stem)
    return (destination / final).as_uri()


def terminate(signum, frame):
    # Unwind pack() so its finally block removes this job's partial file.
    raise SystemExit(1)


if __name__ == "__main__":
    signal.signal(signal.SIGTERM, terminate)
    try:
        print(pack(Path(sys.argv[1]), json.load(sys.stdin)))
    except UnsafeEntry:
        sys.exit(3)
    except (OSError, ValueError, RuntimeError, zipfile.LargeZipFile):
        sys.exit(1)
