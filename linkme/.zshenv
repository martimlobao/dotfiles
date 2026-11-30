# Coding agents can't answer 1Password prompts, so they get their own git config.
if [[ -n ${CLAUDECODE-}${CODEX_THREAD_ID-} ]]; then
	export GIT_CONFIG_GLOBAL=$HOME/.gitconfig.agent GIT_TERMINAL_PROMPT=0
fi

# Hosts set up with `bootstrap <host>` have no 1Password app to unlock, so op uses a read-only service
# account instead. Here rather than in .exports, so one-off ssh commands and cron get it too.
if [[ -z ${OP_SERVICE_ACCOUNT_TOKEN-} ]] && [[ -r $HOME/.config/op/service-account-token ]]; then
	export OP_SERVICE_ACCOUNT_TOKEN=$(<$HOME/.config/op/service-account-token)
fi
