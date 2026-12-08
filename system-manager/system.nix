{
  lib,
  pkgs,
  ...
}:
{
  config = {
    nixpkgs.hostPlatform = "x86_64-linux";

    # Zirconium is not one of the officially supported distros (nixos, ubuntu,
    # debian), so skip the /etc/os-release platform check at activation time.
    # See: https://system-manager.net/main/reference/supported-platforms/
    system-manager.allowAnyDistro = true;

    # Packages installed for all users via system-manager. They land in
    # /run/system-manager/sw/bin, which the PATH files below put on PATH.
    # environment.systemPackages = with pkgs; [ hello ];

    # system-manager's generated PATH files reference paths that only exist
    # on NixOS (/etc/profiles/per-user/$USER, /run/wrappers/bin) and ${USER}
    # is not always defined when systemd's environment generator runs, which
    # leaves junk directories in PATH. The generated profile script also
    # clobbers NIX_PROFILES set by the distro's own nix-daemon.sh. Override
    # both files with versions that only add what exists here. Drop these
    # overrides if upstream fixes its generation.
    environment.etc = {
      "profile.d/system-manager-path.sh".source = lib.mkForce (pkgs.writeText "system-manager-path.sh" ''
        case ":''${PATH}:" in
          *":/run/system-manager/sw/bin:"*) ;;
          *) export PATH="/run/system-manager/sw/bin:''${PATH}" ;;
        esac
        case ":''${XDG_DATA_DIRS:-}:" in
          *":/run/system-manager/sw/share:"*) ;;
          *) export XDG_DATA_DIRS="/run/system-manager/sw/share:''${XDG_DATA_DIRS:-/usr/local/share:/usr/share}" ;;
        esac
      '');

      "environment.d/10-system-manager.conf".source = lib.mkForce (pkgs.writeText "10-system-manager.conf" ''
        PATH=/run/system-manager/sw/bin:''${PATH}
        XDG_DATA_DIRS=/run/system-manager/sw/share:''${XDG_DATA_DIRS:-/usr/local/share:/usr/share}
      '');
    };

    system-graphics = {
      # Populates /run/opengl-driver NixOS-style, letting programs built with
      # Nix use hardware accelerated OpenGL/Vulkan without wrappers.
      # The symlink is recreated on every boot via systemd-tmpfiles.
      enable = true;

      # 32-bit drivers for Nix-built 32-bit applications (wine, older games).
      enable32Bit = true;

      # Intel Meteor Lake iGPU: VA-API media driver (Broadwell 2014 and newer).
      # Older hardware should use intel-vaapi-driver instead.
      extraPackages = with pkgs; [
        intel-media-driver
      ];
      extraPackages32 = with pkgs.pkgsi686Linux; [
        intel-media-driver
      ];

      # Other possibly useful extras:
      #   intel-compute-runtime  # OpenCL (Neo) for Arc/iGPU compute
      #   intel-ocl              # OpenCL for older Broadwell..Ice Lake
      #   vpl-gpu-rt             # Intel VPL (QSV) runtime
      # For NVIDIA, see: https://github.com/soupglasses/nix-system-graphics#nvidia-support
    };
  };
}
