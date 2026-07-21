#!/bin/bash
echo "########## BOTTLED ##########"
cd /home/spark/projects/Bottled || exit 1
echo "=== current branch ==="
git branch --show-current
echo "=== retry push feat/domain-combobox ==="
git push -u origin feat/domain-combobox 2>&1 | tail -6
echo "=== open PRs ==="
gh pr list --state open 2>&1
echo "=== local branches ==="
git branch 2>&1
echo ""
echo "########## SPARK-AI ##########"
cd /home/spark/projects/spark-ai || exit 1
echo "=== open PRs ==="
gh pr list --state open 2>&1
echo "=== local branches ==="
git branch 2>&1
echo ""
echo "########## SPARK-PAY ##########"
cd /home/spark/projects/spark-pay || exit 1
echo "=== open PRs ==="
gh pr list --state open 2>&1
echo DONE
