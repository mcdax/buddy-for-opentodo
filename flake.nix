{
  description = "Buddy, an unofficial desktop companion for OpenTodo";

  inputs.nixpkgs.url = "github:NixOS/nixpkgs/nixpkgs-unstable";

  outputs = { nixpkgs, ... }:
    let
      inherit (nixpkgs) lib;
      systems = [ "x86_64-linux" "aarch64-linux" ];
      appId = "io.github.giba0.buddy";
    in
    {
      packages = lib.genAttrs systems (system:
        let
          pkgs = nixpkgs.legacyPackages.${system};

          # WebKit hangs when the font cache lists a WOFF font without a family name.
          # Remove this once WebKit has the fix: https://bugs.webkit.org/show_bug.cgi?id=325185
          fontsConf = pkgs.writeText "buddy-fonts.conf" ''
            <?xml version="1.0"?>
            <!DOCTYPE fontconfig SYSTEM "urn:fontconfig:fonts.dtd">
            <fontconfig>
              <include>/etc/fonts/fonts.conf</include>
              <selectfont>
                <rejectfont>
                  <pattern><patelt name="fontwrapper"><string>WOFF</string></patelt></pattern>
                  <pattern><patelt name="fontwrapper"><string>WOFF2</string></patelt></pattern>
                </rejectfont>
              </selectfont>
            </fontconfig>
          '';

          # Keeps the variables set below away from the browser.
          xdgOpen = pkgs.writeShellScriptBin "xdg-open" ''
            unset FONTCONFIG_FILE __EGL_VENDOR_LIBRARY_FILENAMES
            PATH=''${PATH//"''${0%/*}:"/}
            exec xdg-open "$@"
          '';
        in
        {
          default = pkgs.rustPlatform.buildRustPackage {
            pname = "buddy-for-opentodo";
            version = (lib.importJSON ./package.json).version;
            src = ./.;

            # Both read the lock files, so there is no hash to update by hand.
            cargoLock.lockFile = ./Cargo.lock;
            npmDeps = pkgs.importNpmLock { npmRoot = ./.; };
            # Excalidraw's dependencies ask for an older React.
            npmFlags = [ "--legacy-peer-deps" ];

            nativeBuildInputs = with pkgs; [
              copyDesktopItems
              importNpmLock.npmConfigHook
              nodejs_24
              pkg-config
              (wrapGAppsHook3.override { makeWrapper = makeShellWrapper; }) # for --run
            ];
            # WebKit records through GStreamer, for dictating in Quick Add.
            buildInputs = [ pkgs.webkitgtk_4_1 ] ++ (with pkgs.gst_all_1; [ gst-plugins-base gst-plugins-good gst-plugins-bad ]);

            # What `tauri build` does, without its installers.
            preBuild = "npm run build";
            buildAndTestSubdir = "src-tauri";
            buildFeatures = [ "tauri/custom-protocol" ];
            # CI runs the tests.
            doCheck = false;

            desktopItems = [
              (pkgs.makeDesktopItem {
                name = appId;
                desktopName = "Buddy for OpenTodo";
                exec = "buddy-for-opentodo";
                icon = appId;
                categories = [ "Office" "ProjectManagement" ];
              })
            ];

            postInstall = ''
              rm -r $out/lib # only the program is needed
              icons=$out/share/icons/hicolor
              install -Dm644 src-tauri/icons/32x32.png $icons/32x32/apps/${appId}.png
              install -Dm644 src-tauri/icons/128x128.png $icons/128x128/apps/${appId}.png
              install -Dm644 src-tauri/icons/128x128@2x.png $icons/256x256/apps/${appId}.png
            '';

            # GTK reports the program name as the Wayland app ID, so it has to match the desktop file.
            # Outside NixOS, Nix programs find no graphics driver, and the windows stay empty.
            preFixup = ''
              gappsWrapperArgs+=(
                --argv0 ${appId}
                --set FONTCONFIG_FILE ${fontsConf}
                --prefix PATH : ${xdgOpen}/bin
                --run '[ -e /run/opengl-driver ] || export __EGL_VENDOR_LIBRARY_FILENAMES=${pkgs.mesa}/share/glvnd/egl_vendor.d/50_mesa.json'
              )
            '';

            meta = {
              description = "Unofficial desktop companion for OpenTodo";
              homepage = "https://github.com/OpenTodoApp/buddy-for-opentodo";
              license = with lib.licenses; [ mit agpl3Only ]; # the icons are AGPL-3.0
              mainProgram = "buddy-for-opentodo";
              platforms = systems;
            };
          };
        });
    };
}
