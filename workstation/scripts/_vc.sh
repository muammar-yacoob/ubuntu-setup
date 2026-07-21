#!/bin/bash
echo "### BOTTLED ###"
cd /home/spark/projects/Bottled || exit 1
vercel ls --yes 2>&1 | head -12
echo ""
echo "### SPARK-AI ###"
cd /home/spark/projects/spark-ai || exit 1
vercel ls --yes 2>&1 | head -12
echo DONE
