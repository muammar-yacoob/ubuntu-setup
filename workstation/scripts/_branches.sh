#!/bin/bash
for d in spark-pay spark-ai ViralCat Sellular Bottled BotOrNot QuickPeek TextPert VidLet still-applying PitchPlease piclet-website KLean; do
  dir="/home/spark/projects/$d"
  [ -d "$dir/.git" ] || continue
  cd "$dir" || continue
  loc=$(git branch --no-merged origin/main 2>/dev/null | grep -v '^\*' | sed 's/^[ +]*//' | tr '\n' ' ')
  rem=$(git branch -r --no-merged origin/main 2>/dev/null | grep -viE 'HEAD|origin/main' | sed 's/^[ ]*//' | tr '\n' ' ')
  if [ -n "$loc$rem" ]; then
    echo "### $d"
    [ -n "$loc" ] && echo "  local : $loc"
    [ -n "$rem" ] && echo "  remote: $rem"
  fi
done
echo DONE
