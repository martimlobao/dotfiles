# If you come from bash you might have to change your $PATH.
# export PATH=$HOME/bin:/usr/local/bin:$PATH

# Path to your oh-my-zsh installation.
export ZSH="$HOME/.oh-my-zsh"

# Install oh-my-zsh if it isn't installed yet
if [ ! -f "$ZSH/oh-my-zsh.sh" ]; then
	echo -e "⬇️ \033[1;34mInstalling oh-my-zsh...\033[0m"
	if [ -d "$ZSH" ]; then
		echo -e "❗️ \033[1;31mMoving ${ZSH} to ${ZSH}.bak, please sync dotfiles after finishing.\033[0m"
		cp -r $ZSH $ZSH.bak
		rm -rf $ZSH
	fi
	ZSH= sh -c "$(curl -fsSL https://raw.githubusercontent.com/ohmyzsh/ohmyzsh/master/tools/install.sh)"
fi

# Bind Alt+Left and Alt+Right to move by word
bindkey '^[[1;3C' forward-word
bindkey '^[[1;3D' backward-word

# Uncomment the following line to use case-sensitive completion.
# CASE_SENSITIVE="true"

# Uncomment the following line to use hyphen-insensitive completion.
# Case-sensitive completion must be off. _ and - will be interchangeable.
# HYPHEN_INSENSITIVE="true"

# Uncomment one of the following lines to change the auto-update behavior
# zstyle ':omz:update' mode disabled  # disable automatic updates
zstyle ':omz:update' mode auto # update automatically without asking
# zstyle ':omz:update' mode reminder  # just remind me to update when it's time

# Uncomment the following line to change how often to auto-update (in days).
zstyle ':omz:update' frequency 14

# Uncomment the following line if pasting URLs and other text is messed up.
# DISABLE_MAGIC_FUNCTIONS="true"

# Uncomment the following line to disable colors in ls.
# DISABLE_LS_COLORS="true"

# Uncomment the following line to disable auto-setting terminal title.
DISABLE_AUTO_TITLE="true"
precmd() {
	FOLDER=$( [[ "$PWD" == "$HOME" ]] && echo '~' || basename "$PWD" )
	printf '\033]0;%s\007' "${FOLDER}"
}

# Uncomment the following line to enable command auto-correction.
# ENABLE_CORRECTION="true"

# Uncomment the following line to display red dots whilst waiting for completion.
# You can also set it to another string to have that shown instead of the default red dots.
# e.g. COMPLETION_WAITING_DOTS="%F{yellow}waiting...%f"
# Caution: this setting can cause issues with multiline prompts in zsh < 5.7.1 (see #5765)
# COMPLETION_WAITING_DOTS="true"

# Uncomment the following line if you want to disable marking untracked files
# under VCS as dirty. This makes repository status check for large repositories
# much, much faster.
# DISABLE_UNTRACKED_FILES_DIRTY="true"

# Uncomment the following line if you want to change the command execution time
# stamp shown in the history command output.
# You can set one of the optional three formats:
# "mm/dd/yyyy"|"dd.mm.yyyy"|"yyyy-mm-dd"
# or set a custom format using the strftime function format specifications,
# see 'man strftime' for details.
HIST_STAMPS="yyyy-mm-dd"

# Would you like to use another custom folder than $ZSH/custom?
ZSH_CUSTOM=$ZSH/custom

# Which plugins would you like to load?
# Standard plugins can be found in $ZSH/plugins/
# Custom plugins may be added to $ZSH_CUSTOM/plugins/
# Example format: plugins=(rails git textmate ruby lighthouse)
# Add wisely, as too many plugins slow down shell startup.
plugins=(
	auto-notify
	autojump
	git
	thefuck
)

# compaudit only trusts dirs owned by root or you, but Workbrew-managed Macs own /opt/homebrew
# as the `workbrew` user. oh-my-zsh would then drop those dirs (zsh's own functions included)
# from fpath, breaking add-zsh-hook and compdump. Skip the check only when everything it flags
# is Workbrew's and not writable by anyone else.
autoload -Uz compaudit
() {
	(( $# )) || return
	local f
	for f in "$@"; do
		local -a ok=(${~f}(Nu:workbrew:^IW))
		(( $#ok )) || return
	done
	ZSH_DISABLE_COMPFIX=true
} ${(f)"$(compaudit 2>/dev/null)"}
source $ZSH/oh-my-zsh.sh

# Activate Homebrew-installed plugins
source $(brew --prefix)/share/zsh-autosuggestions/zsh-autosuggestions.zsh
source $(brew --prefix)/share/zsh-syntax-highlighting/zsh-syntax-highlighting.zsh

# Each tool below is skipped when it isn't installed, since a machine may only sync some groups
# of apps.toml.

# 1Password completion and plugins
if (( $+commands[op] )); then
	eval "$(op completion zsh)"; compdef _op op
	# Agents can't answer 1Password prompts, so they use gh's own keychain login instead. Hosts
	# set up with remote-setup read 1Password through a service account, which can't reach the
	# Private vault the plugins use.
	[[ -n ${CLAUDECODE-}${CODEX_THREAD_ID-} ]] || [[ -r "$HOME/.config/op/service-account-token" ]] ||
		source "$HOME/.config/op/plugins.sh"
fi

# Starship prompt
(( $+commands[starship] )) && eval "$(starship init zsh)"

# Shell completion for uv, uvx, ruff, and rumdl
if (( $+commands[uv] )); then
	eval "$(uv generate-shell-completion zsh)"
	eval "$(uvx --generate-shell-completion zsh)"
fi
(( $+commands[ruff] )) && eval "$(ruff generate-shell-completion zsh)"
(( $+commands[rumdl] )) && eval "$(rumdl completions zsh)"

# bun and bun completions
if [ -d "$HOME/.bun" ]; then
	[ -s "$HOME/.bun/_bun" ] && source "$HOME/.bun/_bun"
	export BUN_INSTALL="$HOME/.bun"
	export PATH="$BUN_INSTALL/bin:$PATH"
fi

# Mole shell completion
if output="$(mole completion zsh 2>/dev/null)"; then eval "$output"; fi

# Load the shell dotfiles, and then some:
# * ~/.extra can be used for other settings you don't want to commit.
for file in ~/.{aliases,exports,functions,extra}; do
	[ -r "$file" ] && [ -f "$file" ] && source "$file";
done;
unset file;
