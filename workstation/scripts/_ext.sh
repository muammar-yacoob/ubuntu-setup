#!/bin/bash
set +e
build_ext() {
  local dir="$1" old="$2" new="$3"
  echo "### $dir : $old -> $new ###"
  cd "/home/spark/projects/$dir" || return
  git checkout main 2>&1 | tail -1
  git pull --ff-only 2>&1 | tail -1
  sed -i "s/\"version\": \"$old\"/\"version\": \"$new\"/" manifest.json
  echo "manifest version now: $(grep '\"version\"' manifest.json | head -1 | tr -d ' \t,')"
  bash build.sh 2>&1 | grep -iE "complete|\.zip|error|built|created" | head -6
  git add manifest.json
  git commit -m "chore(ext): bump $dir to v$new (ship merged fixes)" 2>&1 | tail -1
  git push 2>&1 | tail -1
}
build_ext BotOrNot 1.1.0 1.1.1
build_ext TextPert 1.1.4 1.1.5
echo "### newest zips ###"
ls -t /home/spark/projects/BotOrNot/*.zip 2>/dev/null | head -1
ls -t /home/spark/projects/TextPert/*.zip 2>/dev/null | head -1
echo DONE
