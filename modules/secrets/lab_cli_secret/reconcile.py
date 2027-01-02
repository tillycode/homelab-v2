import json
import os
import re
import subprocess
from abc import ABC, abstractmethod
from collections.abc import Callable, Collection
from contextlib import ExitStack
from dataclasses import KW_ONLY, dataclass
from dataclasses import field as dataclass_field
from enum import IntEnum
from functools import wraps
from hashlib import sha256
from pathlib import Path
from tempfile import TemporaryDirectory
from typing import Annotated, Literal, Self, TypeGuard

import yaml
from prompt_toolkit import PromptSession
from prompt_toolkit.formatted_text import FormattedText
from prompt_toolkit.input import create_input
from prompt_toolkit.output import create_output
from pydantic import BaseModel, Field, model_validator


class AgeKey(BaseModel):
    type: Literal["age"] = "age"
    recipient: str


Key = Annotated[AgeKey, Field(discriminator="type")]


class SecretGenerator(BaseModel):
    command: list[str]


class SecretComputer(BaseModel):
    input: str
    command: list[str]
    version: str | None


class SecretPromptOptions(BaseModel):
    multiline: bool


class SourceSecret(BaseModel):
    prompt: SecretPromptOptions
    generate: SecretGenerator | None
    compute: SecretComputer | None


class Host(BaseModel):
    keys: list[Key]
    secrets: dict[str, str]


def _check_paths(names: Collection[str], *, source: bool = False) -> None:
    for name in names:
        parts = name.split("/")
        if source and len(parts) < 2:
            raise ValueError(f"Secret {name} must be in the form <file>/<secret>")
        if not all(parts) or "\0" in name:
            raise ValueError(f"Invalid secret path {name!r}")
        path = parts[1:] if source else parts
        if path[0] == "sops" or any(p.endswith("_unencrypted") for p in path):
            raise ValueError(f"Secret {name} uses a reserved SOPS path")
        for i in range(1, len(parts)):
            parent = "/".join(parts[:i])
            if parent in names:
                raise ValueError(f"Secret {parent} is an ancestor of {name}")


class Manifest(BaseModel):
    path: str
    keys: list[Key]
    secrets: dict[str, SourceSecret]
    hosts: dict[str, Host]

    @model_validator(mode="after")
    def check_manifest(self) -> Self:
        if not self.keys:
            raise ValueError("Source secrets has no keys")
        self.keys.sort(key=lambda key: tuple(key.model_dump().values()))
        _check_paths(self.secrets, source=True)
        for name, secret in self.secrets.items():
            if secret.compute:
                input_secret = self.secrets.get(secret.compute.input)
                if input_secret is None:
                    raise ValueError(
                        f"Secret {name} computes from {secret.compute.input} which does not exist"
                    )
                if input_secret.compute is not None:
                    raise ValueError(
                        f"Secret {name} computes from {secret.compute.input} which is also computed"
                    )
        for name, host in self.hosts.items():
            if not re.fullmatch(r"[a-z0-9](?:[a-z0-9-]{0,61}[a-z0-9])?", name):
                raise ValueError(f"Invalid host name {name!r}")
            if not host.keys:
                raise ValueError(f"Host {name} has no keys")
            host.keys.sort(key=lambda key: tuple(key.model_dump().values()))
            _check_paths(host.secrets)
            for secret in host.secrets.values():
                if secret not in self.secrets:
                    raise ValueError(
                        f"Host {name} references secret {secret} which does not exist"
                    )
        # clear hosts that doesn't have any secrets
        self.hosts = {k: v for k, v in self.hosts.items() if v.secrets}
        return self


class SopsAge(BaseModel):
    recipient: str


class Sops(BaseModel):
    age: list[SopsAge]
    shamir_threshold: int = 0

    def keys(self) -> list[Key]:
        keys = [AgeKey(recipient=age.recipient) for age in self.age]
        keys.sort(key=lambda key: tuple(key.model_dump().values()))
        return keys


class HostMeta(BaseModel):
    versions: dict[str, str]


def is_any_dict(val: object) -> TypeGuard[dict[object, object]]:
    return isinstance(val, dict)


