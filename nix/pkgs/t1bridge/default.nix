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

  # NixOS には /usr/bin が無いので、動いているシステムの systemctl / journalctl を使う
  postPatch = ''
    substituteInPlace crates/t1-daemons/src/keybag_relay.rs \
      crates/t1-import/src/status.rs crates/t1-import/src/usb_cycle.rs \
      --replace-quiet '"/usr/bin/systemctl"' '"/run/current-system/sw/bin/systemctl"' \
      --replace-quiet '"/usr/bin/journalctl"' '"/run/current-system/sw/bin/journalctl"'
  '';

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
    # Touch ID (fprintd の t1bridge ドライバが使う認証の仲介と、T1 側の常駐サービス)
    cargo build --offline --frozen --release \
      -p t1-daemons --features auth-broker-service,keybag-relay-service \
      --bin t1-touchid-auth --bin t1-touchid --bin t1-ncm-ready \
      --bin t1-keybag-relay --bin t1-xart-storage
    runHook postBuild
  '';

  installPhase = ''
    runHook preInstall
    install -Dm755 target/release/t1-touchbar-hw "$out/bin/t1-touchbar-hw"
    install -Dm755 target/release/t1-touchbar "$out/bin/t1-touchbar"
    install -Dm755 target/release/t1bridge "$out/bin/t1bridge"
    install -Dm755 target/release/t1-touchid "$out/bin/t1-touchid"
    for b in t1-touchid-auth t1-ncm-ready t1-keybag-relay t1-xart-storage; do
      install -Dm755 "target/release/$b" "$out/lib/t1bridge/$b"
    done
    runHook postInstall
  '';

  meta = {
    description = "Apple T1 iBridge userspace services (Touch Bar, Touch ID)";
    homepage = "https://github.com/standardagents/t1bridge";
    license = lib.licenses.mit;
    platforms = [ "x86_64-linux" ];
  };
}
