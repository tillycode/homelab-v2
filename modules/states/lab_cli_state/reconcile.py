import difflib
import subprocess
from pathlib import Path

import click
from colorama import Fore, Style
from pydantic import BaseModel, TypeAdapter


class StateMeta(BaseModel):
    description: str
    disabled: bool


state_meta_schema = TypeAdapter(dict[str, StateMeta])


def reconcile(root: Path, output: Path, *, write: bool, quiet: bool) -> bool:
    metas = state_meta_schema.validate_json((output / "meta.json").read_bytes())
    any_disabled = False
    any_changed = False
    title_width = (
        max(len(name) + len(meta.description) for name, meta in metas.items()) + 3
    )
    for name, meta in metas.items():
        title = (
            f"{Style.BRIGHT}{Fore.YELLOW}{name}{Style.RESET_ALL} "
            f"{Style.DIM}({meta.description}){Style.RESET_ALL}"
            f"{' ' * (title_width - len(name) - len(meta.description))}"
        )
        if meta.disabled:
            any_disabled = True
            if not quiet:
                click.echo(f"{title}{Style.BRIGHT}{Fore.RED}disabled{Style.RESET_ALL}")
            continue
        new_path = output / "states" / name
        if not new_path.is_file():
            raise ValueError(f"Generator {name} doesn't produce a file")
        if new_path.parent != output / "states":
            raise ValueError(f"Generator {name} is a nested path")
        old_path = root / "states" / name
        new_content = new_path.read_bytes()
        old_content = old_path.read_bytes() if old_path.exists() else None
        if old_content == new_content:
            if not quiet:
                click.echo(
                    f"{title}{Style.BRIGHT}{Fore.GREEN}unchanged{Style.RESET_ALL}"
                )
            continue
        any_changed = True
        if not quiet:
            click.echo(f"{title}{Style.BRIGHT}{Fore.RED}changed{Style.RESET_ALL}")
            diff = difflib.unified_diff(
                (old_content or b"").decode().splitlines(),
                new_content.decode().splitlines(),
            )
            next(diff, None)
            next(diff, None)
            next(diff, None)
            for line in diff:
                if line.startswith("+"):
                    line = f"  {Fore.GREEN}{line}{Style.RESET_ALL}"
                elif line.startswith("-"):
                    line = f"  {Fore.RED}{line}{Style.RESET_ALL}"
                else:
                    line = f"  {line}"
                click.echo(line)
        if write:
            old_path.write_bytes(new_content)
            subprocess.run(
                ["git", "--literal-pathspecs", "add", "-N", "--", str(old_path)],
                check=True,
                cwd=root,
            )
    for item in (root / "states").iterdir():
        if item.name != ".gitkeep" and item.name not in metas:
            if not quiet:
                title = (
                    f"{Style.BRIGHT}{Fore.YELLOW}{item.name}{Style.RESET_ALL}"
                    f"{' ' * (title_width - len(item.name) + 3)}"
                )
                click.echo(f"{title}{Style.BRIGHT}{Fore.RED}stale{Style.RESET_ALL}")
            if write:
                item.unlink()
    return any_disabled or any_changed


if __name__ == "__main__":

    @click.command()
    @click.option("--root", type=click.Path(path_type=Path), required=True)
    @click.option("--drv-output", type=click.Path(path_type=Path), required=True)
    def show(root: Path, drv_output: Path) -> None:
        if reconcile(root, drv_output, write=False, quiet=False):
            raise click.exceptions.Exit(3)

    show()
