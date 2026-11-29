{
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
