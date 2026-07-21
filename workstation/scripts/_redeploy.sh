#!/bin/bash
set +e
cd /home/spark/projects/still-applying || exit 1
git checkout main 2>&1 | tail -1
git pull --ff-only 2>&1 | tail -1
echo "=== GROQ present on still-applying prod? ==="
npx vercel env ls production 2>&1 | grep -i groq
echo "=== redeploy to production (CLI) ==="
npx vercel --prod --yes 2>&1 | tail -5
echo "=== homepage ==="
curl -sI https://stillapplying.com 2>&1 | head -1
echo DONE
