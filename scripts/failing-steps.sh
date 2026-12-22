#!/bin/bash
# For each error that Rattle reports, prints the step of the proof it is in, or the file and line.
log=$1
grep -oE -- '--> [^:]+:[0-9]+' "$log" | sort -u | while read -r _ place; do
  file=${place%:*}; line=${place##*:}
  case $file in
    */proofs/Lib.antt)
      awk -v n="$line" 'NR <= n && /^ *[A-Za-z_0-9-]+ = λ/ { step = $1 } NR == n { print step; exit }' "$file" ;;
    *) echo "$file:$line" ;;
  esac
done | sort -u
