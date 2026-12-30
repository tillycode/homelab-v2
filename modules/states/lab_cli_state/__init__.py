import subprocess
from pathlib import Path
from tempfile import TemporaryDirectory

import click
from colorama import Fore, Style
from lab_cli import cli
from lab_cli.utils import get_root_directory

from .reconcile import reconcile


def run_pass(*, write: bool, quiet: bool) -> bool:
    try:
        root = get_root_directory()
        with TemporaryDirectory() as tmp:
            output = Path(tmp) / "state-manifest"
            subprocess.run(
                [
                    "nix",
                    "build",
                    ".#state-manifest",
                    "--no-warn-dirty",
                    "--out-link",
                    output,
                ],
                cwd=root,
                check=True,
            )
            return reconcile(root, output, write=write, quiet=quiet)
    except (OSError, subprocess.CalledProcessError, ValueError) as exc:
        raise click.ClickException(str(exc)) from exc


@cli.group()
def state() -> None:
    """Manage In-Repo State Files"""


quiet_option = click.option(
    "--quiet", "--quite", is_flag=True, help="Skip the diff display."
)


@state.command()
@quiet_option
def show(quiet: bool) -> None:
    """Show pending changes to the state files."""
    run_pass(write=False, quiet=quiet)


@state.command()
@quiet_option
@click.option(
    "--max-iterations", default=10, show_default=True, help="Maximum number of builds."
)
def apply(quiet: bool, max_iterations: int) -> None:
    """Apply generated state and rebuild until it is up to date."""
    for i in range(max_iterations):
        if not quiet:
            click.echo(
                f"{Style.BRIGHT}{'=' * 10} PASS #{i + 1} {'=' * 10}{Style.RESET_ALL}"
            )
        if not run_pass(write=True, quiet=quiet):
            if not quiet:
                click.echo(
                    f"\n{Style.BRIGHT}{Fore.GREEN}States converged!{Style.RESET_ALL}"
                )
            return
        if not quiet:
            click.echo()
    raise click.ClickException("State failed to converge.")
