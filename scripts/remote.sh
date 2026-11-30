#!/usr/bin/env bash
# The single-quoted sh -c scripts run on the host, so their variables expand there.
# shellcheck disable=SC2016

# Root is $DOTPATH if it exists, otherwise the parent directory of this script
root=$(realpath "${DOTPATH:-$(dirname "$(realpath "$0")")/../}")

# Source the bash_traceback.sh file
source "${root}/bash_traceback.sh"
# Every secret is piped from op or gh to the host, so a failed read must fail the pipeline.
set -o pipefail

###############################################################################
# Bootstrap a machine reached over SSH                                        #
###############################################################################
# Run from the Mac as `bootstrap <host> [-b branch]`. It runs the normal bootstrap on the host, then
# hands over what a headless host can't get itself, since it can't unlock 1Password. The Mac reads
# each secret and sends it over SSH:
# - the host's own SSH key, which GitHub accepts for pushing and for signed commits
# - the git identity from 1Password
# - a GitHub CLI login, from one token shared by every host
# Rerunning is safe, and after reinstalling a host it gets the same key and token back.

host=${1-}
if [[ -z ${host} ]] || [[ ${host} == -* ]]; then
	echo "Usage: bootstrap <ssh-host> [-b branch]" >&2
	exit 1
fi
shift
branch="main"
while getopts b: flag; do
	case "${flag}" in
	b) branch=${OPTARG} ;;
	*) exit 1 ;;
	esac
done
key_item="${host} Agent SSH Key"
gh_item="GitHub Agent Token"

if ! ssh -o BatchMode=yes -o ConnectTimeout=10 "${host}" true; then
	echo -e "❌ \033[1;31mCan't reach ${host} over SSH. Is 1Password unlocked?\033[0m" >&2
	exit 1
fi

# Runs a command on the host. Arguments are quoted here, so values with spaces survive the remote
# shell.
remote() {
	local command
	printf -v command '%q ' "$@"
	# shellcheck disable=SC2029 # Expanding here is the point: command is already quoted.
	ssh "${host}" "${command}"
}

# Whether a 1Password item or vault exists (e.g. `op_exists item get X --vault Private`). Any error
# other than "not found" stops the run, so a network blip can't pass for a missing item and create
# a duplicate.
op_exists() {
	local error
	if error=$(op "$@" 2>&1 >/dev/null); then
		return 0
	fi
	if [[ ${error} == *"isn't a"* ]]; then
		return 1
	fi
	echo "${error}" >&2
	exit 1
}

# Saves a token in Private. It's passed through the environment and piped as a template, so it never
# appears in a process listing.
save_token() {
	TOKEN="$2" jq -n --arg title "$1" '{
		title: $title,
		category: "API_CREDENTIAL",
		fields: [{id: "credential", type: "CONCEALED", label: "credential", value: env.TOKEN}]
	}' | op item create --vault Private - >/dev/null
}

###############################################################################
# Bootstrap                                                                   #
###############################################################################
echo -e "\n🥾 \033[1;35mBootstrapping ${host} from the ${branch} branch...\033[0m"
# -y like a local bootstrap, so it uninstalls anything not in apps.toml. -t and a downloaded file
# keep the terminal for sudo's password, where curl | bash would feed it the script. The download
# is checked first, since bash runs an empty script without complaint.
# shellcheck disable=SC2029 # The branch is expanded here on purpose.
ssh -t "${host}" "f=\$(mktemp) && curl -fsSL https://raw.githubusercontent.com/martimlobao/dotfiles/${branch}/bootstrap.sh -o \"\$f\" && bash \"\$f\" -b ${branch@Q} -y; s=\$?; rm -f \"\$f\"; exit \$s"

eval "$(op signin --account my.1password.com)"

###############################################################################
# SSH key for GitHub                                                          #
###############################################################################
echo -e "\n🔑 \033[1;35mSetting up ${host}'s GitHub SSH key...\033[0m"
# The key lives in Private, not Dev: only the Mac needs to read it, and agents on other hosts can
# read everything in Dev.
if ! op_exists item get "${key_item}" --vault Private; then
	op item create --category "SSH Key" --vault Private --title "${key_item}" \
		--ssh-generate-key ed25519 >/dev/null
	echo -e "✨ \033[1;32mCreated '${key_item}' in 1Password.\033[0m"
fi
public_key=$(op read "op://Private/${key_item}/public key")
public_key_body=$(awk '{print $1, $2}' <<<"${public_key}")

# gh's login doesn't include the scopes for adding keys unless asked for them.
scopes=$(gh api --include user | awk 'tolower($1) == "x-oauth-scopes:" {$1 = ""; print}')
if [[ ${scopes} != *admin:public_key* ]] || [[ ${scopes} != *admin:ssh_signing_key* ]]; then
	gh auth refresh --hostname github.com --scopes admin:public_key,admin:ssh_signing_key
fi
for type in authentication signing; do
	endpoint="user/keys"
	[[ ${type} == "signing" ]] && endpoint="user/ssh_signing_keys"
	# Read in full first: grep -q would stop reading early, and pipefail would count gh's broken pipe
	# as the key missing.
	keys=$(gh api --paginate "${endpoint}" --jq '.[].key')
	if grep -qxF "${public_key_body}" <<<"${keys}"; then
		echo -e "✅ \033[1;32mGitHub already has the key for ${type}.\033[0m"
	else
		printf '%s\n' "${public_key}" | gh ssh-key add - --title "${host}" --type "${type}"
	fi
