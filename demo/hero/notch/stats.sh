#!/bin/sh
# The demo's CPU, memory and GPU: made-up, gently moving numbers instead of this PC's own. Stands
# in for notch-stats through NOTCH_STATS. Each line: CPU %, CPU °C, memory %, GPU %, GPU °C.
while :; do
  for line in "12 48 41 7 44" "15 49 41 9 45" "11 48 42 6 44"; do
    echo "$line"
    sleep 3
  done
done
