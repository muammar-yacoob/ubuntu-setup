#!/bin/bash
cd /home/spark/projects/spark-ai || exit 1
sleep 45   # let the new production deploy become the top row
i=0
while [ $i -lt 12 ]; do
  ROW=$(vercel ls --yes --prod 2>/dev/null | grep -m1 "spark-apps/spark-ai")
  case "$ROW" in
    *Ready*)          echo "READY"; echo "$ROW"; exit 0 ;;
    *Error*|*Failed*) echo "ERROR"; echo "$ROW"; exit 2 ;;
  esac
  i=$((i + 1)); sleep 20
done
echo "TIMEOUT_STILL_BUILDING"; echo "$ROW"
