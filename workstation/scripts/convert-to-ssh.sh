#!/bin/bash
# Run this in any git repo to convert HTTPS → SSH
CURRENT_URL=$(git remote get-url origin)
if [[ $CURRENT_URL == https://github.com/* ]]; then
  SSH_URL=$(echo $CURRENT_URL | sed 's|https://github.com/|git@github.com:|')
  git remote set-url origin "$SSH_URL"
  echo "✅ Converted to SSH: $SSH_URL"
else
  echo "Already using SSH or not a GitHub repo"
fi
