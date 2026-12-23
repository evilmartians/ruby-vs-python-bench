#!/usr/bin/env bash
# Python counterpart of ../verify/insns.sh: instructions retired per steady-state iteration of
# web/python/harness.py W, (insns at N2 - insns at N1) / (N2 - N1). Usage: insns_py.sh LABEL PYTHON
set -u
label=$1; PY=$2
B=$(cd "$(dirname "$0")/../../.." && pwd)
N1=${N1:-20}; N2=${N2:-220}; W=${W:-ReportAggregate}
m() { (cd "$B/web/python" && taskpolicy -b nice -n 19 /usr/bin/time -l "$PY" harness.py $W $1 1 2>&1 >/dev/null | awk '/instructions retired/ {print $1}'); }
i1=$(m $N1); i2=$(m $N2)
echo "$label $W insns/iter=$(( (i2 - i1) / (N2 - N1) )) (N1=$N1:$i1 N2=$N2:$i2)"
