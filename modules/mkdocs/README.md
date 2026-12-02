---
title: Adding Documents
---

## Features

1.  **Colocated and self-contained**: documents are placed alongside the code.
    Adding documents doesn't require changing anything outside the module.
2.  **Generation of documentation for Nix options**
3.  **Powered by [MkDocs] and [Material for MkDocs]**

## How to Add a Document

```nix
{ options, ... }:
{
  perSystem = {
    # Add a document under the "Development" section.
    mkdocs.nav.dev.children.example = {
      # title = "Example";
      # order = 30;
      source = ./example.md;
    };

    # Generate documentation for Nix options and include it
    # with the following snippet.
    #
    #     --8<-- "example-options.md"
    #
    mkdocs.generateOptionMarkdowns."example-options.md" = options.example;
  };
}
```

[MkDocs]: https://www.mkdocs.org/
[Material for MkDocs]: https://squidfunk.github.io/mkdocs-material/
