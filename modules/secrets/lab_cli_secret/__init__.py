import fcntl
import itertools
import os
import subprocess
from contextlib import ExitStack
from pathlib import Path
from tempfile import TemporaryDirectory

import click
from colorama import Fore, Style
from lab_cli import cli
from lab_cli.utils import get_root_directory
from prompt_toolkit.shortcuts import confirm

from .reconcile import DiffState, PromptAction, Reconciler, SecretFileDiff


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


def reconcile(
    *,
    apply: bool = False,
    quiet: bool = False,
    yes: bool = False,
) -> bool:
    root = get_root_directory()
    with TemporaryDirectory() as tmp, ExitStack() as stack:
        if apply:
            lock = os.open(root / "secrets", os.O_RDONLY | os.O_DIRECTORY)
            stack.callback(os.close, lock)
            try:
                fcntl.flock(lock, fcntl.LOCK_EX | fcntl.LOCK_NB)
            except BlockingIOError as exc:
                raise click.ClickException("Another secret apply is running.") from exc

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
                for action in plan.actions:
                    if isinstance(action, PromptAction):
                        action.apply(plan.context)
                        click.echo()
                    else:
                        click.echo(action.description())
                        action.apply(plan.context)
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