done

# Where .gitconfig.agent expects the key, as on the Mac. Refuses to replace a different key that's
# already there. Each secret is read on the Mac before it's sent, so a failed read stops the run
# instead of handing the host an empty value.
private_key=$(op read "op://Private/${key_item}/private key?ssh-format=openssh")
printf '%s\n' "${private_key}" | remote sh -c '
	set -e
	umask 077
	mkdir -p ~/.config/git
	key=~/.config/git/agent_ed25519
	if [ -e "${key}" ]; then
		existing=$(ssh-keygen -y -f "${key}" | cut -d " " -f 1,2)
		if [ "${existing}" != "$1" ]; then
			echo "${key} already holds a different key; move it away and rerun." >&2
			exit 1
		fi
	fi
	tmp=$(mktemp "${key}.XXXXXX")
	cat >"${tmp}"
	mv "${tmp}" "${key}"
	printf "%s\n" "$2" >"${key}.pub"
' sh "${public_key_body}" "${public_key}"

# Trust GitHub's host keys up front, since an agent can't answer ssh's first-connection prompt.
# They come from GitHub's API over HTTPS, not from an unauthenticated ssh-keyscan, and replace any
# older ones so a retired key stops being trusted.
github_keys=$(gh api meta --jq '.ssh_keys[] | "github.com " + .')
printf '%s\n' "${github_keys}" | remote sh -c '
	set -e
	umask 077
	mkdir -p ~/.ssh
	touch ~/.ssh/known_hosts
	# Also removes hashed entries, which Debian writes by default.
	ssh-keygen -R github.com -f ~/.ssh/known_hosts >/dev/null 2>&1 || true
	cat >>~/.ssh/known_hosts
'
echo -e "✅ \033[1;32m${host} can push to GitHub with its own key.\033[0m"

###############################################################################
# Git identity                                                                #
###############################################################################
echo -e "\n👤 \033[1;35mSetting ${host}'s git identity...\033[0m"
# ~/.gitconfig.private is included last in ~/.gitconfig, so these win. The path is relative to the
# host's home, since remote() quotes its arguments and a ~ would expand on the Mac.
name=$(op read "op://Private/GitHub/name")
email=$(op read "op://Private/GitHub/email")
username=$(op read "op://Private/GitHub/username")
remote git config --file .gitconfig.private user.name "${name}"
remote git config --file .gitconfig.private user.email "${email}"
remote git config --file .gitconfig.private github.user "${username}"
# Agent shells switch to .gitconfig.agent in .zshenv, but the T3 Code service and your own shells
# don't, and 1Password's op-ssh-sign only exists on macOS. So everything on the host signs and
# pushes with the same key, using the agents' settings.
remote sh -c '
	set -e
	for key in user.signingKey gpg.ssh.program core.sshCommand; do
		git config --file ~/.gitconfig.private "${key}" "$(git config --file ~/.gitconfig.agent "${key}")"
	done
'
echo -e "✅ \033[1;32m${host} commits as you, signed with its key.\033[0m"

###############################################################################
# GitHub CLI                                                                  #
###############################################################################
echo -e "\n🐙 \033[1;35mSigning ${host} in to the GitHub CLI...\033[0m"
# git pushes with the host's SSH key, but gh (pull requests, issues) needs a token, and GitHub has
# no API to create one. So one classic token, made once by hand, is shared by every host. The Mac
# keeps its own login, since that one can add SSH keys to your account.
if op_exists item get "${gh_item}" --vault Private; then
	gh_token=$(op read "op://Private/${gh_item}/credential")
else
	# gh's minimum scopes, plus workflow so agents can push changes to GitHub Actions.
	url="https://github.com/settings/tokens/new?scopes=repo,read:org,gist,workflow"
	url+="&description=Agents%20on%20remote%20hosts"
	echo -e "🔗 \033[1;33mCreate a token in the page that just opened (pick an expiration), then" \
		"paste it here.\033[0m"
	open "${url}"
	read -rsp "🔑 Token: " gh_token
	echo
	# Checked before it's saved, since every later run would reuse a bad one.
	if ! GH_TOKEN="${gh_token}" gh api user --silent; then
		echo -e "❌ \033[1;31mGitHub doesn't accept that token. Rerun to paste it again.\033[0m" >&2
		exit 1
	fi
	save_token "${gh_item}" "${gh_token}"
	echo -e "✨ \033[1;32mSaved '${gh_item}' in 1Password.\033[0m"
fi
# A non-interactive ssh shell skips .zprofile, so Homebrew isn't on its PATH yet. Without a
# keyring, gh keeps the token in ~/.config/gh/hosts.yml, readable only by the user.
if ! printf '%s\n' "${gh_token}" | remote sh -c '
	PATH="/home/linuxbrew/.linuxbrew/bin:/opt/homebrew/bin:/usr/local/bin:${PATH}"
	gh auth login --hostname github.com --git-protocol ssh --with-token
'; then
	echo -e "❌ \033[1;31mGitHub refused '${gh_item}', maybe because it expired. Replace it in" \
		"1Password and rerun.\033[0m" >&2
	exit 1
fi
echo -e "✅ \033[1;32m${host} can use the GitHub CLI.\033[0m"

echo -e "\n✅ \033[1;32m${host} is set up.\033[0m"
