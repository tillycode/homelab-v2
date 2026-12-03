from __future__ import annotations

from collections.abc import Iterator, Mapping
from ipaddress import (
    IPv4Address,
    IPv4Network,
    IPv6Address,
    IPv6Network,
    ip_network,
    summarize_address_range,
)
from itertools import pairwise
from pathlib import Path
from subprocess import DEVNULL, CalledProcessError
from tempfile import TemporaryDirectory
from typing import Self

import click
from lab_cli import cli
from lab_cli.utils import async_run, get_root_directory, run
from pydantic import (
    BaseModel,
    ConfigDict,
    PrivateAttr,
    RootModel,
    TypeAdapter,
    ValidationError,
    field_validator,
    model_validator,
)

type Network = IPv4Network | IPv6Network
type Assignments = tuple[tuple[str, str], ...]


class ManifestModel(BaseModel):
    model_config = ConfigDict(strict=True, extra="forbid")


class IPRange(ManifestModel):
    startIp: IPv4Address | IPv6Address
    endIp: IPv4Address | IPv6Address

    @model_validator(mode="after")
    def validate_range(self) -> Self:
        if self.startIp.version != self.endIp.version:
            raise ValueError("range endpoints must have the same address family")
        if any(
            isinstance(ip, IPv6Address) and ip.scope_id
            for ip in (self.startIp, self.endIp)
        ):
            raise ValueError("pool addresses cannot have a scope ID")
        if self.endIp < self.startIp:  # type: ignore
            raise ValueError(f"endIp {self.endIp} precedes startIp {self.startIp}")
        return self


class CIDR(ManifestModel):
    cidr: Network

    @field_validator("cidr", mode="before")
    @classmethod
    def validate_cidr(cls, value: object) -> object:
        if isinstance(value, str) and (
            "%" in value or not value.partition("/")[2].isdecimal()
        ):
            raise ValueError(
                "expected an unscoped network address with a prefix length"
            )
        return value

    @property
    def startIp(self) -> IPv4Address | IPv6Address:
        return self.cidr.network_address

    @property
    def endIp(self) -> IPv4Address | IPv6Address:
        return self.cidr.broadcast_address


class Request(ManifestModel):
    prefix: int | None = None
    children: dict[str, Request] = {}
    _override: Network | None = PrivateAttr(default=None)

    def prefixlen(self, bits: int) -> int:
        return bits if self.prefix is None else self.prefix

    def validate_prefixes(self, path: str, parent: int, bits: int) -> None:
        prefix = self.prefixlen(bits)
        if not parent <= prefix <= bits:
            raise ValueError(
                f"{path}: prefix /{prefix} must be between /{parent} and /{bits}"
            )
        for name, child in self.children.items():
            child.validate_prefixes(f"{path}/{name}", prefix, bits)


class Pool(ManifestModel):
    cidrs: list[IPRange | CIDR]
    children: dict[str, Request]


class Manifest(RootModel[dict[str, Pool]]):
    @model_validator(mode="after")
    def validate_pools(self) -> Self:
        ranges = list[tuple[int, int, int, str]]()
        for name, pool in self.root.items():
            if not pool.cidrs:
                if pool.children:
                    raise ValueError(
                        f"{name}: assignments need at least one address range"
                    )
                continue
            bits = pool.cidrs[0].startIp.max_prefixlen
            for r in pool.cidrs:
                if r.startIp.max_prefixlen != bits:
                    raise ValueError(
                        f"{name}: all ranges must have the same address family"
                    )
                ranges.append((bits, int(r.startIp), int(r.endIp), name))
            for child, request in pool.children.items():
                request.validate_prefixes(f"{name}/{child}", 0, bits)
        for (bits, _, end, left), (other, start, _, right) in pairwise(sorted(ranges)):
            if bits == other and start <= end:
                raise ValueError(f"overlapping ranges in pools {left!r} and {right!r}")
        return self


class Assignment(BaseModel):
    cidr: Network
    children: dict[str, Assignment] = {}


class PoolState(BaseModel):
    children: dict[str, Assignment]


state_schema = TypeAdapter(dict[str, PoolState])


def contains(block: Network, net: Network) -> bool:
    return block.prefixlen <= net.prefixlen and net.network_address in block


