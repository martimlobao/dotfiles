#!/usr/bin/env bash
# 1Password helpers sourced by local.sh and remote.sh, which sign in to op first.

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

# Prints the token of a machine's read-only service account on the Dev vault, which lets its agents
# run `op run` without a 1Password prompt. Creates the vault and the account the first time.
service_account_token() {
	local machine="$1"
	local vault="Dev"
	local item="${machine} 1Password Service Account"
	local token
	if ! op_exists vault get "${vault}"; then
		op vault create "${vault}" >/dev/null
		echo -e "✨ \033[1;32mCreated the ${vault} vault in 1Password.\033[0m" >&2
	fi
	# 1Password only shows a service account's token once, so it's kept in Private for reruns.
	if op_exists item get "${item}" --vault Private; then
		op read "op://Private/${item}/credential"
		return
	fi
	token=$(op service-account create "${machine}" --vault "${vault}:read_items" --raw)
	if ! save_token "${item}" "${token}"; then
		echo -e "❌ \033[1;31mCouldn't save the token. Delete the '${machine}' service account in" \
			"1Password (Developer > Service Accounts), since its token is lost, and rerun.\033[0m" >&2
		exit 1
	fi
	echo -e "✨ \033[1;32mCreated a read-only service account for ${machine} on ${vault}.\033[0m" >&2
	printf '%s\n' "${token}"
}
