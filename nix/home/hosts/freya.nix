{ config, lib, pkgs, pkgsUnstable, ... }:

let
  nbfcLinux = pkgsUnstable.nbfc-linux.overrideAttrs (old: {
    configureFlags = (old.configureFlags or [ ]) ++ [
      "--sysconfdir=/etc"
      "--runstatedir=/run"
    ];
    installFlags = [ "sysconfdir=${placeholder "out"}/etc" ];
  });

  wlScreenrec = lib.hiPrio (pkgs.writeShellScriptBin "wl-screenrec" ''
    export LIBVA_DRIVERS_PATH="${pkgs.intel-media-driver}/lib/dri"
    exec ${pkgs.wl-screenrec}/bin/wl-screenrec "$@"
  '');
in
{
  imports = [
    ../profiles/freya.nix
    ../modules/applications/app-manager.nix
    ../modules/applications/firefox-fastfox.nix
    ../modules/applications/firefox-psd.nix
    ../modules/applications/openbot.nix
    ../modules/applications/spotify.nix
    ../modules/applications/zapfast.nix
  ];

  dotfiles.preferSystemPackages = true;
  dotfiles.initSystem = "openrc";
  # The backup's gpg-private.asc is empty, so gpg-agent has no SSH key here.
  dotfiles.sshAgent = "ssh";
  dotfiles.nativeBuilds.enable = true;
  home.packages = lib.optionals (!config.dotfiles.preferSystemPackages) [
    pkgsUnstable.yazi
  ] ++ [
    pkgsUnstable.syncthing
    pkgsUnstable.gotop
    pkgsUnstable.typst
    (pkgsUnstable.texliveSmall.withPackages (tex: with tex; [
      scheme-medium collection-langchinese collection-latexextra
      collection-fontsextra collection-fontsrecommended xetex
    ]))
    pkgsUnstable.pandoc
    (pkgsUnstable.tesseract.override { enableLanguages = [ "eng" "ind" "jpn" "osd" ]; })
    pkgsUnstable.obs-studio
    pkgsUnstable.pavucontrol
    pkgsUnstable.picard
    pkgsUnstable.nmap
    pkgsUnstable.tcpdump
    pkgsUnstable.iperf3
    pkgsUnstable.rclone
    pkgsUnstable.prometheus-node-exporter
    nbfcLinux
    wlScreenrec
    (pkgs.runCommand "consolas" { } ''
      mkdir -p $out/share/fonts/truetype
      cp ${pkgs.vista-fonts}/share/fonts/truetype/consola*.ttf $out/share/fonts/truetype/
    '')
    pkgs.noto-fonts-color-emoji
    pkgs.noto-fonts-cjk-sans
    pkgs.noto-fonts-cjk-serif
    pkgs.noto-fonts
  ];

  home.file.".local/share/freya/nbfc.json".source = ../files/freya/nbfc.json;
  home.file.".local/share/freya/nbfc-an515-52.json".source = ../files/freya/nbfc-an515-52.json;

  home.file.".local/share/freya/nbfc-service.openrc" = {
    source = ../files/freya/nbfc-service.openrc;
    executable = true;
  };

  home.file.".local/bin/fan" = {
    source = ../files/freya/fan;
    executable = true;
  };

  home.file.".local/share/freya/syncthing.openrc" = {
    source = ../files/freya/syncthing.openrc;
    executable = true;
  };

  home.file.".local/share/freya/node-exporter.openrc" = {
    source = ../files/freya/node-exporter.openrc;
    executable = true;
  };

  home.file.".bash_profile".source = ../files/freya/bash_profile;

  xdg.configFile."freya/login.sh".source = ../files/freya/login.sh;

  home.file.".local/bin/freya-wayvnc" = {
    executable = true;
    text = ''
      #!/bin/sh
      set -eu

      find_lan_ip() {
        ip -4 -o addr show 2>/dev/null | awk '$4 ~ /^192\.168\.1\./ { sub(/\/.*/, "", $4); print $4; exit }'
      }

      has_hdmi() {
        if command -v mmsg >/dev/null 2>&1; then
          if command -v jq >/dev/null 2>&1; then
            mmsg get all-monitors 2>/dev/null | jq -e '.monitors[] | select(.name == "HDMI-A-1" and .active)' >/dev/null 2>&1 && return 0
          else
            mmsg get all-monitors 2>/dev/null | grep -q '"name":"HDMI-A-1"' && return 0
          fi
        fi
        if command -v wlr-randr >/dev/null 2>&1; then
          wlr-randr 2>/dev/null | awk '/^HDMI-A-1([[:space:]]|$)/ { found=1; next } found && /^[^[:space:]]/ { found=0 } found && /Enabled: yes/ { ok=1 } END { exit !ok }' && return 0
        fi
        return 1
      }

      ip_addr=""
      i=0
      while [ "$i" -lt 15 ]; do
        ip_addr=$(find_lan_ip || true)
        [ -n "$ip_addr" ] && break
        i=$((i + 1))
        sleep 2
      done

      if [ -z "$ip_addr" ]; then
        echo "freya-wayvnc: no 192.168.1.0/24 address found; not starting wayvnc" >&2
        exit 0
      fi

      output="eDP-1"
      if has_hdmi; then
        output="HDMI-A-1"
      fi

      mkdir -p "$HOME/.local/state"
      exec wayvnc --output="$output" "$ip_addr" >>"$HOME/.local/state/wayvnc.log" 2>&1
    '';
  };

  # Gentoo's Chrome launcher does not read chrome-flags.conf.
  xdg.configFile."chrome-flags.conf".enable = false;
  home.file.".local/bin/google-chrome-stable" = {
    executable = true;
    text = ''
      #!/bin/sh
      export LIBVA_DRIVER_NAME=iHD
      exec /usr/bin/google-chrome-stable \
        --ozone-platform=wayland \
        --enable-features=AcceleratedVideoDecodeLinuxGL,AcceleratedVideoDecodeLinuxZeroCopyGL,VaapiIgnoreDriverChecks,UseMultiPlaneFormatForHardwareVideo \
        --enable-gpu-rasterization \
        --enable-zero-copy \
        "$@"
    '';
  };

  xdg.desktopEntries.google-chrome = let
    chrome = "${config.home.homeDirectory}/.local/bin/google-chrome-stable";
  in {
    name = "Google Chrome";
    genericName = "Web Browser";
    exec = "${chrome} %U";
    icon = "google-chrome";
    categories = [ "Network" "WebBrowser" ];
    startupNotify = true;
    settings.StartupWMClass = "google-chrome";
    mimeType = [
      "application/pdf" "application/rdf+xml" "application/rss+xml"
      "application/xhtml+xml" "application/xhtml_xml" "application/xml"
      "image/gif" "image/jpeg" "image/png" "image/webp" "text/html" "text/xml"
      "x-scheme-handler/http" "x-scheme-handler/https" "x-scheme-handler/google-chrome"
    ];
    actions = {
      new-window = { name = "New Window"; exec = "${chrome}"; };
      new-private-window = { name = "New Incognito Window"; exec = "${chrome} --incognito"; };
    };
  };

  xdg.mimeApps.defaultApplications = lib.genAttrs [
    "text/html"
    "x-scheme-handler/http"
    "x-scheme-handler/https"
    "x-scheme-handler/about"
    "x-scheme-handler/unknown"
  ] (_: lib.mkForce [ "google-chrome.desktop" ]);

  home.sessionVariables = {
    BROWSER = lib.mkForce "google-chrome-stable";
    # The eDP panel is wired to the Intel UHD 630; VA-API must use iHD.
    LIBVA_DRIVER_NAME = "iHD";
    DEBUGINFOD_URLS = "https://debuginfod.gentoo.org";
  };
}
