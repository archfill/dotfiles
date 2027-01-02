{
  lib,
  buildGoModule,
  fetchFromGitHub,
}:

# X (Twitter) を Cookie 認証で読み書きする CLI (nixpkgs 未収録)。
# `xsh update` は /nix/store と衝突するため使わず、更新は version / rev / 2 つの hash を
# 書き換える。X のログイン情報を渡す道具なので、版を上げる前に差分を読む。
buildGoModule rec {
  pname = "xsh";
  version = "0.2.4";

  src = fetchFromGitHub {
    owner = "benoitpetit";
    repo = "xsh";
    # v0.2.4 の commit。tag の付け替えに左右されないよう commit で固定する。
    rev = "3d286cd6fbb4321a50e5141439fccaa0917b1434";
    hash = "sha256-JZnLIkt+2RcuoBO8QcCDyzDuHJv/EyUXEEKxwiS1esM=";
  };

  vendorHash = "sha256-lMbFS0cuFvqDMppexxpy/aKuApo5ICjykc+ulNAukmw=";

  subPackages = [ "." ];
  env.CGO_ENABLED = 0;

  ldflags = [
    "-s"
    "-w"
    "-X github.com/benoitpetit/xsh/cmd.Version=${version}"
    "-X github.com/benoitpetit/xsh/cmd.Commit=${src.rev}"
  ];

  meta = {
    description = "Command-line interface for X (Twitter) using browser cookies";
    homepage = "https://github.com/benoitpetit/xsh";
    license = lib.licenses.mit;
    mainProgram = "xsh";
  };
}
