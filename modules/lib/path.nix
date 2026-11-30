{ lib, self, ... }:
{
  flakeLib.path = {
    relativeToProjectRoot =
      path: lib.path.removePrefix (/. + builtins.unsafeDiscardStringContext self.outPath) path;
  };
}
