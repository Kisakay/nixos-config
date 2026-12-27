{ pkgs, ... }:

{
  environment.systemPackages = with pkgs; [
    vlc
    loupe # image viewer
    # Video player: uosc interface, thumbnails on the seek bar, media keys.
    (mpv.override {
      scripts = with mpvScripts; [
        uosc
        thumbfast
        mpris
      ];
    })

    yt-dlp
    ffmpeg
    melt
    gimp
    # audacity

    pulseaudioFull
    pavucontrol
    qpwgraph
    gnome-sound-recorder

    scrcpy
    droidcam
    android-tools
    v4l-utils

    vulkan-tools
    radeontop
  ];
}
