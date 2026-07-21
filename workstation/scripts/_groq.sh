#!/bin/bash
set +e
echo "=== pull spark-ai prod env for GROQ_API_KEY ==="
cd /home/spark/projects/spark-ai || exit 1
npx vercel env pull /home/spark/.sai.env --environment=production --yes 2>&1 | tail -1
KEY=$(grep -E '^GROQ_API_KEY=' /home/spark/.sai.env 2>/dev/null | head -1 | cut -d= -f2- | tr -d '"')
rm -f /home/spark/.sai.env
if [ -z "$KEY" ]; then echo "NO_GROQ_KEY_FOUND_IN_SPARKAI"; exit 1; fi
echo "got GROQ key (length ${#KEY}, prefix ${KEY:0:8}...)"
echo "=== add GROQ_API_KEY to still-applying production ==="
cd /home/spark/projects/still-applying || exit 1
printf '%s' "$KEY" | npx vercel env add GROQ_API_KEY production 2>&1 | tail -4
echo "DONE"
