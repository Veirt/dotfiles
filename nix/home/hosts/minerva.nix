{ lib, ... }:

{
  imports = [
    ../profiles/workstation.nix
    ../modules/applications/app-manager.nix
    ../modules/applications/zapfast.nix
  ];

  dotfiles.initSystem = "systemd";
  dotfiles.nativeBuilds.enable = true;

  xdg.mimeApps.defaultApplications = lib.genAttrs [
    "text/html"
    "x-scheme-handler/http"
    "x-scheme-handler/https"
    "x-scheme-handler/about"
    "x-scheme-handler/unknown"
  ] (_: lib.mkForce [ "google-chrome.desktop" ]);

  home.sessionVariables = {
    BROWSER = lib.mkForce "google-chrome-stable";
    VDPAU_DRIVER = "radeonsi";
    LIBVA_DRIVER_NAME = "radeonsi";
    DEBUGINFOD_URLS = "https://debuginfod.archlinux.org";
  };
}
