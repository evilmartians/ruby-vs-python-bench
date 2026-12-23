#!/bin/sh
# Run the in-tree ruby of src/ruby-textproc (whatever branch is built there; currently textproc-combo)
# without installing it. Usage: intree-ruby.sh [ruby args...]
T=$(cd "$(dirname "$0")/../../src/ruby-textproc" && pwd)
exec "$T/ruby" --disable-gems -I"$T/lib" -I"$T/.ext/common" -I"$T/.ext/arm64-darwin25" -I"$T/.bundle/gems/base64-0.3.0/lib" -I"$T/.bundle/gems/fiddle-1.1.9/lib" -I"$T/.bundle/extensions/arm64-darwin-25/4.1.0+8-static/fiddle-1.1.9" "$@"
