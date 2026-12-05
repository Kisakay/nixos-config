{ inputs, ... }:

{
  # EasyPeasyEffects : effets micro (RNNoise, gate, EQ, compresseur…) exposés
  # en micro virtuel, sans jamais toucher aux flux des autres applications.
  # Paquet + service utilisateur lancé avec PipeWire à chaque session.
  imports = [ inputs.easypeasyeffects.nixosModules.default ];

  programs.easypeasyeffects.enable = true;
}
