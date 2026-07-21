#!/bin/bash
cd /home/spark/projects/spark-pay || exit 1
echo "## merge #29 (build fix keystone)"
gh pr merge 29 --merge --delete-branch 2>&1 | tail -1
echo "## close redundant/superseded"
gh pr close 28 -c "Superseded by #29 (build fix)." 2>&1 | tail -1
gh pr close 24 -c "Superseded by #26 (app-icon badge cutout)." 2>&1 | tail -1
gh pr close 20 -c "Superseded by #30 (animated MCP card + built-in MCP marketing)." 2>&1 | tail -1
echo "## attempt safe UI set (red preview checks are the env issue #29 fixes)"
for pr in 26 27 25 21 30; do
  echo "-- #$pr"
  gh pr merge "$pr" --merge --delete-branch 2>&1 | tail -1
done
echo "## HELD: #22 (dev-login) - security review before merging to a payments app"
echo "## remaining open PRs:"
gh pr list --state open 2>&1 | head
echo DONE
