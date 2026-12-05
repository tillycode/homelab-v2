---
title: In-Repo State Management
---

## Preview and apply changes

Run these commands in the development shell (`nix develop`).

```sh
lab state show                 # Preview changes
lab state apply                # Write changes and rebuild until stable
```

`lab state` manages the entire `states/` directory. `show` lists obsolete paths and `apply` removes them, including untracked files.

## Declare a state entry

```nix
{ config, ... }:
{
  perSystem = { pkgs, ... }: {
    states."pools.json" = { manifest, ... }: {
      description = "Configured IP pools";
      manifest = builtins.attrNames config.ipam;
      source = (pkgs.formats.json { }).generate "pools.json" manifest;
    };
  };
}
```

When `manifest` evaluation fails, the state entry is disabled.
`lab` will apply multiple passes until every state entry is enabled and the generated data converged.

!!! warning

    For simplicity, `lab state` does not support:

    1. Nested state entries (e.g. `states."foo/bar.json"`)
    2. Directory outputs (e.g. `source = pkgs.emptyDirectory;`)
