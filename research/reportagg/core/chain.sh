#!/usr/bin/env bash
# After the -O3 build: PGO+LTO with the research/build.md recipe, retrained on the patched source. Copy of ../chain.sh.
cd "$(dirname "$0")"
while pgrep -f "core/build.sh o3" >/dev/null; do sleep 20; done
./build.sh pgo-gen > build-pgo-gen.out 2>&1; echo "pgo-gen exit $?" >> chain.log
./train.sh >> chain.log 2>&1; echo "train exit $?" >> chain.log
./build.sh pgo > build-pgo.out 2>&1; echo "pgo exit $?" >> chain.log
