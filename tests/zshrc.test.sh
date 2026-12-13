#!/usr/bin/env bash
# `zsh:config` edits ~/.zshrc and links ~/.p10k.zsh. Run its ~/.zshrc part
# against a scratch HOME holding a stock oh-my-zsh ~/.zshrc.

# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

HOME="$(mktemp -d)"
export HOME
trap 'rm -rf "$STUBS" "$HOME"' EXIT

P10K_CONFIG="$ROOT/zsh/p10k.zsh"
SOURCE_LINE='[[ ! -f ~/.p10k.zsh ]] || source ~/.p10k.zsh'

# commands_run: the commands a run of zsh:zshrc executed, one per line.
commands_run() {
    task --taskfile "$ROOT/tests/Taskfile.yaml" --color=false zshrc 2>&1 |
        grep '^task: \[' || true
}

cp "$ROOT/tests/fixtures/zshrc" "$HOME/.zshrc"
commands_run >/dev/null

check "instant prompt block opens ~/.zshrc" \
    "$(cat "$ROOT/zsh/p10k-instant-prompt.zsh")" \
    "$(head -n "$(wc -l <"$ROOT/zsh/p10k-instant-prompt.zsh")" "$HOME/.zshrc")"
check "theme is set" \
    'ZSH_THEME="powerlevel10k/powerlevel10k"' "$(grep '^ZSH_THEME=' "$HOME/.zshrc")"
check "plugins are set" \
    'plugins=(git zsh-autosuggestions zsh-syntax-highlighting)' \
    "$(grep '^plugins=' "$HOME/.zshrc")"
check "p10k config is sourced last" "$SOURCE_LINE" "$(tail -n 1 "$HOME/.zshrc")"
check "the p10k config is linked" "$P10K_CONFIG" "$(readlink "$HOME/.p10k.zsh")"

before="$(cat "$HOME/.zshrc")"
check "second run runs nothing" "" "$(commands_run)"
check "second run leaves ~/.zshrc alone" "$before" "$(cat "$HOME/.zshrc")"

cp "$ROOT/tests/fixtures/zshrc" "$HOME/.zshrc"
rm "$HOME/.p10k.zsh"
cp "$P10K_CONFIG" "$HOME/.p10k.zsh"
commands_run >/dev/null
check "a copy of the repo's p10k config is replaced by the link" \
    "$P10K_CONFIG" "$(readlink "$HOME/.p10k.zsh")"

cp "$ROOT/tests/fixtures/zshrc" "$HOME/.zshrc"
rm "$HOME/.p10k.zsh"
echo "# hand-written" >"$HOME/.p10k.zsh"
commands_run >/dev/null
check "a different ~/.p10k.zsh is left alone" \
    "# hand-written" "$(cat "$HOME/.p10k.zsh")"

finish
