#!/bin/bash
set +e
echo "### spark-pay ###"
cd /home/spark/projects/spark-pay || exit 1
echo "-- merge #22 (dev-login, prod-gated safe)"
gh pr merge 22 --merge --delete-branch 2>&1 | tail -1
echo "-- merge chore/pricing (Free tier) into main"
git checkout main 2>&1 | tail -1
git pull --ff-only 2>&1 | tail -1
git merge chore/pricing-update-2026-07 --no-ff -m "chore(pricing): SparkPay Free acquisition tier" 2>&1 | tail -1
git push 2>&1 | tail -1
git push origin --delete chore/pricing-update-2026-07 2>&1 | tail -1
git branch -d chore/pricing-update-2026-07 2>&1 | tail -1
echo "-- fix/edit-plan-prices-ui unique commits vs main:"
git log origin/main..origin/fix/edit-plan-prices-ui --oneline 2>&1 | head -3
echo "-- prune + drop stale closed-PR local branches"
git fetch --prune 2>&1 | tail -1
git branch -D feat/mcp-marketing-hero-og fix/ext-icon-border fix/vercel-build 2>&1 | tail -3

echo "### spark-ai ###"
cd /home/spark/projects/spark-ai || exit 1
echo "-- merge chore/pricing (Supernova cap) into main"
git checkout main 2>&1 | tail -1
git pull --ff-only 2>&1 | tail -1
git merge chore/pricing-update-2026-07 --no-ff -m "chore(pricing): cap Supernova to 50k messages" 2>&1 | tail -1
git push 2>&1 | tail -1
git push origin --delete chore/pricing-update-2026-07 2>&1 | tail -1
git branch -d chore/pricing-update-2026-07 2>&1 | tail -1
git fetch --prune 2>&1 | tail -1
echo "DONE"