def _collect_secrets[T](
    out: dict[str, T],
    d: dict[object, object],
    classes: type[T] | tuple[type[T], ...] = str,
    p: str = "",
) -> None:
    for k, v in d.items():
        assert isinstance(k, str)
        if isinstance(v, classes):
            out[f"{p}{k}"] = v
            continue
        if not is_any_dict(v):
            raise ValueError(f"Invalid secret value for {p}{k}")
        _collect_secrets(out, v, classes, f"{p}{k}/")


@dataclass
class SourceSecretFile:
    content: bytes
    keys: list[Key]
    secrets: dict[str, str]
    shamir_threshold: int = 0

    @staticmethod
    def load(path: Path) -> "SourceSecretFile":
        content = path.read_bytes()
        data: object = yaml.safe_load(content)
        assert is_any_dict(data), f"Invalid source secret file {path}"
        sops = Sops.model_validate(data.pop("sops"))
        secrets: dict[str, str] = {}
        _collect_secrets(secrets, data)
        return SourceSecretFile(content, sops.keys(), secrets, sops.shamir_threshold)


@dataclass
class HostSecretFile:
    keys: list[Key]
    secrets: dict[str, str]
    meta: HostMeta

    @staticmethod
    def load(path: Path) -> "HostSecretFile":
        data: object = yaml.safe_load(path.read_bytes())
        assert is_any_dict(data), f"Invalid host secret file {path}"
        keys = Sops.model_validate(data.pop("sops")).keys()
        if "__meta_unencrypted" in data:
            meta = HostMeta.model_validate(data.pop("__meta_unencrypted"))
        else:
            meta = HostMeta(versions={})
        secrets: dict[str, str] = {}
        _collect_secrets(secrets, data)
        return HostSecretFile(keys=keys, secrets=secrets, meta=meta)


def load_secret_files[T](path: Path, loader: Callable[[Path], T]) -> dict[str, T]:
    result: dict[str, T] = {}
    for entry in sorted(os.scandir(path), key=lambda e: e.name):
        if not entry.is_file():
            continue
        name, ext = os.path.splitext(entry.name)
        if ext != ".yaml":
            continue
        result[name] = loader(Path(entry.path))
    return result


def run_once[**P, R](func: Callable[P, R]) -> Callable[P, R]:
    has_run = False
    result: R

    @wraps(func)
    def wrapper(*args: P.args, **kwargs: P.kwargs) -> R:
        nonlocal has_run, result
        if not has_run:
            has_run = True
            return (result := func(*args, **kwargs))
        return result

    return wrapper


class Keys(BaseModel):
    age: list[AgeKey]
    unencrypted_suffix: str


@dataclass
class Context:
    values: dict[str, str | bytes]
    versions: dict[str, str]


class Action(ABC):
    @abstractmethod
    def description(self) -> str:
        pass

    @abstractmethod
    def apply(self, context: Context) -> None:
        pass


@dataclass
class GenerateAction(Action):
    key: str
    secret: SecretGenerator

    def description(self) -> str:
        return f"Generating {self.key}"

    def apply(self, context: Context) -> None:
        result = subprocess.run(
            self.secret.command,
            check=True,
            env={},
            stdout=subprocess.PIPE,
        )
        context.values[self.key] = result.stdout


def source_secret_version(ciphertext: str) -> str:
    return sha256(ciphertext.encode()).hexdigest()


def computed_secret_version(input_version: str, secret: SecretComputer) -> str:
    return sha256(
        json.dumps(
            {
                "input": input_version,
                "command": secret.command
                if secret.version is None
                else [secret.version] + secret.command[1:],
            }
        ).encode()
    ).hexdigest()


@dataclass
class ComputeAction(Action):
    key: str
    secret: SecretComputer

    def description(self) -> str:
        return f"Computing {self.key}"

    def apply(self, context: Context) -> None:
        input_value = context.values[self.secret.input]
        if isinstance(input_value, bytes):
            input_bytes = input_value
        else:
            input_bytes = input_value.encode()
        result = subprocess.run(
            self.secret.command,
            check=True,
            env={},
            stdout=subprocess.PIPE,
            input=input_bytes,
        )
        context.values[self.key] = result.stdout
        context.versions[self.key] = computed_secret_version(
            context.versions[self.secret.input], self.secret
        )


