#!/usr/bin/env bash
# `zsh:config` edits ~/.zshrc and links ~/.p10k.zsh. Run its ~/.zshrc part
# against a scratch HOME holding a stock oh-my-zsh ~/.zshrc.

# shellcheck source=lib.sh
source "$(dirname "$0")/lib.sh"

HOME="$(mktemp -d)"
export HOME
trap 'rm -rf "$STUBS" "$HOME"' EXIT

FIXTURE="$ROOT/tests/fixtures/zshrc"
P10K_CONFIG="$ROOT/zsh/p10k.zsh"
SOURCE_LINE='[[ ! -f ~/.p10k.zsh ]] || source ~/.p10k.zsh'
THEME_LINE='ZSH_THEME="powerlevel10k/powerlevel10k"'

# run_zshrc: run zsh:zshrc, setting OUTPUT and EXIT_CODE.
run_zshrc() {
    EXIT_CODE=0
    OUTPUT="$(task --taskfile "$ROOT/tests/Taskfile.yaml" --color=false zshrc 2>&1)" ||
        EXIT_CODE=$?
}

# commands_run: the commands the last run executed, one per line.
commands_run() {
    grep '^task: \[' <<<"$OUTPUT" || true
}

# reset_home ZSHRC: a scratch HOME holding ZSHRC as ~/.zshrc and no ~/.p10k.zsh.
reset_home() {
    rm -f "$HOME/.p10k.zsh"
    printf '%s' "$1" >"$HOME/.zshrc"
}

reset_home "$(cat "$FIXTURE")"$'\n'
run_zshrc
check "first run succeeds" 0 "$EXIT_CODE"
check "instant prompt block opens ~/.zshrc" \
    "$(cat "$ROOT/zsh/p10k-instant-prompt.zsh")" \
    "$(head -n "$(wc -l <"$ROOT/zsh/p10k-instant-prompt.zsh")" "$HOME/.zshrc")"
check "theme is set" "$THEME_LINE" "$(grep '^ZSH_THEME=' "$HOME/.zshrc")"
check "plugins are set" \
    'plugins=(git zsh-autosuggestions zsh-syntax-highlighting)' \
    "$(grep '^plugins=' "$HOME/.zshrc")"
check "p10k config is sourced last" "$SOURCE_LINE" "$(tail -n 1 "$HOME/.zshrc")"
check "the p10k config is linked" "$P10K_CONFIG" "$(readlink "$HOME/.p10k.zsh")"

before="$(cat "$HOME/.zshrc")"
run_zshrc
check "second run succeeds" 0 "$EXIT_CODE"
check "second run runs nothing" "" "$(commands_run)"
check "second run leaves ~/.zshrc alone" "$before" "$(cat "$HOME/.zshrc")"

reset_home "$(cat "$FIXTURE")"$'\n'
cp "$P10K_CONFIG" "$HOME/.p10k.zsh"
run_zshrc
check "a copy of the repo's p10k config is accepted" 0 "$EXIT_CODE"
check "a copy of the repo's p10k config is replaced by the link" \
    "$P10K_CONFIG" "$(readlink "$HOME/.p10k.zsh")"

reset_home "$(cat "$FIXTURE")"$'\n'
echo "# hand-written" >"$HOME/.p10k.zsh"
run_zshrc
check "a different ~/.p10k.zsh stops the run" \
    yes "$([[ $EXIT_CODE -ne 0 && $OUTPUT == *'differs from zsh/p10k.zsh'* ]] && echo yes || echo no)"
check "a different ~/.p10k.zsh is left alone" \
    "# hand-written" "$(cat "$HOME/.p10k.zsh")"
check "a different ~/.p10k.zsh stops it before ~/.zshrc is edited" \
    "$(cat "$FIXTURE")" "$(cat "$HOME/.zshrc")"

reset_home "$(cat "$FIXTURE")"$'\n'"$THEME_LINE"$'\n''ZSH_THEME="robbyrussell"'$'\n'
run_zshrc
check "every ZSH_THEME= line is set, not just the first" \
    "$THEME_LINE"$'\n'"$THEME_LINE"$'\n'"$THEME_LINE" "$(grep '^ZSH_THEME=' "$HOME/.zshrc")"

reset_home "$(cat "$FIXTURE")"$'\n''# no newline at the end'
run_zshrc
check "the source line starts on its own line" "$SOURCE_LINE" "$(tail -n 1 "$HOME/.zshrc")"

rm -f "$HOME/.p10k.zsh" "$HOME/.zshrc"
cp "$FIXTURE" "$HOME/zshrc-target"
chmod 600 "$HOME/zshrc-target"
ln -s "$HOME/zshrc-target" "$HOME/.zshrc"
run_zshrc
check "a symlinked ~/.zshrc stays a link" "$HOME/zshrc-target" "$(readlink "$HOME/.zshrc")"
check "the link's target gets the instant prompt block" \
    "$(head -n 1 "$ROOT/zsh/p10k-instant-prompt.zsh")" "$(head -n 1 "$HOME/zshrc-target")"
check "the link's target keeps its mode" 600 "$(stat -c %a "$HOME/zshrc-target")"
check "no temporary file is left behind" "" "$(find "$HOME" -maxdepth 1 -name 'zshrc-target.*')"

finish
