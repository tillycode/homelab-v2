import os
from datetime import date, datetime
from fcntl import LOCK_EX, LOCK_SH, flock
from pathlib import Path
from subprocess import PIPE, CalledProcessError
from tempfile import TemporaryDirectory
from zoneinfo import ZoneInfo

import click
from lab_cli import cli
from lab_cli.utils import async_run, get_root_directory, run
from pydantic import BaseModel, Field, TypeAdapter, ValidationError


class Zone(BaseModel):
    hash: str


class Assignment(Zone):
    serial: int = Field(gt=0, le=2**32 - 1)


manifest_schema = TypeAdapter(dict[str, Zone])
state_schema = TypeAdapter(dict[str, Assignment])


def next_serial(name: str, previous: int, today: date) -> int:
    first = int(f"{today:%Y%m%d}01")
    if previous < first:
        return first
    if previous // 100 != first // 100:
        raise click.ClickException(f"{name}: stored serial {previous} is in the future")
    if previous % 100 == 99:
        raise click.ClickException(f"{name}: all serials for {today} have been used")
    return previous + 1


async def reconcile(root: Path, *, write: bool) -> bool:
    try:
        manifest = await run(
            "nix", "eval", "--json", f"git+{root.as_uri()}#passthru.zones", stderr=PIPE
        )
        zones = manifest_schema.validate_json(manifest, strict=True)
    except CalledProcessError as exc:
        raise click.ClickException(
            exc.stderr.decode(errors="replace").strip() or str(exc)
        ) from exc
    except ValidationError as exc:
        raise click.ClickException(f"passthru.zones: {exc}") from exc

    path = root / "state/dns-serial.json"
    changes = []
    try:
        old = state_schema.validate_json(path.read_bytes(), strict=True)
    except FileNotFoundError:
        old = {}
        changes.append("+ state/dns-serial.json")
    except ValidationError as exc:
        raise click.ClickException(f"{path}: {exc}") from exc

    today = datetime.now(ZoneInfo("Asia/Shanghai")).date()
    new = {}
    for name in sorted(old.keys() | zones.keys()):
        previous = old.get(name)
        if name not in zones:
            changes.append(f"- {name} {old[name].serial}")
        elif previous and previous.hash == zones[name].hash:
            new[name] = previous
        else:
            serial = next_serial(name, previous.serial if previous else 0, today)
            new[name] = Assignment(hash=zones[name].hash, serial=serial)
            if previous:
                changes.append(f"~ {name} {previous.serial} -> {serial}")
            else:
                changes.append(f"+ {name} {serial}")

    if changes and write:
        path.parent.mkdir(exist_ok=True)
        with TemporaryDirectory(dir=path.parent) as tmp:
            pending = Path(tmp) / path.name
            pending.write_bytes(state_schema.dump_json(new, indent=2) + b"\n")
            pending.replace(path)
    for change in changes:
        click.echo(change)
    return bool(changes)


@cli.group()
def dns():
    """Manage DNS zones."""


@dns.command()
@click.option(
    "--dry-run", is_flag=True, help="Show pending serial changes without writing."
)
@click.option(
    "--check",
    is_flag=True,
    help="Dry-run and exit with status 1 if changes are needed.",
)
@async_run
async def serial(dry_run: bool, check: bool) -> None:
    """Update SOA serials for zones whose content has changed."""
    write = not (dry_run or check)
    try:
        root = get_root_directory()
        # Lock the directory since replacing the state file changes its inode.
        fd = os.open(root, os.O_DIRECTORY)
        try:
            flock(fd, LOCK_EX if write else LOCK_SH)
            changed = await reconcile(root, write=write)
        finally:
            os.close(fd)
    except OSError as exc:
        raise click.ClickException(str(exc)) from exc
    if check and changed:
        raise click.exceptions.Exit(1)
