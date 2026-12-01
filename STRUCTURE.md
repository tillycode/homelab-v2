---
title: Project Structure
---

!!! note

    This project is being refactored. This page documents the intended structure.

## Overview

```py title="Project Structure"
📁 homelab/
├── 📁 modules/            # modules
└── 📄 flake.nix
```

This project follows the [Dendritic Pattern].

1.  **Every Nix file is a top-level module**. Its `_class` should always be `flake`.
2.  **Organize by features**. For example, if we need to add OpenBao to our homelab,
    its DNS setup, NixOS modules, Terraform modules, maintenance scripts and documentation
    should be co-located.
3.  **Prefer using custom options to reflect our mental model**.

[Dendritic Pattern]: https://github.com/mightyiam/dendritic
