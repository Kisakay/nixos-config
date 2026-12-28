{ config, pkgs, lib, ... }:

let
  # llama.cpp now builds its own shaderc and downloads it, which fails in the
  # Nix sandbox: give it the sources nixpkgs already has. Remove once
  # https://github.com/NixOS/nixpkgs/pull/606755 is in nixos-unstable.
  shadercSource = pkgs.runCommand "ollama-shaderc-source" { } ''
    cp -r ${pkgs.shaderc.src} $out
    chmod -R +w $out
    ln -sfn ${pkgs.glslang.src} $out/third_party/glslang
    ln -sfn ${pkgs.spirv-tools.src} $out/third_party/spirv-tools
    ln -sfn ${pkgs.spirv-headers.src} $out/third_party/spirv-headers
  '';

  ollama = pkgs.ollama-vulkan.overrideAttrs (old: {
    nativeBuildInputs = old.nativeBuildInputs ++ [ pkgs.python3 ];
    cmakeFlags = (old.cmakeFlags or [ ]) ++ [
      "-DGGML_VULKAN_SHADERC_SOURCE_DIR=${shadercSource}"
    ];
  });
in
{
  services.ollama = {
    enable = true;

    package = ollama;

    loadModels = [
      "qwen3:8b"
    ];
  };

  systemd.services.ollama.environment.OLLAMA_HOST =
    lib.mkForce "0.0.0.0:11434";
}
