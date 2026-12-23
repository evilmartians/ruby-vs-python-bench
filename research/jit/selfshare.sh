#!/bin/sh
# Usage: selfshare.sh sample.txt [N] : self-time shares from macOS `sample` output, idle wait frames removed
f=$1; n=${2:-30}
sed -n '/Sort by top of stack/,/Binary Images/p' "$f" | grep '(in ' | grep -v -E 'kevent|__psynch_cvwait|__semwait|mach_msg|__select|__workq_kernreturn|__ulock_wait|poll  ' |
awk -v n=$n '{c=$NF; $NF=""; name[NR]=$0; cnt[NR]=c; t+=c} END {for(i=1;i<=NR&&i<=n;i++) printf "%5.1f%%  %s\n", 100*cnt[i]/t, name[i]; printf "total samples %d\n", t}'