class SopsKeyGroup(BaseModel):
    age: list[str]


class SopsCreationRule(BaseModel):
    key_groups: list[SopsKeyGroup]
    shamir_threshold: int


class SopsSetOperation(BaseModel):
    op: Literal["set"] = "set"
    path: list[str]
    value: object


class SopsUnsetOperation(BaseModel):
    op: Literal["unset"] = "unset"
    path: list[str]


SopsOperation = Annotated[
    SopsSetOperation | SopsUnsetOperation, Field(discriminator="op")
]


class SopsEditConfig(BaseModel):
    new: bool
    show_plaintext: bool
    decrypt_only: bool
    rotate: bool
    operations: list[SopsOperation]
    creation_rule: SopsCreationRule | None


@dataclass
class SopsAction(Action):
    name: str
    _: KW_ONLY
    path: str
    write: dict[str, str] = dataclass_field(default_factory=dict)
    read: dict[str, str] = dataclass_field(default_factory=dict)
    delete: list[str] = dataclass_field(default_factory=list)
    old_content: bytes | None = dataclass_field(default=None, repr=False)
    keys: list[Key] | None = None
    destination: Path | None = None
    is_host_file: bool = False

    def description(self) -> str:
        action: str
        if self.destination is None:
            action = "Decrypting"
        elif self.old_content is None:
            action = "Encrypting"
        else:
            action = "Editing"
        return f"{action} {self.name}"

    def apply(self, context: Context) -> None:
        operations = list[SopsOperation]()
        for key in self.delete:
            operations.append(SopsUnsetOperation(path=key.split("/")))
        for key, value in self.write.items():
            operations.append(
                SopsSetOperation(path=key.split("/"), value=context.values[value])
            )
        if self.is_host_file:
            operations.append(
                SopsSetOperation(
                    path=["__meta_unencrypted"],
                    value=HostMeta(
                        versions={
                            key: context.versions[value]
                            for key, value in self.write.items()
                        }
                    ),
                )
            )
        config = SopsEditConfig(
            new=self.old_content is None,
            show_plaintext=bool(self.read),
            decrypt_only=self.destination is None,
            rotate=False,
            operations=operations,
            creation_rule=SopsCreationRule(
                key_groups=[SopsKeyGroup(age=[key.recipient for key in self.keys])],
                shamir_threshold=0,
            )
            if self.keys is not None
            else None,
        )
        input = yaml.safe_dump(config.model_dump(), default_style='"').encode()
        if self.old_content is not None:
            input = b"".join([input, b"\n---\n", self.old_content])
        env = {"PATH": self.path}
        for name in ["HOME", "XDG_CONFIG_HOME", "SOPS_AGE_KEY_FILE"]:
            if (value := os.environ.get(name)) is not None:
                env[name] = value
        result = subprocess.run(
            "sops-edit",
            check=True,
            input=input,
            env=env,
            stdout=subprocess.PIPE,
        )
        if self.read:
            if self.destination is not None:
                plaintext, encrypted = result.stdout.split(b"\n---\n", 1)
                plaintext += b"\n"
            else:
                plaintext, encrypted = result.stdout, b""
            values: dict[str, str | bytes] = {}
            data: object = yaml.safe_load(plaintext)
            assert is_any_dict(data), "Invalid plaintext output from sops-edit"
            data.pop("__meta_unencrypted", None)
            _collect_secrets(values, data, (str, bytes))
            for key, value in self.read.items():
                context.values[value] = values[key]
        else:
            encrypted = result.stdout
        if self.destination is None:
            return

        secrets: dict[str, str] = {}
        data = yaml.safe_load(encrypted)
        if not is_any_dict(data) or "sops" not in data:
            raise ValueError("Invalid encrypted output from sops-edit")
        data.pop("sops")
        data.pop("__meta_unencrypted", None)
        _collect_secrets(secrets, data)
        for key, value in (self.read | self.write).items():
            ciphertext = secrets[key]
            if ciphertext and not ciphertext.startswith("ENC["):
                raise ValueError(f"Unencrypted secret {key} in {self.name}")
            if not self.is_host_file:
                context.versions[value] = source_secret_version(ciphertext)

        with TemporaryDirectory(dir=self.destination.parent) as tmp:
            staged = Path(tmp) / self.destination.name
            staged.write_bytes(encrypted)
            staged.replace(self.destination)


