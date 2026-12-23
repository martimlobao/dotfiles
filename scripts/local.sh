#!/usr/bin/env bash

# Root is $DOTPATH if it exists, otherwise the parent directory of this script
root=$(realpath "${DOTPATH:-$(dirname "$(realpath "$0")")/../}")

# Source the bash_traceback.sh file
source "${root}/bash_traceback.sh"
source "${root}/scripts/op.sh"

###############################################################################
# Local settings and variables                                                #
###############################################################################

echo -e "🔑 \033[1;34mSetting local settings and variables...\033[0m"

# Every prompt is answered yes with -y or --yes
YES="false"
if [[ ${1-} == "-y" ]] || [[ ${1-} == "--yes" ]]; then
	YES="true"
fi

# ensure signed in to 1Password
echo -e "\n🔐 \033[1;35mSigning in to 1Password...\033[0m"
# Sign in through the 1Password app, so the CLI unlocks with Touch ID and the SSH agent is
# available. stdin comes from /dev/null so op can't start its interactive "add an account"
# prompt, which would hang invisibly inside $(...).
op_has_account() {
	[[ $(op account list --format=json </dev/null 2>/dev/null) == *my.1password.com* ]]
}
# ~/.ssh/config points at this socket, so the SSH agent must be on too, not just the CLI.
op_agent_sock="${HOME}/Library/Group Containers/2BUA8C4S2C.com.1password/t/agent.sock"
op_app_ready() {
	op_has_account && [[ -S ${op_agent_sock} ]]
}
# An account added with a typed password (kept in op's own config, unlike the app's) asks for
# that password on every run, so swap it for the app's.
if grep -qs "my.1password.com" "${HOME}/.config/op/config"; then
	op account forget my.1password.com
fi
if ! op_app_ready; then
	open -a 1Password
	echo -e "ℹ️  \033[1;33mIn the 1Password app that just opened, sign in to my.1password.com, then turn on" \
		"Settings > Developer > Integrate with 1Password CLI and Use the SSH agent. Waiting...\033[0m"
	until op_app_ready; do
		sleep 2
	done
	echo -e "✅ \033[1;32m1Password CLI connected to the app\033[0m"
fi
eval "$(op signin --account my.1password.com)"

# Inject secrets into files using 1Password
if [[ ${YES} == "false" ]]; then
	read -rp $'❓ \e[1;31mDo you want to inject secrets and overwrite all files from injectme/ to your home directory? (y/n)\e[0m ' INJECTME
else
	INJECTME="y"
fi
if [[ ${INJECTME} =~ ^[Yy]$ ]]; then
	echo -e "\n💉 \033[1;35mInjecting secrets into files using 1Password...\033[0m"
	find "${root}/injectme" -type f -name "*.tpl" | while read -r template; do
		# Get the output path by:
		# 1. Removing 'injectme/' prefix
		# 2. Removing '.tpl' suffix
		# 3. Prepending $HOME
		output="${HOME}/${template#"${root}"/injectme/}"
		output="${output%.tpl}"

		# Create the output directory if it doesn't exist
		mkdir -p "$(dirname "${output}")"

		# Inject the template
		op inject --in-file "${template}" --out-file "${output}" --force >/dev/null
		echo -e "✅ \033[1;32mInjected ${template} -> ${output/#${HOME}/\~}\033[0m"
	done
fi

# Copy all files from copyme/ to $HOME
if [[ ${YES} == "false" ]]; then
	read -rp $'❓ \e[1;31mDo you want to copy and overwrite all files from copyme/ to your home directory? (y/n)\e[0m ' COPYME
else
	COPYME="y"
fi
if [[ ${COPYME} =~ ^[Yy]$ ]]; then
	echo -e "\n📝 \033[1;35mCopying files from copyme/ to ${HOME}...\033[0m"
	set -o pipefail
	if ! rsync -av --exclude='.DS_Store' "${root}/copyme/" "${HOME}" |
		grep -v "building file list ... done" |
		grep -v "Transfer starting:" |
		grep -v "sent " |
		grep -v "total size" |
		awk '/^[^.]/{next} /^\.\/$/{next} /^$/ { exit } { sub(/\/$/, "", $0); printf "✅ \033[1;32mCopied copyme/%s -> ~/%s\033[0m\n", $0, $0; }'; then
		set +o pipefail
		echo -e "❌ \033[1;31mFailed to copy files from ${root}/copyme/.\033[0m" >&2
		exit 1
	fi
	set +o pipefail
fi

# iStat Menus
if [[ -z "$(defaults read com.bjango.istatmenus license6 2>/dev/null || echo '')" ]]; then
	echo -e "\n📝 \033[1;35mRegistering iStat Menus...\033[0m"
	ISTAT_EMAIL=$(op read "op://Private/iStat Menus 6/registered email")
	ISTAT_KEY=$(op read "op://Private/iStat Menus 6/license key")

	defaults write com.bjango.istatmenus _modelid -string "$(sysctl hw.model | sed 's/hw.model: //')"
	defaults write com.bjango.istatmenus installDateV6 -int "$(date -v +14d +%s)"
	/usr/libexec/PlistBuddy -c "Add :license6 dict" ~/Library/Preferences/com.bjango.istatmenus.plist
	/usr/libexec/PlistBuddy -c "Add :license6:email string ${ISTAT_EMAIL}" ~/Library/Preferences/com.bjango.istatmenus.plist
	/usr/libexec/PlistBuddy -c "Add :license6:serial string ${ISTAT_KEY}" ~/Library/Preferences/com.bjango.istatmenus.plist

	echo -e "✅ \033[1;32miStat Menus registered successfully.\033[0m"
