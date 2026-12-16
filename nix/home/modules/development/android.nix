{ config, lib, pkgs, pkgsUnstable, ... }:

let
  jdk = pkgsUnstable.temurin-bin-25;

  androidComposition = pkgsUnstable.androidenv.composeAndroidPackages {
    cmdLineToolsVersion = "latest";
    toolsVersion = null;
    platformToolsVersion = "latest";
    buildToolsVersions = [ "36.0.0" "37.0.0" ];
    platformVersions = [ "36" "37.0" "37.2" ];
    includeEmulator = true;
    emulatorVersion = "latest";
    includeSources = false;
    includeCmake = true;
    cmakeVersions = [ "3.22.1" "4.1.2" ];
    includeNDK = true;
    ndkVersions = [ "27.1.12297006" "28.2.13676358" "30.0.16248370" ];
  };

  # androidenv ties system images to platformVersions, so compose API 35's
  # default x86_64 image on its own for the existing lifevel-api35 AVD.
  api35ImageComposition = pkgsUnstable.androidenv.composeAndroidPackages {
    cmdLineToolsVersion = "latest";
    toolsVersion = null;
    platformToolsVersion = "latest";
    buildToolsVersions = [ ];
    platformVersions = [ "35" ];
    includeEmulator = false;
    includeSources = false;
    includeCmake = false;
    includeSystemImages = true;
    systemImageTypes = [ "default" ];
    abiVersions = [ "x86_64" ];
    includeNDK = false;
  };
  api35Image = builtins.head api35ImageComposition.system-images;

  baseSdk = androidComposition.androidsdk;

  androidSdk = pkgs.runCommand "android-sdk-composed" { } ''
    mkdir -p $out/bin $out/libexec/android-sdk/system-images
    for entry in ${baseSdk}/bin/*; do
      ln -s "$entry" "$out/bin/$(basename "$entry")"
    done
    for entry in ${baseSdk}/libexec/android-sdk/*; do
      name=$(basename "$entry")
      if [ "$name" = "ndk-bundle" ]; then continue; fi
      ln -s "$entry" "$out/libexec/android-sdk/$name"
    done
    ln -s ${api35Image}/libexec/android-sdk/system-images/android-35 \
      $out/libexec/android-sdk/system-images/android-35
  '';
in
{
  home.packages = [
    jdk
    androidSdk
  ];

  # androidenv's build-tools and emulator pull 32-bit i686-linux helpers.
  xdg.configFile."nix/nix.conf".text = ''
    extra-platforms = aarch64-linux i686-linux
  '';

  home.sessionVariables = {
    JAVA_HOME = "${jdk}";
    ANDROID_HOME = "${androidSdk}/libexec/android-sdk";
    ANDROID_SDK_ROOT = "${androidSdk}/libexec/android-sdk";
    ANDROID_AVD_HOME = "${config.xdg.configHome}/.android/avd";
  };
}