@dataclass
class RemoveAction(Action):
    name: str
    destination: Path

    def description(self) -> str:
        return f"Removing {self.name}"

    def apply(self, context: Context) -> None:
        self.destination.unlink(missing_ok=True)


@dataclass
class PromptAction(Action):
    key: str
    prompt: SecretPromptOptions
    _: KW_ONLY
    edit: bool = False

    def description(self) -> str:
        return f"Prompting for {self.key}"

    def apply(self, context: Context) -> None:
        default = context.values.get(self.key) if self.edit else None
        if isinstance(default, bytes):
            default = default.decode()

        with ExitStack() as stack:
            if self.edit:
                tty_in = stack.enter_context(open("/dev/tty", "r", encoding="utf-8"))
                tty_out = stack.enter_context(open("/dev/tty", "w", encoding="utf-8"))
                session = PromptSession[str](
                    input=create_input(stdin=tty_in),
                    output=create_output(stdout=tty_out),
                    erase_when_done=True,
                )
            else:
                session = PromptSession[str]()

            prefix = ("ansibrightblack", "> ")
            context.values[self.key] = session.prompt(
                FormattedText([("bold", f"Enter value for {self.key}:\n"), prefix]),
                is_password=default is None,
                default=default or "",
                multiline=self.prompt.multiline or "\n" in (default or ""),
                prompt_continuation=FormattedText([prefix]),
            )


class DiffState(IntEnum):
    ADD = 1
    REMOVE = 2
    CHANGE = 3


@dataclass
class SecretDiff:
    state: DiffState
    comment: str | None = None


@dataclass
class SecretFileDiff:
    state: DiffState
    comment: str | None = None
    secrets: dict[str, SecretDiff] = dataclass_field(default_factory=dict)


@dataclass
class Diffs:
    sources: dict[str, SecretFileDiff]
    hosts: dict[str, SecretFileDiff]


@dataclass
class Plan:
    context: Context
    actions: list[Action]


