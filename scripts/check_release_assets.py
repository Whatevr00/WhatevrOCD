"""Verify that the release ZIP contains the current addon files and assets."""

import sys
from pathlib import Path
from zipfile import ZipFile


def expected_files(root):
    toc_files = list(root.glob("*.toc"))
    if len(toc_files) != 1:
        raise ValueError("Expected one addon TOC at the repository root")
    toc = toc_files[0]
    addon = toc.stem
    yield f"{addon}/{toc.name}", toc
    for raw_line in toc.read_text(encoding="utf-8-sig").splitlines():
        line = raw_line.strip()
        if line and not line.startswith("#"):
            line = line.replace("\\", "/")
            yield f"{addon}/{line}", root / line
    for directory in ("Fonts", "Textures"):
        for source in sorted((root / directory).rglob("*")):
            if source.is_file():
                yield f"{addon}/{source.relative_to(root).as_posix()}", source
    for companion in ("FarmHud", "TestFlight", "WhatevrProfs"):
        directory = root / "local-addons" / companion
        for source in sorted(directory.rglob("*")):
            if source.is_file():
                yield f"{companion}/{source.relative_to(directory).as_posix()}", source


def verify_archive(archive, root):
    expected = dict(expected_files(root))
    with ZipFile(archive) as package:
        names = set(package.namelist())
        for member, source in expected.items():
            if member not in names:
                raise ValueError(f"Missing release file: {member}")
            if package.read(member) != source.read_bytes():
                raise ValueError(f"Release file differs from source: {member}")
    return len(expected)


if __name__ == "__main__":
    if len(sys.argv) != 2:
        raise SystemExit("Usage: check_release_assets.py <release.zip>")
    try:
        count = verify_archive(Path(sys.argv[1]), Path(__file__).resolve().parent.parent)
    except (OSError, ValueError, KeyError) as error:
        raise SystemExit(str(error)) from error
    print(f"Verified {count} release files, including fonts and textures.")
