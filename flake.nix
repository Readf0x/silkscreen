rec {
  description = "Project templating tool written in Odin";
  inputs = {
    flake-parts.url = "github:hercules-ci/flake-parts";
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  };
  outputs = inputs @ {flake-parts, ...}:
    flake-parts.lib.mkFlake {inherit inputs;} {
      systems = [ "x86_64-linux" ];
      perSystem = { system, pkgs, lib, ... }: let info = {
        projectName = "silkscreen";
        dependencies = with pkgs; [];
      }; in ({
        projectName,
        dependencies ? [],
        sourceDir ? ".",
        version ? "0.1",
        binaryName ? projectName
      }: rec {
        devShells.default = pkgs.mkShell {
          packages = with pkgs; [
            odin
            ols
            gnumake
          ] ++ dependencies;
        };
        packages = {
          ${projectName} = pkgs.stdenv.mkDerivation rec {
            pname = projectName;
            inherit version;
            src = ./.;

            nativeBuildInputs = with pkgs; [ odin ] ++ dependencies;
            buildInputs = [];

            DESTDIR = placeholder "out";
            PREFIX = "";

            meta = {
              inherit description;
              homepage = "";
              license = lib.licenses.gpl3Only;
            };
          };
          default = packages.${projectName};
        };
      }) info;
    };
}
