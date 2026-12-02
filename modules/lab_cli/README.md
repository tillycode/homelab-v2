---
title: Extending the lab CLI
---

## Features

1.  **Unified CLI entry point**: the `lab` command
2.  **Co-located and self-contained**: subcommands or additional functions can be added
    to `lab` without making changes outside the module.
3.  **Shell autocompletion** and **LSP integration**

## How to Add a Subcommand

```py title="Module Layout"
📁 homelab/
└── 📁 modules/
    └── 📁 hello/
        ├── 📄 __init__.py
        └── 📄 plugin.nix
```

```py {title="__init__.py"}
from lab_cli import cli


@cli.command()
def hello():
    """Prints Hello World!"""
    print("Hello World!")
```

`lab` imports all the entry points under `lab_cli.plugins`.
Each entry point should register its commands and functions with `lab_cli` when imported.

```nix {title="plugin.nix"}
{ flakeLib, ... }:
{
  perSystem.devshell.python.packages = ps: [
    (ps.callPackage (
      { mkPythonEditablePackage, lab-cli }:
      mkPythonEditablePackage {
        pname = "hello";
        version = "0.1.0";
        root = "$PRJ_ROOT/${flakeLib.path.relativeToProjectRoot ../.}";
        dependencies = [
          lab-cli
        ];
        entry-points."lab_cli.plugins" = {
          hello = "hello";
        };
      }
    ) { })
  ];
}
```

## Tricks

The example above uses a flat layout. The module name must be a valid Python package name,
so use `snake_case`.

One can also choose a nested layout. This is less hacky but more verbose.

```py title="Nested Layout"
📁 homelab/
└── 📁 modules/
    └── 📁 hello/               # Nix module name
        ├── 📁 hello/           # Python package name
        │   └── 📄 __init__.py
        └── 📄 plugin.nix
```
