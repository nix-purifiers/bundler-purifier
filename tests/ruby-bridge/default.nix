# SPDX-License-Identifier: MIT
{ pkgs, app }:
let
  projection = app.projections.native;
  native = app.packages.native-library;
in
pkgs.runCommandCC "bundler-native-bridge-consumers"
  {
    nativeBuildInputs = [
      (pkgs.python3.withPackages (ps: [ ps.cffi ]))
      pkgs.jdk21
    ];
  }
  ''
    export HOME="$TMPDIR"
    export BUNDLE_FROZEN=1
    target=$(python -c 'import json, sys; print(json.load(open(sys.argv[1]))["libraries"]["application"])' ${projection.catalog})
    include=$(python -c 'import json, sys; print(json.load(open(sys.argv[1]))["includeDirectories"][0])' ${projection.catalog})
    test ${app.projections.python-ffi} = ${app.projections.java-ffi}
    test "$target" = ${native}/lib/libapplication.so
    cmp ${./bridge.h} "$include/bridge.h"
    "$CC" -I"$include" ${./consumer.c} "$target" -Wl,-rpath,"$(dirname "$target")" -o consumer
    run() { ${native.bundle}/bin/bundle exec "$@"; }
    run "$PWD/consumer"
    run python ${./consumer.py} "$target" ${native.ruby}
    cp ${./Probe.java} Probe.java
    run java --enable-preview --source 21 --enable-native-access=ALL-UNNAMED \
      Probe.java "$target"
    touch "$out"
  ''
