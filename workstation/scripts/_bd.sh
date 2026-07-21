#!/bin/bash
cd /home/spark/projects/Bottled || exit 1
git stash 2>&1 | tail -1
git checkout main 2>&1 | tail -1
git pull --ff-only 2>&1 | tail -1
git checkout -b feat/inbox-delete-and-polish 2>&1 | tail -1
git stash pop 2>&1 | tail -1
git add app/api/send/route.ts lib/hooks/use-email-list-data.ts components/dashboard/email-list-reading-pane.tsx components/dashboard/email-list-row.tsx components/dashboard/email-list-view.tsx
git commit -m "feat(inbox): delete emails from row hover + reading pane (confirm toast)" 2>&1 | tail -1
git push -u origin feat/inbox-delete-and-polish 2>&1 | tail -1
gh pr create --title "feat(inbox): delete emails (row hover + reading pane)" --body "Adds email delete, which was missing entirely. New DELETE /api/send?id= (user-scoped), a deleteEmail mutation with optimistic removal + selection advance, a hover trash on each row and a delete button in the reading pane, both behind a sonner confirm-action toast. First of the ship-tonight polish batch; more audit-sweep fixes land on this branch." --base main 2>&1 | tail -2
echo DONE