class Reconciler:
    source_root: Path
    host_root: Path

    manifest: Manifest
    actual_sources: dict[str, SourceSecretFile]
    actual_hosts: dict[str, HostSecretFile]

    def __init__(self, root: Path, manifest_path: Path):
        self.source_root = root / "secrets" / "sources"
        self.host_root = root / "secrets" / "hosts"
        self.manifest = Manifest.model_validate_json(manifest_path.read_bytes())
        self.actual_sources = load_secret_files(self.source_root, SourceSecretFile.load)
        self.actual_hosts = load_secret_files(self.host_root, HostSecretFile.load)

    def plan(self) -> tuple[Diffs, Plan]:
        diffs = Diffs(sources={}, hosts={})
        prompt_actions = list[PromptAction]()
        generate_actions = list[GenerateAction]()
        source_actions = dict[str, SopsAction]()
        compute_actions = list[ComputeAction]()
        host_actions = list[SopsAction]()
        remove_actions = list[RemoveAction]()

        # process sources
        versions: dict[str, str] = {}
        desired_sources: dict[str, dict[str, SourceSecret]] = {}
        for name, secret in self.manifest.secrets.items():
            if secret.compute is not None:
                continue
            parts = name.split("/", 1)
            desired_sources.setdefault(parts[0], {})[parts[1]] = secret
        for name, desired_source in desired_sources.items():
            diff = SecretFileDiff(DiffState.CHANGE)
            action = SopsAction(
                f"source {name}",
                path=self.manifest.path,
                destination=self.source_root / f"{name}.yaml",
            )
            actual_secrets: dict[str, str] = {}
            if (actual_source := self.actual_sources.get(name)) is None:
                diff.state = DiffState.ADD
                action.keys = self.manifest.keys
            else:
                action.old_content = actual_source.content
                actual_secrets = actual_source.secrets
                if self.manifest.keys != actual_source.keys:
                    diff.comment = "keys changed"
                    action.keys = self.manifest.keys
                # sops-edit rotates the data key on recipient removal or threshold change.
                rotates = action.keys is not None and (
                    actual_source.shamir_threshold != 0
                    or any(k not in action.keys for k in actual_source.keys)
                )
                if not rotates:
                    for local_key in desired_source.keys() & actual_secrets.keys():
                        key = f"{name}/{local_key}"
                        versions[key] = source_secret_version(actual_secrets[local_key])
            for local_key in desired_source.keys() - actual_secrets.keys():
                key = f"{name}/{local_key}"
                comment = "will prompt"
                if (source_secret := desired_source[local_key]).generate is not None:
                    comment = "will generate"
                    generate_actions.append(GenerateAction(key, source_secret.generate))
                else:
                    prompt_actions.append(PromptAction(key, source_secret.prompt))
                diff.secrets[local_key] = SecretDiff(DiffState.ADD, comment)
                action.write[local_key] = key
            for local_key in actual_secrets.keys() - desired_source.keys():
                diff.secrets[local_key] = SecretDiff(DiffState.REMOVE)
                action.delete.append(f"{local_key}")
            if diff != SecretFileDiff(DiffState.CHANGE):
                diffs.sources[name] = diff
                source_actions[name] = action
        for name in self.actual_sources.keys() - desired_sources.keys():
            diffs.sources[name] = SecretFileDiff(DiffState.REMOVE)
            remove_actions.append(
                RemoveAction(
                    name=f"source {name}",
                    destination=self.source_root / f"{name}.yaml",
                )
            )

        for name, secret in self.manifest.secrets.items():
            if secret.compute and (version := versions.get(secret.compute.input)):
                versions[name] = computed_secret_version(version, secret.compute)

        # process hosts
        needed_secrets = set[str]()
        for name, desired_host in self.manifest.hosts.items():
            diff = SecretFileDiff(DiffState.CHANGE)
            if (actual_host := self.actual_hosts.get(name)) is None:
                diff.state = DiffState.ADD
            elif desired_host.keys != actual_host.keys:
                diff.comment = "keys changed"
            actual_secrets = actual_host.secrets if actual_host is not None else {}
            for host_key, key in desired_host.secrets.items():
                if actual_host is None or host_key not in actual_secrets:
                    diff.secrets[host_key] = SecretDiff(DiffState.ADD)
                elif host_key not in actual_host.meta.versions:
                    diff.secrets[host_key] = SecretDiff(
                        DiffState.CHANGE, "missing version"
                    )
                elif actual_host.meta.versions[host_key] != versions.get(key):
                    diff.secrets[host_key] = SecretDiff(
                        DiffState.CHANGE, "version mismatch"
                    )
            for host_key in actual_secrets.keys() - desired_host.secrets.keys():
                diff.secrets[host_key] = SecretDiff(DiffState.REMOVE)
            if diff != SecretFileDiff(DiffState.CHANGE):
                diffs.hosts[name] = diff
                host_actions.append(
                    SopsAction(
                        f"host {name}",
                        path=self.manifest.path,
                        keys=desired_host.keys,
                        write=desired_host.secrets,
                        destination=self.host_root / f"{name}.yaml",
                        is_host_file=True,
                    )
                )
                needed_secrets.update(desired_host.secrets.values())
        for name in self.actual_hosts.keys() - self.manifest.hosts.keys():
            diffs.hosts[name] = SecretFileDiff(DiffState.REMOVE)
            remove_actions.append(
                RemoveAction(
                    name=f"host {name}",
                    destination=self.host_root / f"{name}.yaml",
                )
            )
        for key in needed_secrets.copy():
            secret = self.manifest.secrets[key]
            if secret.compute is not None:
                needed_secrets.remove(key)
                needed_secrets.add(secret.compute.input)
                compute_actions.append(ComputeAction(key, secret.compute))
        for key in needed_secrets:
            name, local_key = key.split("/", 1)
            if (action := source_actions.get(name)) is None:
                action = SopsAction(
                    f"source {name}",
                    path=self.manifest.path,
                    old_content=self.actual_sources[name].content,
                )
                source_actions[name] = action
            if local_key not in action.write:
                action.read[local_key] = key

        return diffs, Plan(
            context=Context(values={}, versions=versions),
            actions=list[Action]()
            + prompt_actions
            + generate_actions
            + list(source_actions.values())
            + compute_actions
            + host_actions
            + remove_actions,
        )
