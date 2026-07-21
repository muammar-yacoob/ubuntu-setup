#!/bin/bash
cd /home/spark/projects/spark-ai || exit 1
git stash 2>&1 | tail -1
git checkout main 2>&1 | tail -1
git pull --ff-only 2>&1 | tail -1
git checkout -b fix/widget-tooltip-fixed-pos 2>&1 | tail -1
git stash pop 2>&1 | tail -1
echo "=== rebuild chat.js from restored source ==="
node scripts/build-widget.js 2>&1 | tail -2
git add src/widget/tooltip.ts public/styles/widget/footer.css public/chat.js
git commit -m "fix(widget): tooltip position:fixed + viewport coords (lands next to trigger)" 2>&1 | tail -2
git push -u origin fix/widget-tooltip-fixed-pos 2>&1 | tail -1
gh pr create --title "fix(widget): tooltip renders next to its trigger (position:fixed + viewport coords)" --body "Completes the tooltip position fix (follow-up to #18). Root cause: .sb-tooltip was position:absolute, resolving against the 0x0 fixed shadow host at the viewport origin, while position() subtracted the widget rect yet clamped against window.innerWidth. The mixed coordinate systems pinned tooltips to the wrong screen edge. Fix: .sb-tooltip is now position:fixed and position() uses pure viewport coordinates, so tooltips render next to their trigger and clamp to the viewport. Rebuilt public/chat.js." --base main 2>&1 | tail -2
echo DONE
