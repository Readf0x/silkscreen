{
  description = "Project templating tool written in Odin";
  inputs = {
    flake-parts.url = "github:hercules-ci/flake-parts";
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
  };
  outputs = inputs @ {flake-parts, ...}:
    flake-parts.lib.mkFlake {inherit inputs;} {
      systems = ["x86_64-linux"];
      perSystem = { system, pkgs, lib, ... }: let
        dependencies = with pkgs; [];
      in {
        devShells.default = pkgs.mkShell {
          packages = with pkgs; [
            odin
            ols
            gnumake
          ] ++ dependencies;
        };
        packages = rec {
          silkscreen = pkgs.stdenv.mkDerivation {
            pname = "silkscreen";
            version = "0.1.0";
            src = ./.;

            nativeBuildInputs = with pkgs; [ odin ] ++ dependencies;
            buildInputs = [];

            DESTDIR = placeholder "out";
            PREFIX = "";

            meta = {
              description = "Project templating tool written in Odin";
              homepage = "https://git.gay/readf0x/silkscreen/";
              license = lib.licenses.gpl3Only;
            };
          };
          default = silkscreen;
        };
      };
    };
}
