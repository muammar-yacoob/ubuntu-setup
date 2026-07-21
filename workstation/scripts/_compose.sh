#!/bin/bash
cd /home/spark/projects/Bottled || exit 1
git checkout -b feat/compose-combobox-unify 2>&1 | tail -1
git add components/ui/domain-combobox.tsx components/compose/compose-form.tsx
git commit -m "refactor(compose): use shared DomainCombobox for sender + domain pickers, retire duplicate dropdown" 2>&1 | tail -2
git push -u origin feat/compose-combobox-unify 2>&1 | tail -3
gh pr create --title "refactor(compose): unify sender/domain pickers onto the shared DomainCombobox" --body "Retires compose-form duplicate DomainSelect dropdown; its sender-address and domain-filter pickers now use the shared DomainCombobox, generalised to accept rich {value,label,domain} options so an address picker with per-domain favicons works. One domain/sender control app-wide; compose pickers gain search + keyboard nav. tsc + biome clean." --base main 2>&1 | tail -2
echo "--- merge ---"
gh pr merge feat/compose-combobox-unify --merge --delete-branch 2>&1 | tail -3
git checkout main 2>&1 | tail -1
git pull --ff-only 2>&1 | tail -1
git remote prune origin 2>&1 | tail -1
echo "--- branches ---"
git branch 2>&1
echo DONE
