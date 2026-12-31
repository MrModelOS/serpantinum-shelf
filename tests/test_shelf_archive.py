import json
import os
import stat
import subprocess
import sys
import tempfile
import unittest
import zipfile
from pathlib import Path
from urllib.parse import unquote, urlsplit


HELPER = Path(__file__).resolve().parents[1] / "archive.py"


class ShelfArchiveTests(unittest.TestCase):
    def setUp(self):
        temp = tempfile.TemporaryDirectory()
        self.addCleanup(temp.cleanup)
        self.root = Path(temp.name).resolve()
        self.output = self.root / "сеанс #1%" / "archives"

    def run_helper(self, *urls, expected=0):
        result = subprocess.run(
            [sys.executable, "-I", str(HELPER), str(self.output)],
            input=json.dumps(urls, ensure_ascii=False), capture_output=True, text=True, timeout=5,
        )
        self.assertEqual(result.returncode, expected, result.stderr)
        if expected:
            self.assertEqual(result.stdout, "")
            return
        uri = result.stdout.strip()
        path = Path(unquote(urlsplit(uri).path))
        self.assertEqual(uri, path.as_uri())
        self.assertEqual(path.parent, self.output)
        return path

    def test_local_urls_preserve_names_and_distinguish_collisions(self):
        name = "отчёт #1 50% %20 '$(date)'.txt"
        left = self.root / name
        right = self.root / "other" / name
        right.parent.mkdir()
        left.write_bytes(b"first")
        right.write_bytes(b"second")
        path = self.run_helper(left.as_uri(), right.as_uri().replace("file://", "file://localhost"))
        self.assertRegex(path.name, r"^Shelf \d{4}-\d\d-\d\d \d\d-\d\d-\d\d\.zip$")
        with zipfile.ZipFile(path) as archive:
            self.assertEqual(archive.namelist(), [name, left.stem + " (2).txt"])
            self.assertEqual(archive.read(name), b"first")
            self.assertEqual(archive.read(left.stem + " (2).txt"), b"second")
        self.assertEqual(left.read_bytes(), b"first")
        self.assertEqual(right.read_bytes(), b"second")
        self.assertEqual(stat.S_IMODE(path.stat().st_mode), 0o600)
        self.assertEqual(stat.S_IMODE(self.output.stat().st_mode), 0o700)

    def test_nested_directories_and_empty_folders_keep_distinct_roots(self):
        first = self.root / "first" / "photos"
        second = self.root / "second" / "photos"
        (first / "empty").mkdir(parents=True)
        (second / "nested").mkdir(parents=True)
        (second / "nested" / "фото #2").write_bytes(b"image")
        path = self.run_helper(first.as_uri() + "/", second.as_uri())
        with zipfile.ZipFile(path) as archive:
            self.assertCountEqual(archive.namelist(), [
                "photos/", "photos/empty/", "photos (2)/", "photos (2)/nested/",
                "photos (2)/nested/фото #2",
            ])
            self.assertEqual(archive.read("photos (2)/nested/фото #2"), b"image")

    def test_dotted_folder_keeps_its_full_name(self):
        folder = self.root / "Отпуск.2026"
        folder.mkdir()
        (folder / "план.txt").write_bytes(b"plans")
        path = self.run_helper(folder.as_uri() + "/")
        self.assertEqual(path.name, "Отпуск.2026.zip")
        with zipfile.ZipFile(path) as archive:
            self.assertEqual(archive.read("Отпуск.2026/план.txt"), b"plans")

    def test_repeated_singleton_never_overwrites_a_previous_zip(self):
        source = self.root / "черновик #1.txt"
        source.write_bytes(b"first")
        first = self.run_helper(source.as_uri())
        source.write_bytes(b"second")
        second = self.run_helper(source.as_uri())
        self.assertEqual(first.name, "черновик #1.zip")
        self.assertEqual(second.name, "черновик #1 (2).zip")
        with zipfile.ZipFile(first) as archive:
            self.assertEqual(archive.read(source.name), b"first")
        with zipfile.ZipFile(second) as archive:
            self.assertEqual(archive.read(source.name), b"second")

    def test_long_stem_falls_back_to_dated_archive(self):
        source = self.root / ("я" * 127)
        source.write_bytes(b"long")
        path = self.run_helper(source.as_uri())
        self.assertRegex(path.name, r"^Shelf \d{4}-\d\d-\d\d \d\d-\d\d-\d\d\.zip$")
        with zipfile.ZipFile(path) as archive:
            self.assertEqual(archive.read(source.name), b"long")

    def test_missing_source_cleans_only_current_partial(self):
        source = self.root / "draft"
        source.write_bytes(b"before")
        first = self.run_helper(source.as_uri())
        unrelated = self.output / ".other.part"
        unrelated.write_bytes(b"in progress")
        self.run_helper(source.as_uri(), (self.root / "missing").as_uri(), expected=1)
        self.assertCountEqual(self.output.iterdir(), [first, unrelated])
        with zipfile.ZipFile(first) as archive:
            self.assertEqual(archive.read("draft"), b"before")
        self.assertEqual(unrelated.read_bytes(), b"in progress")
        self.assertEqual(source.read_bytes(), b"before")

    def test_refuses_remote_malformed_and_traversing_urls(self):
        base = self.root.as_uri()
        for url in (
            "https://example.org/a", "file://remote/etc/passwd", "file:////remote/share",
            base + "/%2e%2e/other", base + "/..%5Cescape", base + "/a%2fb",
            base + "/x#fragment", base + "/x%00", base + "/x%xx",
        ):
            with self.subTest(url=url):
                self.run_helper(url, expected=3)

    def test_refuses_symlinks_special_files_and_output_recursion(self):
        original = self.root / "original"
        original.write_bytes(b"private")
        directory = self.root / "source"
        directory.mkdir()
        (directory / "link").symlink_to(original)
        alias = self.root / "alias"
        alias.symlink_to(self.root, target_is_directory=True)
        fifo = self.root / "pipe"
        os.mkfifo(fifo)
        self.output.mkdir(mode=0o700, parents=True)
        for source in (directory, alias / "original", fifo, self.output, self.root):
            with self.subTest(source=source):
                self.run_helper(original.as_uri(), source.as_uri(), expected=3)
                self.assertEqual(list(self.output.iterdir()), [])
        self.assertEqual(original.read_bytes(), b"private")


if __name__ == "__main__":
    unittest.main()
