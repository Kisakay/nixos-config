{ config, pkgs, ... }:
{
  environment.systemPackages = with pkgs; [
    # python — enveloppé dans symlinkJoin pour ne pas installer la doc de CPython
    # (python3.14-doc ne build plus : sphinx ne trouve pas search_scorer.js).
    (symlinkJoin {
      name = "python3-env";
      paths = [
        (python3.withPackages (
          python-pkgs: with python-pkgs; [
            pandas
            requests
            rpy2
          ]
        ))
      ];
    })

    # bun / nodejs
    nodejs
    bun
    prettier
    # Rust
    rust-analyzer
    rustc
    cargo

    # Build with rust
    gcc
    gnumake
    pkg-config
  ];
}
