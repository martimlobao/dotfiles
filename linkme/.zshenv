# Coding agents can't answer 1Password prompts, so they get their own git config.
if [[ -n ${CLAUDECODE-}${CODEX_THREAD_ID-} ]]; then
	export GIT_CONFIG_GLOBAL=$HOME/.gitconfig.agent GIT_TERMINAL_PROMPT=0
fi

# Agents, and everything on hosts set up with `bootstrap <host>`, can't answer the 1Password app, so
# op uses a read-only service account instead. On the Mac your own shells keep the app, since the
# account can't read Private. Here rather than in .exports, so one-off ssh commands and cron get it.
if [[ -z ${OP_SERVICE_ACCOUNT_TOKEN-} ]] && [[ -r $HOME/.config/op/service-account-token ]] &&
	[[ $OSTYPE != darwin* || -n ${CLAUDECODE-}${CODEX_THREAD_ID-} ]]; then
	export OP_SERVICE_ACCOUNT_TOKEN=$(<$HOME/.config/op/service-account-token)
fi