else
	echo -e "✅ \033[1;32miStat Menus is already registered.\033[0m"
fi

# Charles
if [[ -z $(xmllint --xpath "string(//configuration/registrationConfiguration/key)" ~/Library/Preferences/com.xk72.charles.config) ]]; then
	echo -e "\n📝 \033[1;35mRegistering Charles...\033[0m"

	CHARLES_NAME=$(op read "op://Private/Charles/registered name")
	CHARLES_KEY=$(op read "op://Private/Charles/license key")
	# use printf instead of echo to avoid issues with newline characters in bash (not a problem with zsh)
	printf 'cd /configuration/registrationConfiguration/name\nset %s\nsave\n' "${CHARLES_NAME}" | xmllint --shell ~/Library/Preferences/com.xk72.charles.config >/dev/null
	printf 'cd /configuration/registrationConfiguration/key\nset %s\nsave\n' "${CHARLES_KEY}" | xmllint --shell ~/Library/Preferences/com.xk72.charles.config >/dev/null

	echo -e "✅ \033[1;32mCharles registered successfully.\033[0m"
else
	echo -e "✅ \033[1;32mCharles is already registered.\033[0m"
fi

# GitHub CLI
echo -e "\n📝 \033[1;35mSetting up GitHub CLI...\033[0m"
# You and agents share gh's keychain login, which never prompts, so agents are never blocked.
# Over SSH the macOS login keychain stays locked, so gh can't read or store its token.
login_keychain="${HOME}/Library/Keychains/login.keychain-db"
if [[ -n ${SSH_CONNECTION-} ]] &&
	! security show-keychain-info "${login_keychain}" >/dev/null 2>&1; then
	echo -e "🔑 \033[1;35mUnlocking the login keychain for this SSH session...\033[0m"
	security unlock-keychain "${login_keychain}"
fi
if ! gh auth status >/dev/null 2>&1; then
	gh auth login --git-protocol ssh --hostname github.com --skip-ssh-key --web
fi
# gh silently falls back to storing the token in plaintext when it can't write to the keychain
if grep -qs oauth_token "${HOME}/.config/gh/hosts.yml"; then
	echo -e "❌ \033[1;31mGitHub CLI stored its token in plaintext in ~/.config/gh/hosts.yml. Unlock the keychain, run 'gh auth logout' and rerun this script.\033[0m" >&2
	exit 1
fi
echo -e "✅ \033[1;32mGitHub CLI is authenticated via the keychain.\033[0m"

# Set computer name
confirm_set() {
	while true; do
		read -rp "$1" "$2"
		read -rp "❓ Set to '${!2}'? (y/n) "
		if [[ ${REPLY} =~ ^[Yy]$ ]]; then
			break
		fi
	done
}

set_computer_name() {
	local uuid
	local serial
	local model
	uuid=$(system_profiler SPHardwareDataType 2>/dev/null | awk '/Hardware UUID/ {print $3}')
	serial=$(system_profiler SPHardwareDataType 2>/dev/null | awk '/Serial Number/ {print $4}')
	model=$(sysctl hw.model | sed 's/hw.model: //')

	echo -e "\n🔍 \033[1;35mLooking up computer name on 1Password for ${uuid}...\033[0m"
	local name
	name=$(op read "op://Private/Computers/${uuid}/name" 2>/dev/null || echo '')
	if [[ -z ${name} ]]; then
		echo -e "🤔 \033[1;33mNew computer, who dis? (UUID: ${uuid})\033[0m"
		if [[ ${YES} == "true" ]]; then
			echo -e "💡 \033[1;33mRun in interactive mode to set a name for this computer\033[0m"
			return 0
		fi
		confirm_set "💻 Set the name for this computer: " name
		echo -e "💾 \033[1;35mSaving computer name to 1Password...\033[0m"
		op item edit --vault Private Computers "${uuid}.name[text]=${name}" &>/dev/null
		op item edit --vault Private Computers "${uuid}.serial number[text]=${serial}" &>/dev/null
		op item edit --vault Private Computers "${uuid}.model[text]=${model}" &>/dev/null
		echo -e "✅ \033[1;32mComputer name set and saved to 1Password\033[0m"
	fi

	current_name=$(scutil --get ComputerName)
	if [[ ${current_name} == "${name}" ]]; then
		echo -e "✅ \033[1;32mComputer name is already set to '${name}'.\033[0m"
		return 0
	fi

	echo -e "💾 \033[1;35mSetting computer name to '${name}'...\033[0m"
	sudo scutil --set ComputerName "${name}"
	sudo defaults write /Library/Preferences/SystemConfiguration/com.apple.smb.server NetBIOSName -string "${name}"
	# Replace spaces with underscores for host names
	name=$(echo "${name}" | tr ' ' '_')
	sudo scutil --set LocalHostName "${name}"
	sudo scutil --set HostName "${name}"
	echo -e "✅ \033[1;32mComputer name set\033[0m"
}

set_computer_name

# 1Password service account for agents
echo -e "\n🔐 \033[1;35mSetting up a 1Password service account for agents...\033[0m"
# op unlocks with Touch ID here, which an agent can't answer, so agents get the same read-only
# account on Dev as hosts do (see .zshenv). Your own shells keep the app, since the account can't
# read Private.
token=$(service_account_token "$(scutil --get ComputerName)")
mkdir -p "${HOME}/.config/op"
# op refuses a config folder others can read.
chmod 700 "${HOME}/.config/op"
(
	umask 077
	printf '%s\n' "${token}" >"${HOME}/.config/op/service-account-token"
)
echo -e "✅ \033[1;32mAgents on this Mac can read the Dev vault.\033[0m"
