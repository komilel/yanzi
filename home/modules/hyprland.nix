{
  config,
  kov,
  pkgs,
  ...
}: let
  wallpaper = import ./kov-wallpaper.nix {inherit pkgs;};
  checkout = "${config.home.homeDirectory}/yanzi/home/modules/hyprland";

  screenshot = pkgs.writeShellApplication {
    name = "hypr-screenshot";
    runtimeInputs = with pkgs; [coreutils grim hyprpicker jq libnotify slurp wl-clipboard];
    text = ''
      # Save to ~/Pictures/Screenshots and copy, like niri's screenshot actions.
      file="$HOME/Pictures/Screenshots/$(date '+%Y-%m-%d|%H-%M-%S').png"
      mkdir -p "''${file%/*}"

      case "''${1:-region}" in
        region)
          # Freeze the picture while selecting.
          hyprpicker -r -z & freeze=$!
          trap 'kill "$freeze" 2>/dev/null || true' EXIT
          sleep 0.1
          area=$(slurp) || exit 0
          grim -g "$area" "$file"
          ;;
        screen)
          grim -o "$(hyprctl monitors -j | jq -r '.[] | select(.focused).name')" "$file"
          ;;
        window)
          area=$(hyprctl activewindow -j | jq -r 'select(.at) | "\(.at[0]),\(.at[1]) \(.size[0])x\(.size[1])"')
          [[ -n "$area" ]] || exit 0
          grim -g "$area" "$file"
          ;;
        *)
          echo "usage: hypr-screenshot region|screen|window" >&2
          exit 2
          ;;
      esac

      wl-copy --type image/png < "$file"
      notify-send --app-name=Screenshot --icon="$file" "Screenshot saved" "''${file##*/}" || true
    '';
  };

  keys = pkgs.writeShellApplication {
    name = "hypr-keys";
    runtimeInputs = with pkgs; [jq util-linux];
    text = ''
      # Every described binding of the running Hyprland.
      hyprctl binds -j | jq -r '
        def mod(bit; name): if (.modmask / bit | floor) % 2 == 1 then name else empty end;
        .[] | select(.description != "") |
        [([mod(64; "Super"), mod(4; "Ctrl"), mod(8; "Alt"), mod(1; "Shift"), .key] | join("+")), .description] | @tsv
      ' | sort -t$'\t' -k2 | column -t -s$'\t'
    '';
  };
in {
  home.packages = [screenshot keys];

  # Pin generation-specific Kov paths, but let Hyprland watch the editable
  # settings in place. The store copy serves a machine without the checkout.
  xdg.configFile."hypr/hyprland.lua".text = ''
    local function exists(path)
        local file = io.open(path)
        return file ~= nil and file:close()
    end

    local dir = ${builtins.toJSON checkout}
    if not exists(dir .. "/config.lua") then
        dir = "${./hyprland}"
    end

    hl.plugin.load("${pkgs.hyprlandPlugins.hyprspace}/lib/libhyprspace.so")

    hl.on("hyprland.start", function()
        hl.exec_cmd("uwsm finalize")
        hl.exec_cmd("gnome-keyring-daemon --start --components=secrets")
        hl.exec_cmd("${kov}/bin/kov-session --polkit --clipboard --lock --idle --wallpaper ${wallpaper}")
    end)

    require(dir .. "/config.lua")

    -- Kov's own rules, such as the blur behind its glass surfaces. Kov
    -- releases without Hyprland support do not have the file.
    if exists("${kov}/share/kov/hyprland.lua") then
        dofile("${kov}/share/kov/hyprland.lua").setup()
    end

    if exists(dir .. "/private.lua") then
        require(dir .. "/private.lua")
    end
  '';

  # For the compositor and everything uwsm starts, including autostart entries.
  xdg.configFile."uwsm/env".text = ''
    export GDK_BACKEND=wayland
    export QT_QPA_PLATFORM=wayland
    export QT_QPA_PLATFORMTHEME=gtk3
    export QT_QPA_PLATFORMTHEME_QT6=gtk3
    export QT_AUTO_SCREEN_SCALE_FACTOR=1
    export ELECTRON_OZONE_PLATFORM_HINT=auto
    # fcitx5 for XWayland and legacy apps; others use text-input-v3.
    export XMODIFIERS=@im=fcitx
  '';
}
