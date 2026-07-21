#!/bin/bash
cd /home/spark/projects/spark-ai || exit 1
git checkout -b fix/widget-tooltip-edge-clamp 2>&1 | tail -1
echo "=== typecheck ==="
npx tsc --noEmit 2>&1 | grep -iE "tooltip|error TS" | head -3; echo "TSC_CLEAN_IF_BLANK"
echo "=== rebuild ==="
node scripts/build-widget.js 2>&1 | tail -2
git add src/widget/tooltip.ts public/chat.js
git commit -m "fix(widget): clamp tooltip by offset size so it never spills past the screen edge" 2>&1 | tail -2
git push -u origin fix/widget-tooltip-edge-clamp 2>&1 | tail -1
gh pr create --title "fix(widget): tooltip edge-clamp uses layout size (no right-edge overflow)" --body "Follow-up polish to #19. position() measured the tooltip with getBoundingClientRect during its scale-in animation, so the viewport clamp used a slightly-too-small width and a corner tooltip could spill ~12px past the screen edge. Switch to offsetWidth/offsetHeight (untransformed layout size) so the clamp is exact. Verified live with Playwright before this change: Close tooltip was at right=941 vs viewport 929. Rebuilt chat.js." --base main 2>&1 | tail -1
echo "=== merge ==="
gh pr merge fix/widget-tooltip-edge-clamp --merge --delete-branch 2>&1 | tail -2
git checkout main 2>&1 | tail -1
git pull --ff-only 2>&1 | tail -1
echo DONE
