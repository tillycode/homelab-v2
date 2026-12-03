{ flakeLib, ... }:
{
  perSystem.devshell.python.packages = ps: [
    (ps.callPackage (
      {
        mkPythonEditablePackage,
        lab-cli,
        pydantic,
      }:
      mkPythonEditablePackage {
        pname = "lab-dns";
        version = "0.1.0";
        root = "$PRJ_ROOT/${flakeLib.path.relativeToProjectRoot ../.}";
        dependencies = [
          lab-cli
          pydantic
        ];
        entry-points."lab_cli.plugins".dns = "dns";
      }
    ) { })
  ];
}
