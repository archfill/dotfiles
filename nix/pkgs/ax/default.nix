{
  lib,
  stdenvNoCC,
  fetchurl,
  autoPatchelfHook,
}:

let
  # GitHub release の事前ビルド済み単一バイナリを固定する。
  # Ax のソースflake (bun2nix / cache-entry-creator / zig_0_15) を使わない。
  system = stdenvNoCC.hostPlatform.system;

  platform = {
    "aarch64-darwin" = "darwin-arm64";
    "x86_64-darwin"  = "darwin-x64";
    "x86_64-linux"   = "linux-x64";
    "aarch64-linux"  = "linux-arm64";
  };

  # 各システムを個別に更新できるよう、version と hash を system ごとに固定する。
  # GitHub release の checksums.txt に収録された SHA-256 を SRI 形式にしたもの。
  sources = {
    "aarch64-darwin" = {
      version = "0.1.25";
      hash = "sha256-lGM/nWHHQ8/89R5TOCidl0whQo77cL0plebG7BPgYsE=";
    };
    "x86_64-darwin" = {
      version = "0.1.25";
      hash = "sha256-wzsKct+ZYBFuhGe/oLFw7sP1ckRjDsgBjvxZPHw3UIM=";
    };
    "x86_64-linux" = {
      version = "0.1.25";
      hash = "sha256-bnIpcYIHQDiiAtlOHMqdYeiQjYpP1SBrPCWrkZV8ri8=";
    };
    "aarch64-linux" = {
      version = "0.1.25";
      hash = "sha256-Yx+r+RBxswAiA57bDIml6HaAZ8wAyM9921mDJvAtLVw=";
    };
  };
  source = sources.${system} or (throw "ax prebuilt unavailable for ${system}");
in
stdenvNoCC.mkDerivation {
  pname = "ax";
  inherit (source) version;

  src = fetchurl {
    url = "https://github.com/yusukebe/ax/releases/download/v${source.version}/ax-${
      platform.${system} or (throw "ax prebuilt unavailable for ${system}")
    }";
    inherit (source) hash;
  };

  dontUnpack = true;
  dontBuild = true;
  strictDeps = true;
  dontStrip = true;

  # Linux のリリースバイナリは glibc-linked なので、Nix/NixOS 用に interpreter を調整する。
  nativeBuildInputs = lib.optionals stdenvNoCC.hostPlatform.isLinux [ autoPatchelfHook ];

  installPhase = ''
    runHook preInstall
    install -Dm755 "$src" "$out/bin/ax"
    runHook postInstall
  '';

  meta = with lib; {
    description = "HTML to Markdown converter CLI (GitHub prebuilt release)";
    homepage = "https://github.com/yusukebe/ax";
    license = licenses.mit;
    mainProgram = "ax";
    platforms = builtins.attrNames sources;
    sourceProvenance = [ sourceTypes.binaryNativeCode ];
  };
}
