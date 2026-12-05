from __future__ import annotations

import bisect
import sys
import tomllib
from abc import abstractmethod
from collections.abc import Iterator
from ipaddress import (
    IPv4Address,
    IPv4Network,
    IPv6Address,
    IPv6Network,
    collapse_addresses,
    summarize_address_range,
)
from pathlib import Path
from typing import Annotated, Literal

import click
import tomli_w
from pydantic import (
    BaseModel,
    Field,
    TypeAdapter,
)


class IPRange[A](BaseModel):
    startIp: A
    endIp: A


class CIDR[N](BaseModel):
    cidr: N


class Request(BaseModel):
    prefix: int | None = None
    children: dict[str, Request] = {}

    def prefixlen(self, bits: int) -> int:
        return bits if self.prefix is None else self.prefix


class BasePool[A, N: (IPv4Network, IPv6Network)](BaseModel):
    pools: list[CIDR[N] | IPRange[A]]
    children: dict[str, Request]

    @staticmethod
    @abstractmethod
    def summarize(first: A, last: A) -> Iterator[N]: ...

    @staticmethod
    @abstractmethod
    def network_class() -> type[N]: ...

    @classmethod
    def space(cls, pools: list[CIDR[N] | IPRange[A]]) -> list[N]:
        blocks: list[N] = []
        for pool in pools:
            if isinstance(pool, CIDR):
                blocks.append(pool.cidr)
            else:
                blocks.extend(cls.summarize(pool.startIp, pool.endIp))
        return list(collapse_addresses(blocks))

    def allocate(
        self, saved: dict[str, Assignment[N]], name: str
    ) -> dict[str, Assignment[N]]:
        return allocate(
            self.network_class(),
            self.children,
            saved,
            self.space(self.pools),
            name,
        )


class IPv4Pool(BasePool[IPv4Address, IPv4Network]):
    type: Literal["ipv4"]

    @staticmethod
    def summarize(first: IPv4Address, last: IPv4Address) -> Iterator[IPv4Network]:
        return summarize_address_range(first, last)

    @staticmethod
    def network_class() -> type[IPv4Network]:
        return IPv4Network


class IPv6Pool(BasePool[IPv6Address, IPv6Network]):
    type: Literal["ipv6"]

    @staticmethod
    def summarize(first: IPv6Address, last: IPv6Address) -> Iterator[IPv6Network]:
        return summarize_address_range(first, last)

    @staticmethod
    def network_class() -> type[IPv6Network]:
        return IPv6Network


Pool = Annotated[IPv4Pool | IPv6Pool, Field(discriminator="type")]


class Assignment[N](BaseModel):
    cidr: N
    children: dict[str, Assignment[N]] = {}


class BasePoolState[N](BaseModel):
    children: dict[str, Assignment[N]] = {}


class IPv4PoolState(BasePoolState[IPv4Network]):
    type: Literal["ipv4"]


class IPv6PoolState(BasePoolState[IPv6Network]):
    type: Literal["ipv6"]


PoolState = Annotated[IPv4PoolState | IPv6PoolState, Field(discriminator="type")]


manifest_schema = TypeAdapter(dict[str, Pool])
state_schema = TypeAdapter(dict[str, PoolState])


def allocate[N: (IPv4Network, IPv6Network)](
    cls: type[N],
    requests: dict[str, Request],
    saved: dict[str, Assignment[N]],
    space: list[N],
    path: str,
) -> dict[str, Assignment[N]]:
    space = space.copy()
    result = dict[str, Assignment[N]]()
    max_prefixlen = cls(0).max_prefixlen
    for name in sorted(
        requests,
        key=lambda name: (
            name not in saved,
            requests[name].prefixlen(max_prefixlen),
            name,
        ),
    ):
        req = requests[name]
        prefix = req.prefixlen(max_prefixlen)
        net_idx: int | None = None
        assigned: N | None = None
        old = saved.get(name)
        if old is not None and old.cidr.prefixlen == prefix:
            net_idx = next(
                (i for i, b in enumerate(space) if old.cidr.subnet_of(b)), None
            )
            if net_idx is not None:
                assigned = old.cidr
        if net_idx is None:
            net_idx = next(
                (i for i, b in enumerate(space) if b.prefixlen <= prefix), None
            )
            if net_idx is not None:
                assigned = cls((space[net_idx].network_address, prefix))
        if net_idx is None or assigned is None:
            raise ValueError(f"{path}/{name}: no available /{prefix} fits")
        for net in space.pop(net_idx).address_exclude(assigned):
            bisect.insort(space, net)
        result[name] = Assignment(
            cidr=assigned,
            children=allocate(
                cls,
                req.children,
                old.children if old is not None else {},
                [assigned],
                f"{path}/{name}",
            ),
        )
    return result


@click.command()
@click.option("--state", type=click.Path(path_type=Path), required=True)
@click.option("--manifest", type=click.Path(exists=True, path_type=Path), required=True)
def main(state: Path, manifest: Path) -> None:
    pools = manifest_schema.validate_json(manifest.read_bytes())
    old = dict[str, PoolState]()
    if state.exists():
        with state.open("rb") as f:
            old = state_schema.validate_python(tomllib.load(f))
    new = dict[str, PoolState]()
    for name, pool in sorted(pools.items()):
        saved = old.get(name)
        match pool.type:
            case "ipv4":
                new[name] = IPv4PoolState(
                    type=pool.type,
                    children=pool.allocate(
                        saved.children
                        if saved is not None and saved.type == pool.type
                        else {},
                        name,
                    ),
                )
            case "ipv6":
                new[name] = IPv6PoolState(
                    type=pool.type,
                    children=pool.allocate(
                        saved.children
                        if saved is not None and saved.type == pool.type
                        else {},
                        name,
                    ),
                )
    tomli_w.dump(
        state_schema.dump_python(new, mode="json", exclude_defaults=True),
        sys.stdout.buffer,
    )


if __name__ == "__main__":
    main()