def set_assignments(
    manifest: dict[str, Pool], state: dict[str, PoolState], assignments: Assignments
) -> None:
    # Resolve parents first, regardless of CLI option order.
    for path, value in sorted(assignments, key=lambda item: item[0].count("/")):
        pool_name, *names = (
            part.replace("~1", "/").replace("~0", "~") for part in path.split("/")
        )
        parent = None
        try:
            pool = manifest[pool_name]
            node = pool.children[names[0]]
            saved = (
                state[pool_name].children.get(names[0]) if pool_name in state else None
            )
            for name in names[1:]:
                parent = node._override or (saved.cidr if saved else None)
                node = node.children[name]
                saved = saved.children.get(name) if saved else None
        except (KeyError, IndexError):
            raise ValueError(f"{path}: unknown assignment node") from None

        if node._override is not None:
            raise ValueError(f"{path}: --assign was given more than once")
        bits = pool.cidrs[0].startIp.max_prefixlen
        prefix = node.prefixlen(bits)
        try:
            net = ip_network(value if "/" in value else f"{value}/{prefix}")
        except ValueError as exc:
            raise ValueError(f"{path}: {exc}") from exc
        if "%" in value or net.max_prefixlen != bits or net.prefixlen != prefix:
            raise ValueError(
                f"{path}: expected an unscoped IPv{pool.cidrs[0].startIp.version} /{prefix}"
            )
        if len(names) > 1 and (parent is None or not contains(parent, net)):
            parent_path = path.rsplit("/", 1)[0]
            raise ValueError(
                f"{path}: {net} does not fit {parent_path} ({parent or 'unassigned'}). "
                f"Use --assign {parent_path} with a containing CIDR."
            )
        node._override = net


def reservation(
    request: Request, old: Assignment | None, space: list[Network], path: str
) -> Network | None:
    if (net := request._override) is not None:
        if not any(contains(block, net) for block in space):
            raise ValueError(f"{path}: {net} is outside the available parent ranges")
        return net
    if old is None or not space or old.cidr.version != space[0].version:
        return None
    prefix = request.prefixlen(space[0].max_prefixlen)
    space = [block for block in space if block.prefixlen <= prefix]
    if old.cidr.prefixlen == prefix and any(
        old.cidr.network_address in b for b in space
    ):
        return old.cidr

    # A resized parent may still have children whose addresses must stay put.
    parents = set()
    for name, child in request.children.items():
        net = reservation(child, old.children.get(name), space, f"{path}/{name}")
        if net is not None:
            parents.add(net.supernet(new_prefix=prefix))
    if len(parents) > 1:
        raise ValueError(f"{path}: no /{prefix} contains all retained assignments")
    return next(iter(parents), None)


def allocate(
    requests: dict[str, Request],
    saved: dict[str, Assignment],
    space: list[Network],
    path: str,
) -> dict[str, Assignment]:
    if not requests:
        return {}
    bits = space[0].max_prefixlen
    pinned = {
        name: reservation(req, saved.get(name), space, f"{path}/{name}")
        for name, req in requests.items()
    }
    # Reserve retained addresses first, then fit the largest new blocks first.
    order = sorted(
        requests, key=lambda n: (pinned[n] is None, requests[n].prefixlen(bits), n)
    )
    free = space.copy()
    result = {}
    for name in order:
        req = requests[name]
        prefix = req.prefixlen(bits)
        net = pinned[name]
        block = min(
            (
                b
                for b in free
                if b.prefixlen <= prefix and (net is None or net.network_address in b)
            ),
            default=None,
        )
        if block is None:
            if net is not None:
                raise ValueError(f"{path}/{name}: {net} overlaps another assignment")
            raise ValueError(
                f"{path}/{name}: no available /{prefix} fits while preserving existing assignments"
            )
        if net is None:
            net = type(block)((block.network_address, prefix))
        free.remove(block)
        free.extend(block.address_exclude(net))  # type: ignore
        children = saved[name].children if name in saved else {}
        result[name] = Assignment(
            cidr=net, children=allocate(req.children, children, [net], f"{path}/{name}")
        )
    return dict(sorted(result.items()))


type Node = Pool | Request | PoolState | Assignment


def walk_nodes(
    nodes: Mapping[str, Node], path: tuple[str, ...] = ()
) -> Iterator[tuple[tuple[str, ...], Node]]:
    for name, node in nodes.items():
        key = (*path, name)
        yield key, node
        yield from walk_nodes(node.children, key)


def format_path(path: tuple[str, ...]) -> str:
    return "/".join(part.replace("~", "~0").replace("/", "~1") for part in path)


