{
  lib,
  rustPlatform,
  fetchFromGitHub,
  pkg-config,
  curl,
  libarchive,
  openssl,
  systemd,
  xz,
}:

let
  source = import ./source.nix { inherit fetchFromGitHub; };
in
rustPlatform.buildRustPackage {
  pname = "t1bridge";
  inherit (source) version src;

  # Touch Bar を既定でファンクションキー (Esc / F1〜F12) 表示にし、
  # Fn を押している間だけメディア表示に切り替える (上流は逆で、設定項目もない)
  # keyd が内蔵キーボードを占有 (EVIOCGRAB) すると Fn のイベントが届かないため、
  # Fn の押下状態をループごとに直接読みに行く
  patches = [
    ./function-keys-default.patch
    ./fn-state-poll.patch
  ];

  cargoLock = {
    lockFile = "${source.src}/Cargo.lock";
  };

  nativeBuildInputs = [ pkg-config ];
  buildInputs = [
    curl
    libarchive
    openssl
    systemd
    xz
  ];

  # ユニットテストの一部が実環境前提のため、ビルド時はスキップ
  doCheck = false;

  buildPhase = ''
    runHook preBuild
    cargo build --offline --frozen --release \
      -p t1-touchbar-hw --bin t1-touchbar-hw --features service
    cargo build --offline --frozen --release \
      -p t1-touchbar --bin t1-touchbar
    cargo build --offline --frozen --release \
      -p t1-import --bin t1bridge
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    install -Dm755 target/release/t1-touchbar-hw "$out/bin/t1-touchbar-hw"
    install -Dm755 target/release/t1-touchbar "$out/bin/t1-touchbar"
    install -Dm755 target/release/t1bridge "$out/bin/t1bridge"
    runHook postInstall
  '';

  meta = {
    description = "Apple T1 iBridge userspace services (Touch Bar)";
    homepage = "https://github.com/standardagents/t1bridge";
    license = lib.licenses.mit;
    platforms = [ "x86_64-linux" ];
  };
}
