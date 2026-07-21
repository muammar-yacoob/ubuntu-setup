#!/bin/bash

# Chrome Playwright Profile Setup Script
# This script sets up Chrome with extensions and Google account for Playwright MCP

PROFILE_DIR="/home/spark/.chrome-profile-playwright"
EXTENSIONS_DIR="/home/spark/.chrome-extensions"
PROJECT_DIR="/mnt/d/RandomProjects/BotOrNot"

echo "Setting up Chrome profile for Playwright MCP..."

# Create profile directory if it doesn't exist
mkdir -p "$PROFILE_DIR"

echo "Chrome profile directory: $PROFILE_DIR"
echo "Extensions directory: $EXTENSIONS_DIR"
echo "Project extension: $PROJECT_DIR"

echo "Extensions configured:"
echo "- Dark Reader: $EXTENSIONS_DIR/dark-reader"
echo "- Bot or Not: $PROJECT_DIR"

echo ""
echo "To complete the setup:"
echo "1. Run Claude Code with MCP enabled"
echo "2. Use the playwright tools to open a browser"
echo "3. Sign into your Google account (this will persist in the profile)"
echo "4. The extensions will be loaded automatically"

echo ""
echo "MCP Configuration updated in .mcp.json with:"
echo "- Custom user data directory for profile persistence"
echo "- Dark Reader extension loading"
echo "- Your project extension loading"
echo ""
echo "Chrome will launch with:"
echo "  --user-data-dir=$PROFILE_DIR"
echo "  --load-extension=$PROJECT_DIR,$EXTENSIONS_DIR/dark-reader"
echo "  --disable-extensions-except=$PROJECT_DIR,$EXTENSIONS_DIR/dark-reader"