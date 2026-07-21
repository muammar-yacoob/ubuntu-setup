#!/bin/bash
echo "########## BOTTLED ##########"
cd /home/spark/projects/Bottled || exit 1
echo "--- create combobox PR ---"
gh pr create --title "feat(domain): shared DomainCombobox (favicons + search) replaces domain pill buttons" --body "Reusable DomainCombobox (radix Popover + DomainFavicon + search + arrow-key nav) swaps the domain pill rows on the API Key page and the inbox/sent filter bars. tsc + biome clean." --base main --head feat/domain-combobox 2>&1 | tail -2
echo "--- merge #22 (delete) ---"
gh pr merge 22 --merge --delete-branch 2>&1 | tail -3
echo "--- merge combobox ---"
gh pr merge feat/domain-combobox --merge --delete-branch 2>&1 | tail -3
echo "--- sync main + prune + delete local branches ---"
git checkout main 2>&1 | tail -1
git pull --ff-only 2>&1 | tail -1
git remote prune origin 2>&1 | tail -2
git branch -d feat/domain-combobox feat/inbox-delete-and-polish 2>&1 | tail -3
echo "--- remaining local branches ---"
git branch 2>&1
echo ""
echo "########## SPARK-AI ##########"
cd /home/spark/projects/spark-ai || exit 1
echo "--- merge #21 (glyph banner) ---"
gh pr merge 21 --merge --delete-branch 2>&1 | tail -3
git checkout main 2>&1 | tail -1
git pull --ff-only 2>&1 | tail -1
git remote prune origin 2>&1 | tail -2
git branch -d feat/mcp-glyph-banner 2>&1 | tail -2
echo "--- remaining local branches ---"
git branch 2>&1
echo DONE