def entries(nodes: Mapping[str, PoolState | Assignment], path: tuple[str, ...] = ()):
    for key, node in walk_nodes(nodes, path):
        yield key, str(node.cidr) if isinstance(node, Assignment) else "pool"


@cli.group()
def ipam():
    """IP Address Management."""


async def get_ipam_manifest(*, quiet: bool = False) -> bytes:
    root = get_root_directory()
    return await run(
        "nix",
        "eval",
        "--json",
        f"git+{root.as_uri()}#passthru.ipam",
        stderr=DEVNULL if quiet else None,
    )


async def reconcile(*, write: bool, assignments: Assignments = ()) -> bool:
    path = get_root_directory() / "state/ipam.json"
    try:
        manifest = Manifest.model_validate_json(await get_ipam_manifest()).root
    except (CalledProcessError, OSError, ValidationError) as exc:
        raise click.ClickException(f"IPAM manifest: {exc}") from exc
    try:
        exists = path.exists()
        old = state_schema.validate_json(
            path.read_bytes() if exists else b"{}", strict=True
        )
        set_assignments(manifest, old, assignments)
        new = {}
        for name, pool in sorted(manifest.items()):
            space = [
                b
                for r in pool.cidrs
                for b in summarize_address_range(r.startIp, r.endIp)
            ]
            saved = old[name].children if name in old else {}
            new[name] = PoolState(children=allocate(pool.children, saved, space, name))

        if exists and old == new:
            click.echo("IPAM is up to date.")
            return False
        if write:
            path.parent.mkdir(exist_ok=True)
            with TemporaryDirectory(dir=path.parent) as tmp:
                pending = Path(tmp) / path.name
                pending.write_bytes(
                    state_schema.dump_json(new, indent=2, exclude_defaults=True) + b"\n"
                )
                pending.replace(path)
    except ValidationError as exc:
        raise click.ClickException(f"state/ipam.json: {exc}") from exc
    except (OSError, ValueError) as exc:
        raise click.ClickException(str(exc)) from exc

    click.echo("Applied IPAM changes." if write else "Apply needed.")
    if not exists:
        click.echo("+ state/ipam.json")
    before, after = dict(entries(old)), dict(entries(new))
    for key in sorted(before.keys() | after.keys()):
        label = format_path(key)
        if key not in after:
            click.echo(f"- {label} {before[key]}")
        elif key not in before:
            click.echo(f"+ {label} {after[key]}")
        elif before[key] != after[key]:
            click.echo(f"~ {label} {before[key]} -> {after[key]}")
    return True


@async_run
async def complete_assignment(
    ctx: click.Context, param: click.Parameter, incomplete: str
) -> list[str]:
    # Click calls this for both values. The group retains the words before the cursor.
    args = ctx.parent.args if ctx.parent else []
    if len(args) >= 2 and args[-2] in param.opts and args[-1] != "=":
        return []
    try:
        manifest = Manifest.model_validate_json(await get_ipam_manifest(quiet=True))
    except (CalledProcessError, OSError, ValidationError):
        return []
    used = {path for path, _ in ctx.params.get("assignments", ())}
    paths = (
        format_path(key)
        for key, node in walk_nodes(manifest.root)
        if isinstance(node, Request)
    )
    return sorted(
        path for path in paths if path.startswith(incomplete) and path not in used
    )


assign_option = click.option(
    "--assign",
    "assignments",
    nargs=2,
    multiple=True,
    shell_complete=complete_assignment,
    metavar="POOL/NODE IP[/PREFIX]",
    help=(
        "Assign an address to a node (e.g. pool/subnet/host). Repeat for multiple "
        "nodes. A bare IP uses the manifest prefix. To move a child outside its "
        "current parent, also assign the parent. In node names, use ~1 for / and ~0 for ~."
    ),
)


@ipam.command()
@click.option("--check", is_flag=True, help="Exit with status 1 if an apply is needed.")
@assign_option
@async_run
async def status(check: bool, assignments: Assignments = ()) -> None:
    """Show pending IPAM changes."""
    if await reconcile(write=False, assignments=assignments) and check:
        raise click.exceptions.Exit(1)


@ipam.command()
@assign_option
@async_run
async def apply(assignments: Assignments = ()) -> None:
    """Write the requested assignments and prune obsolete entries."""
    await reconcile(write=True, assignments=assignments)
