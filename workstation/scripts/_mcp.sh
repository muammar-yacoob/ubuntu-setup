#!/bin/bash
cd /home/spark/projects/spark-ai || exit 1
git checkout main 2>&1 | tail -1
git pull --ff-only 2>&1 | tail -1
git checkout -b feat/mcp-glyph-banner 2>&1 | tail -1
git add public/pages/index.html
git commit -m "feat(landing): Connect-to-Claude becomes an animated MCP glyph banner, not a grid card" 2>&1 | tail -2
git push -u origin feat/mcp-glyph-banner 2>&1 | tail -1
gh pr create --title "feat(landing): animated MCP glyph banner replaces the Connect-to-Claude card" --body "Removes the Connect to Claude card from the homepage features grid and promotes it to an animated MCP glyph banner in the row above the cards. Glyph ported from the SparkPay McpGlyph (two strokes assemble/disassemble with a glow + shake, pure CSS, honours prefers-reduced-motion). Static HTML in public/pages/index.html, no build step. Eyeball the homepage preview before merge." --base main 2>&1 | tail -2
echo DONE
