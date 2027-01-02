import fcntl
import itertools
import os
import subprocess
from collections.abc import Generator
from contextlib import contextmanager, nullcontext
from pathlib import Path
from tempfile import TemporaryDirectory

import click
from colorama import Fore, Style
from lab_cli import cli
from lab_cli.utils import get_root_directory
from prompt_toolkit.shortcuts import confirm

from .reconcile import (
    Action,
    Context,
    DiffState,
    Manifest,
    PromptAction,
    Reconciler,
    SecretFileDiff,
    SopsAction,
    SourceSecretFile,
)


@cli.group()
def secret() -> None:
    """Manage Secrets"""


DIFF_STYLES: dict[DiffState, str] = {
    DiffState.ADD: Fore.GREEN + "+ ",
    DiffState.REMOVE: Fore.RED + "- ",
    DiffState.CHANGE: Fore.YELLOW + "~ ",
}


def print_file_diffs(entry: str, diffs: dict[str, SecretFileDiff], width: int) -> None:
    click.echo(f"{Style.BRIGHT}{entry}{Style.RESET_ALL}")
    for name, diff in diffs.items():
        entry = f"{DIFF_STYLES[diff.state]}{name}{Style.RESET_ALL}"
        if diff.comment is not None:
            entry += f"{' ' * (width - len(name))}{Style.DIM}({diff.comment}){Style.RESET_ALL}"
        click.echo(entry)
        for secret, secret_diff in diff.secrets.items():
            entry = f"    {DIFF_STYLES[secret_diff.state]}{secret}{Style.RESET_ALL}"
            if secret_diff.comment is not None:
                entry += f"{' ' * (width - 4 - len(secret))}{Style.DIM}({secret_diff.comment}){Style.RESET_ALL}"
            click.echo(entry)
    click.echo()


@contextmanager
def lock_secrets(root: Path) -> Generator[None]:
    lock = os.open(root / "secrets", os.O_RDONLY | os.O_DIRECTORY)
    try:
        fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
    except BlockingIOError as exc:
        raise click.ClickException("Another secret edit is running.") from exc
    else:
        yield
    finally:
        os.close(lock)


@contextmanager
def build_manifest(root: Path) -> Generator[Path]:
    with TemporaryDirectory() as tmp:
        manifest_path = Path(tmp) / "secret-manifest"
        subprocess.run(
            [
                "nix",
                "build",
                ".#secret-manifest",
                "--no-warn-dirty",
                "--out-link",
                manifest_path,
            ],
            cwd=root,
            check=True,
        )
        yield manifest_path


def apply_actions(actions: list[Action], context: Context) -> None:
    for action in actions:
        if isinstance(action, PromptAction):
            action.apply(context)
            click.echo()
        else:
            click.echo(action.description())
            action.apply(context)


def reconcile(
    *,
    apply: bool = False,
    quiet: bool = False,
    yes: bool = False,
) -> bool:
    root = get_root_directory()
    lock = lock_secrets(root) if apply else nullcontext()
    with lock, build_manifest(root) as manifest_path:
        try:
            diffs, plan = Reconciler(root, manifest_path).plan()
            if not diffs.sources and not diffs.hosts:
                if not quiet:
                    click.echo(
                        f"{Fore.GREEN}All secrets are up-to-date!{Style.RESET_ALL}"
                    )
                return True

            if not quiet:
                title_width = 3 + max(
                    max(
                        len(name)
                        for name in itertools.chain(diffs.sources, diffs.hosts)
                    ),
                    4
                    + max(
                        (
                            len(name)
                            for diff in itertools.chain(
                                diffs.sources.values(), diffs.hosts.values()
                            )
                            for name in diff.secrets
                        ),
                        default=0,
                    ),
                )
                if diffs.sources:
                    print_file_diffs("Source Secrets", diffs.sources, title_width)
                if diffs.hosts:
                    print_file_diffs("Host Secrets", diffs.hosts, title_width)
            if not apply:
                click.echo(f"{Style.BRIGHT}Planned Actions{Style.RESET_ALL}")
                for action in plan.actions:
                    click.echo(action.description())
            else:
                if not yes and not confirm("Continue?"):
                    raise click.exceptions.Exit(2)
                apply_actions(plan.actions, plan.context)
            return False
        except (OSError, ValueError) as exc:
            raise click.ClickException(str(exc)) from exc


quiet_option = click.option("--quiet", is_flag=True, help="Skip the diff display.")


@secret.command()
@quiet_option
def show(quiet: bool) -> None:
    """Show pending changes to the secrets."""
    reconcile(quiet=quiet)


@secret.command()
@quiet_option
@click.option("--yes", is_flag=True, help="Skip confirmation prompt.")
def apply(quiet: bool, yes: bool) -> None:
    """Apply pending changes to the secrets."""
    reconcile(apply=True, quiet=quiet, yes=yes)


@secret.command()
@click.argument("key", required=True, help="The secret key to edit.")
def edit(key: str) -> None:
    """Edit one secret."""
    root = get_root_directory()
    with lock_secrets(root), build_manifest(root) as manifest_path:
        try:
            manifest = Manifest.model_validate_json(manifest_path.read_bytes())
            secret = manifest.secrets.get(key)
            if secret is None:
                raise ValueError(f"Secret '{key}' not found.")
            if secret.compute is not None:
                raise ValueError(
                    f"Secret '{key}' is computed. Edit '{secret.compute.input}' instead."
                )

            name, local_key = key.split("/", 1)
            path = root / "secrets" / "sources" / f"{name}.yaml"
            source = SourceSecretFile.load(path) if path.is_file() else None
            if source is not None and source.keys != manifest.keys:
                raise ValueError(
                    "Source recipients changed. Run 'lab secret apply' first."
                )

            actions = list[Action]()
            if source is not None and local_key in source.secrets:
                actions.append(
                    SopsAction(
                        f"source {name}",
                        path=manifest.path,
                        old_content=source.content,
                        read={local_key: key},
                    ),
                )
            actions += [
                PromptAction(key, secret.prompt, edit=True),
                SopsAction(
                    f"source {name}",
                    path=manifest.path,
                    destination=path,
                    old_content=source.content if source else None,
                    keys=None if source else manifest.keys,
                    write={local_key: key},
                ),
            ]
            apply_actions(actions, Context(values={}, versions={}))
        except (OSError, ValueError) as exc:
            raise click.ClickException(str(exc)) from exc
