#!/bin/bash
cd /home/spark/projects/Bottled || exit 1
git stash -u 2>&1 | tail -1
git checkout main 2>&1 | tail -1
git pull --ff-only 2>&1 | tail -1
git checkout -b feat/domain-combobox 2>&1 | tail -1
git stash pop 2>&1 | tail -1
git add components/ui/domain-combobox.tsx components/dashboard/api-key-manager.tsx components/dashboard/email-list-filters.tsx
git commit -m "feat(domain): shared searchable DomainCombobox with favicons for API key + inbox/sent filters" 2>&1 | tail -2
git push -u origin feat/domain-combobox 2>&1 | tail -1
gh pr create --title "feat(domain): shared DomainCombobox (favicons + search) replaces the domain pill buttons" --body "Adds a reusable DomainCombobox (radix Popover + DomainFavicon + search + arrow-key nav) and swaps the domain pill rows for it on the API Key page and the inbox/sent filter bars (both share EmailListFilterBar). One shared control instead of ad-hoc pill rows. Note: compose-form already has its own favicon dropdown that also does address-level picking - happy to unify that onto this component next if you want." --base main 2>&1 | tail -2
echo DONE
