{ pkgs, pkgsUnstable, ... }:

let
  profileSyncDaemon = pkgsUnstable.profile-sync-daemon.overrideAttrs (old: {
    installPhase = (old.installPhase or "") + ''
      substituteInPlace "$out/bin/profile-sync-daemon" \
        --replace-fail 'running_check() {
  # check for browsers running and refuse to start if so
  # without this cannot guarantee profile integrity
  local browser
  for browser in "''${BROWSERS[@]}"; do
    load_env_for "$browser"
    [[ -z "$PSNAME" ]] && continue
    if pgrep -x -u "$user" "$PSNAME" &>/dev/null; then
      echo "Refusing to start; $browser is running by $user!"
      exit 1
    fi
  done
}' 'nonheadless_chrome_pids() {
  local browser="$1"
  local chrome_cfg="''${CHROME_CONFIG_HOME:-$XDG_CONFIG_HOME}/$browser"
  local pid cmdline
  local -a pids=()
  for pid in $(pgrep -x -u "$user" "$PSNAME" 2>/dev/null); do
    [[ -r "/proc/$pid/cmdline" ]] || continue
    cmdline=$(tr "\0" " " < "/proc/$pid/cmdline" 2>/dev/null || true)
    case "$cmdline" in
      *"--headless"*|*"--user-data-dir=/tmp/rod/"*|*"--ozone-platform=headless"*)
        continue
        ;;
    esac
    case "$cmdline" in
      /opt/google/chrome/chrome*|/usr/bin/google-chrome*)
        pids+=("$pid")
        ;;
    esac
  done
  if [[ -L "$chrome_cfg/SingletonLock" ]]; then
    local lock_target lock_pid
    lock_target=$(readlink "$chrome_cfg/SingletonLock" 2>/dev/null || true)
    lock_pid="''${lock_target##*-}"
    if [[ "$lock_pid" =~ ^[0-9]+$ ]] && kill -0 "$lock_pid" 2>/dev/null && [[ "$(cat "/proc/$lock_pid/comm" 2>/dev/null)" == "chrome" ]]; then
      pids+=("$lock_pid")
    fi
  fi
  (( ''${#pids[@]} > 0 )) && printf "%s\n" "''${pids[@]}" | sort -u
}

browser_is_running() {
  local browser="$1"
  [[ -z "$PSNAME" ]] && return 1
  if [[ "$browser" == google-chrome* || "$PSNAME" == "chrome" ]]; then
    [[ -n "$(nonheadless_chrome_pids "$browser")" ]]
  else
    pgrep -x -u "$user" "$PSNAME" &>/dev/null
  fi
}

running_check() {
  # check for browsers running and refuse to start if so
  # without this cannot guarantee profile integrity
  local browser
  for browser in "''${BROWSERS[@]}"; do
    load_env_for "$browser"
    [[ -z "$PSNAME" ]] && continue
    if browser_is_running "$browser"; then
      echo "Refusing to start; $browser is running by $user!"
      exit 1
    fi
  done
}' \
        --replace-fail 'kill_browsers() {
  # check for browsers running and kill them to safely sync/unsync
  # without this cannot guarantee profile integrity
  local browser
  for browser in "''${BROWSERS[@]}"; do
    load_env_for "$browser"

    local x=1
    while [[ $x -le 60 ]]; do
      [[ -n "$PSNAME" ]] || break
      pgrep -x -u "$user" "$PSNAME" &>/dev/null || break

      if [[ $x -le 5 ]]; then
        pkill -x -SIGTERM -u "$user" "$PSNAME"
      else
        pkill -x -SIGKILL -u "$user" "$PSNAME"
      fi

      x=$(( x + 1 ))
      sleep .05
    done
  done
}' 'kill_browsers() {
  # check for browsers running and kill them to safely sync/unsync
  # without this cannot guarantee profile integrity
  local browser
  for browser in "''${BROWSERS[@]}"; do
    load_env_for "$browser"

    local x=1
    while [[ $x -le 60 ]]; do
      [[ -n "$PSNAME" ]] || break
      browser_is_running "$browser" || break

      if [[ "$browser" == google-chrome* || "$PSNAME" == "chrome" ]]; then
        local pids
        pids=$(nonheadless_chrome_pids "$browser")
        [[ -n "$pids" ]] || break
        if [[ $x -le 5 ]]; then
          kill -SIGTERM $pids 2>/dev/null || true
        else
          kill -SIGKILL $pids 2>/dev/null || true
        fi
      else
        if [[ $x -le 5 ]]; then
          pkill -x -SIGTERM -u "$user" "$PSNAME"
        else
          pkill -x -SIGKILL -u "$user" "$PSNAME"
        fi
      fi

      x=$(( x + 1 ))
      sleep .05
    done
  done
}'
    '';
  });

  psd = "${profileSyncDaemon}/bin/profile-sync-daemon";

  psdRunner = pkgs.writeShellScript "psd-openrc-user-runner" ''
    sleep_pid=

    cleanup() {
      trap - EXIT HUP INT TERM
      if [ -n "$sleep_pid" ]; then
        kill "$sleep_pid" 2>/dev/null || true
        wait "$sleep_pid" 2>/dev/null || true
      fi
      "${psd}" unsync
    }

    trap cleanup EXIT
    trap 'exit 0' HUP INT TERM

    # OpenRC starts this runner only after the service has synced the profile.
    # Resync periodically, then write back and unmount on service stop.
    while :; do
      ${pkgs.coreutils}/bin/sleep 3600 &
      sleep_pid=$!
      wait "$sleep_pid" || true
      sleep_pid=
      "${psd}" resync || printf '%s\n' 'PSD hourly resync failed; will retry in one hour.' >&2
    done
  '';

  psdService = pkgs.writeTextFile {
    name = "psd";
    executable = true;
    text = ''
      #!/sbin/openrc-run
      description="Profile-sync-daemon for Google Chrome"
      command="${psdRunner}"
      command_background=yes
      pidfile="''${XDG_RUNTIME_DIR}/psd-openrc.pid"

      start_pre() {
        ${psd} sync
      }

      stop_post() {
        ${psd} unsync
      }
    '';
  };
in
{
  home.packages = [ profileSyncDaemon ];

  xdg.configFile."psd/psd.conf".text = ''
    # Manage Google Chrome profiles only. PSD v7 uses fuse-overlayfs by default.
    BROWSERS=(google-chrome)
    USE_BACKUPS="yes"
    BACKUP_LIMIT=5
  '';

  # OpenRC has no upstream PSD service. Keep a small user service and hourly
  # resync loop in the Nix-managed user runlevel for this OpenRC host.
  home.file.".config/rc/init.d/psd".source = psdService;
  home.file.".config/rc/runlevels/default/psd".source = psdService;
}
