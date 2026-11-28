#!/usr/bin/env bash
# The single-quoted sh -c scripts run on the host, so their variables expand there.
# shellcheck disable=SC2016

# Root is $DOTPATH if it exists, otherwise the parent directory of this script
root=$(realpath "${DOTPATH:-$(dirname "$(realpath "$0")")/../}")

# Source the bash_traceback.sh file
source "${root}/bash_traceback.sh"

###############################################################################
# Set up a machine reached over SSH to work unattended                        #
###############################################################################
# Run from the Mac. A headless host can't unlock 1Password, so the Mac reads each secret and sends
# it over SSH. The host gets:
# - its own SSH key, kept in 1Password, which GitHub accepts for pushing and for signed commits
# - a token for a read-only 1Password service account on the Dev vault, so `op run` works there
# - the git identity from 1Password
# Rerunning is safe, and after reinstalling a host it gets the same key and token back.

host=${1-}
if [[ -z ${host} ]] || [[ ${host} == -* ]]; then
	echo "Usage: remote-setup <ssh-host>" >&2
	exit 1
fi
vault="Dev"
key_item="${host} GitHub SSH Key"
token_item="${host} 1Password Service Account"

if ! ssh -o BatchMode=yes -o ConnectTimeout=10 "${host}" true; then
	echo -e "❌ \033[1;31mCan't reach ${host} over SSH. Is 1Password unlocked?\033[0m" >&2
	exit 1
fi
eval "$(op signin --account my.1password.com)"

# Runs a command on the host. Arguments are quoted here, so values with spaces survive the remote
# shell.
remote() {
	local command
	printf -v command '%q ' "$@"
	# shellcheck disable=SC2029 # Expanding here is the point: command is already quoted.
	ssh "${host}" "${command}"
}

###############################################################################
# SSH key for GitHub                                                          #
###############################################################################
echo -e "\n🔑 \033[1;35mSetting up ${host}'s GitHub SSH key...\033[0m"
# The key lives in Private, not Dev: only the Mac needs to read it, and agents on other hosts can
# read everything in Dev.
if ! op item get "${key_item}" --vault Private >/dev/null 2>&1; then
	op item create --category "SSH Key" --vault Private --title "${key_item}" \
		--ssh-generate-key ed25519 >/dev/null
	echo -e "✨ \033[1;32mCreated '${key_item}' in 1Password.\033[0m"
fi
public_key=$(op read "op://Private/${key_item}/public key")
public_key_body=$(awk '{print $1, $2}' <<<"${public_key}")

# gh's login doesn't include the scopes for managing keys unless asked for them.
if ! gh api user/keys >/dev/null 2>&1 || ! gh api user/ssh_signing_keys >/dev/null 2>&1; then
	gh auth refresh --hostname github.com --scopes admin:public_key,admin:ssh_signing_key
fi
for type in authentication signing; do
	endpoint="user/keys"
	[[ ${type} == "signing" ]] && endpoint="user/ssh_signing_keys"
	if gh api --paginate "${endpoint}" --jq '.[].key' | grep -qxF "${public_key_body}"; then
		echo -e "✅ \033[1;32mGitHub already has the key for ${type}.\033[0m"
	else
		printf '%s\n' "${public_key}" | gh ssh-key add - --title "${host}" --type "${type}"
	fi
done

# The default key name, so ssh offers it to GitHub without any ssh config. Refuses to replace a
# different key that's already there.
op read "op://Private/${key_item}/private key?ssh-format=openssh" | remote sh -c '
	set -e
	umask 077
	mkdir -p ~/.ssh
	if [ -e ~/.ssh/id_ed25519 ]; then
		existing=$(ssh-keygen -y -f ~/.ssh/id_ed25519 | cut -d " " -f 1,2)
		if [ "${existing}" != "$1" ]; then
			echo "~/.ssh/id_ed25519 already holds a different key; move it away and rerun." >&2
			exit 1
		fi
	fi
	tmp=$(mktemp ~/.ssh/.id_ed25519.XXXXXX)
	cat >"${tmp}"
	mv "${tmp}" ~/.ssh/id_ed25519
	printf "%s\n" "$2" >~/.ssh/id_ed25519.pub
' sh "${public_key_body}" "${public_key}"

# Trust GitHub's host keys up front, since an agent can't answer ssh's first-connection prompt.
# They come from GitHub's API over HTTPS, not from an unauthenticated ssh-keyscan.
gh api meta --jq '.ssh_keys[] | "github.com " + .' | remote sh -c '
	set -e
	touch ~/.ssh/known_hosts
	while read -r line; do
		grep -qxF "${line}" ~/.ssh/known_hosts || printf "%s\n" "${line}" >>~/.ssh/known_hosts
	done
'
echo -e "✅ \033[1;32m${host} can push to GitHub with its own key.\033[0m"

###############################################################################
# Git identity                                                                #
###############################################################################
echo -e "\n👤 \033[1;35mSetting ${host}'s git identity...\033[0m"
# ~/.gitconfig.private is included last in ~/.gitconfig, so these win. Commits are signed with the
# host's key through git's own ssh-keygen, since 1Password's op-ssh-sign only exists on macOS.
for setting in \
	"user.name=$(op read "op://Private/GitHub/name")" \
	"user.email=$(op read "op://Private/GitHub/email")" \
	"github.user=$(op read "op://Private/GitHub/username")" \
	"user.signingKey=~/.ssh/id_ed25519" \
	"gpg.ssh.program=ssh-keygen"; do
	remote git config --file .gitconfig.private "${setting%%=*}" "${setting#*=}"
done
echo -e "✅ \033[1;32m${host} commits as you, signed with its key.\033[0m"

###############################################################################
# 1Password service account                                                   #
###############################################################################
echo -e "\n🔐 \033[1;35mSetting up ${host}'s 1Password service account...\033[0m"
if ! op vault get "${vault}" >/dev/null 2>&1; then
	op vault create "${vault}" >/dev/null
	echo -e "✨ \033[1;32mCreated the ${vault} vault in 1Password.\033[0m"
fi
# 1Password only shows a service account's token once, so it's kept in Private for reruns.
if ! token=$(op read "op://Private/${token_item}/credential" 2>/dev/null); then
	token=$(op service-account create "${host}" --vault "${vault}:read_items" --raw)
	# Piped as a template, so the token never appears in a process listing.
	jq -n --arg title "${token_item}" --arg token "${token}" '{
		title: $title,
		category: "API_CREDENTIAL",
		fields: [{id: "credential", type: "CONCEALED", label: "credential", value: $token}]
	}' | op item create --vault Private - >/dev/null
	echo -e "✨ \033[1;32mCreated a read-only service account for ${host} on ${vault}.\033[0m"
fi

# Shells read the token from ~/.config/op (see .exports), and the T3 Code service from its
# service.env, whose values are literal.
printf '%s\n' "${token}" | remote sh -c '
	set -e
	umask 077
	mkdir -p ~/.config/op ~/.t3
	cat >~/.config/op/service-account-token
	touch ~/.t3/service.env
	{
		grep -v "^OP_SERVICE_ACCOUNT_TOKEN=" ~/.t3/service.env || true
		printf "OP_SERVICE_ACCOUNT_TOKEN=%s\n" "$(cat ~/.config/op/service-account-token)"
	} >~/.t3/service.env.tmp
	mv ~/.t3/service.env.tmp ~/.t3/service.env
	systemctl --user try-restart t3code.service 2>/dev/null || true
'
echo -e "✅ \033[1;32m${host} can read the ${vault} vault.\033[0m"

echo -e "\n✅ \033[1;32m${host} is set up.\033[0m"
