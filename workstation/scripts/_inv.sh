#!/bin/bash
echo "=== stripe CLI ==="
which stripe 2>/dev/null && stripe --version 2>/dev/null | head -1 || echo "NO stripe cli"

echo "=== spark-pay plans.json price model (which keys exist) ==="
grep -oE '"(monthly_price|yearly_price|amount_cents|monthly_amount_cents|live_monthly_price_id|test_monthly_price_id|price_id|stripe_price_id)"' /home/spark/projects/spark-pay/lib/spark-pay/plans.json 2>/dev/null | sort | uniq -c

echo "=== open PRs per repo ==="
for d in spark-pay spark-ai ViralCat Sellular Bottled BotOrNot QuickPeek TextPert VidLet still-applying PitchPlease piclet-website; do
  dir="/home/spark/projects/$d"
  if [ -d "$dir" ]; then
    cd "$dir"
    n=$(gh pr list --state open 2>/dev/null | wc -l)
    if [ "$n" -gt 0 ]; then
      echo "### $d ($n open)"
      gh pr list --state open 2>/dev/null | head -15
    fi
  fi
done

echo "=== spark-pay local+remote branches (PRESERVE boilerplate / pay-as-you-go) ==="
cd /home/spark/projects/spark-pay && git branch -a 2>/dev/null | grep -viE "HEAD ->" | head -40
echo "DONE"
