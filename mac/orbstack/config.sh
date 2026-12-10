#!/usr/bin/env bash
# orb rewrites ~/.orbstack/vmconfig.json in place, which replaces a symlink, so settings are applied with orb config.

orb config set cpu 4
orb config set memory_mib 8192
# Keeps OrbStack from adding root-owned docker/kubectl links to /usr/local/bin; Homebrew provides them.
orb config set setup.use_admin false
