import asyncio
import functools
import subprocess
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


def async_run(f):
    @functools.wraps(f)
    def wrapper(*args, **kwargs):
        return asyncio.run(f(*args, **kwargs))

    return wrapper


async def run(
    *args: str,
    cwd: str | None = None,
    env: dict[str, str] | None = None,
    input: bytes | None = None,
    stdout: int | None = asyncio.subprocess.PIPE,
    stderr: int | None = None,
) -> bytes:
    process = await asyncio.create_subprocess_exec(
        *args,
        cwd=cwd,
        env=env,
        stdin=None if input is None else asyncio.subprocess.PIPE,
        stdout=stdout,
        stderr=stderr,
    )
    output, error = await process.communicate(input)
    if process.returncode is not None and process.returncode != 0:
        raise subprocess.CalledProcessError(
            process.returncode,
            list(args),
            output,
            error,
        )

    return output or b""
