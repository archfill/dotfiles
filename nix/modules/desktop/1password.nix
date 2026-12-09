{ pkgs, ... }:

{
  programs._1password.enable = true;
  programs._1password-gui = {
    enable = true;
    polkitPolicyOwners = [ "archfill" ];
  };
  # Same setup as the 1Password installer; replace with the module option once NixOS/nixpkgs#565408 lands.
  users.groups.onepassword-mcp.gid = 31003;
  security.wrappers."1password-mcp" = {
    source = "${pkgs._1password-gui}/share/1password/1password-mcp";
    owner = "root";
    group = "onepassword-mcp";
    setuid = false;
    setgid = true;
  };
}
