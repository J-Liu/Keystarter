#!/bin/bash
# clean.sh - Clean build artifacts for Keystarter
# Keeps downloaded dependencies (Sparkle, etc.)

set -e

cd "$(dirname "$0")"

echo "Cleaning build artifacts..."

# Remove .app bundles
rm -rf Keystarter.app 2>/dev/null || true
rm -rf KeystarterHelper.app 2>/dev/null || true

# Clean Swift build products, keep dependencies
if [ -d ".build" ]; then
    rm -rf .build/debug .build/release .build/out
fi

echo "Done."