from importlib.metadata import entry_points

import click


@click.group()
def cli() -> None:
    pass


def main() -> None:
    for ep in entry_points(group="lab_cli.plugins"):
        ep.load()
    cli()
