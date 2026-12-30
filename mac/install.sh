#!/usr/bin/env bash

brew install bat bottom micro ripgrep fd git-delta eza duf gdu mise gpg proton-pass-cli zoxide \
	kubernetes-cli kubectx docker-credential-helper font-symbols-only-nerd-font \
	fzf anomalyco/tap/opencode-v2
brew install --cask scroll-reverser orbstack anomalyco/tap/spaceman anomalyco/tap/hex

# Make it linux initiative
brew install bash # Default bash is old

# Install host-owned opencode-box launchers and runtime templates
bash "$HOME/dotfiles/mac/opencode-box/install-host.sh"
