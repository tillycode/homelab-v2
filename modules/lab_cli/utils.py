import functools
from pathlib import Path


def search_upwards_for_file(directory: Path, filename: str) -> Path | None:
    root = Path(directory.root)
    while directory != root:
        attempt = directory / filename
        if attempt.exists():
            return directory
        directory = directory.parent
    return None


@functools.cache
def get_root_directory() -> Path:
    root = search_upwards_for_file(Path.cwd(), "flake.nix")
    if root is None:
        raise FileNotFoundError("flake.nix not found")
    return root
