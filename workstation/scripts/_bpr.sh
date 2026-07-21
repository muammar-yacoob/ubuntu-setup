#!/bin/bash
cd /home/spark/projects/Bottled || exit 1
echo "=== tsc ==="
npx tsc --noEmit 2>&1 | grep -iE "side-nav|email-list-filters|error TS" | head
echo "TSC_CLEAN_IF_BLANK"
npx biome check --write components/dashboard/side-nav.tsx components/dashboard/email-list-filters.tsx 2>&1 | tail -2
git checkout -b fix/inbox-ui-domain-filter 2>&1 | tail -1
git add components/dashboard/side-nav.tsx components/dashboard/email-list-filters.tsx
git commit -m "fix(dashboard): slicker active-nav pill (drop left border) + domain filter buttons" 2>&1 | tail -1
git push -u origin fix/inbox-ui-domain-filter 2>&1 | tail -1
gh pr create --title "fix(dashboard): slick active-nav + domain filter buttons" --body "Selected nav item now uses a tinted primary pill instead of the left border (matches the mobile-nav active state). Domain filter converted from a dropdown to pill buttons, shown when there is more than one domain, reusing the filter bar active-pill style. Minimal, no change to filter logic." --base main 2>&1 | tail -2
echo DONE
