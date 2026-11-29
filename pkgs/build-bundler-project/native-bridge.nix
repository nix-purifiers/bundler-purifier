# SPDX-License-Identifier: MIT
{ lib, stdenv }:
{
  app,
  bundle,
  ruby,
  specification,
}:
let
  inherit (specification) source header exports;
  headerName = builtins.baseNameOf (toString header);
in
assert
  exports != [ ]
  && lib.unique exports == exports
  && lib.all (name: builtins.match "[A-Za-z_][A-Za-z0-9_]*" name != null) exports
  || throw "bundler-purifier: nativeBridge.exports must be unique C identifiers.";
stdenv.mkDerivation {
  pname = "bundler-native-bridge";
  version = "1";
  dontUnpack = true;
  strictDeps = true;
  inherit source header headerName;
  sdk = toString ruby;
  expectedExports = lib.concatStringsSep "\n" exports;
  buildPhase = ''
    runHook preBuild
    # Query the selected Ruby for its headers and linkable runtime.
    "$sdk/bin/ruby" -rrbconfig -e '
      c = RbConfig::CONFIG
      abort "nativeBridge requires a shared Ruby SDK" unless c.fetch("ENABLE_SHARED") == "yes"
      puts c.fetch("rubyhdrdir"), c.fetch("rubyarchhdrdir"), File.join(c.fetch("libdir"), c.fetch("LIBRUBY_SO"))
    ' > ruby-sdk
    mapfile -t sdkFiles < ruby-sdk
    test "''${#sdkFiles[@]}" -eq 3
    for path in "''${sdkFiles[@]}"; do
      resolved=$(realpath -e "$path")
      case "$resolved" in
        "$sdk"/*) ;;
        *) echo "nativeBridge: Ruby SDK returned an unowned path: $path" >&2; exit 1 ;;
      esac
    done
    mkdir include
    cp "$header" "include/$headerName"
    "$CC" -shared -fPIC -pthread -Wl,-z,defs -Wl,-z,nodelete \
      -Iinclude -I"''${sdkFiles[0]}" -I"''${sdkFiles[1]}" \
      -x c "$source" -x none "''${sdkFiles[2]}" -Wl,-rpath,"$(dirname "''${sdkFiles[2]}")" \
      -o libapplication.so
    nm -D --defined-only --format=posix libapplication.so | cut -d' ' -f1 | sort > actual-exports
    printf '%s\n' "$expectedExports" | sort | diff -u - actual-exports
    runHook postBuild
  '';
  installPhase = ''
    runHook preInstall
    mkdir -p "$out/lib" "$out/include"
    cp libapplication.so "$out/lib/"
    cp "include/$headerName" "$out/include/"
    runHook postInstall
  '';
  passthru = { inherit app bundle ruby; };
}
