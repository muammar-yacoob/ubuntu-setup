#!/bin/bash
cd /home/spark/projects/spark-ai || exit 1
git checkout -b fix/widget-escape-config 2>&1 | tail -1
git add src/widget/dom.ts public/chat.js
git commit -m "fix(widget): HTML-escape owner config (title/subtitle/colors/FAQ) before innerHTML" 2>&1 | tail -2
git push -u origin fix/widget-escape-config 2>&1 | tail -2
gh pr create --title "fix(widget): escape config values in widget HTML (defensive XSS hardening)" --body "The widget interpolates owner-set config (title, subtitle, colours, FAQ text/url/answer) into innerHTML with only partial quote-escaping. In the single-owner model this is at worst self-XSS, but the interpolation is fragile. Adds an esc() helper and escapes every owner-controlled value. Served from sparkbrain.app/chat.js, so it covers every embedding app with no per-project change. Rebuilt chat.js. tsc + biome clean." --base main 2>&1 | tail -1
echo "--- merge ---"
gh pr merge fix/widget-escape-config --merge --delete-branch 2>&1 | tail -3
git checkout main 2>&1 | tail -1
git pull --ff-only 2>&1 | tail -1
git remote prune origin 2>&1 | tail -1
echo "--- branches ---"
git branch 2>&1
echo DONE
