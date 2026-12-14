#!/usr/bin/env bash

# Root is $DOTPATH if it exists, otherwise the parent directory of this script
root=$(realpath "${DOTPATH:-$(dirname "$(realpath "$0")")/../}")

# Source the bash_traceback.sh file
source "${root}/bash_traceback.sh"

set -o pipefail

###############################################################################
# Update dotfiles                                                             #
###############################################################################

function dotlink() {
	local linkme_root="${root}/linkme"
	# Skill folders are linked whole: Codex ignores a SKILL.md that is itself a symlink, but
	# follows symlinked skill folders.
	local skills_root="${linkme_root}/.agents/skills"

	if ! find "${linkme_root}" -mindepth 1 -type d -not -path "${skills_root}/*" -print0 |
		while IFS= read -r -d '' dir; do
			relative_dir="${dir#"${linkme_root}/"}"
			mkdir -p "${HOME}/${relative_dir}" || exit 1
		done; then
		echo -e "❌ \033[1;31mFailed to create directories from linkme/.\033[0m" >&2
		return 1
	fi

	if ! {
		find "${linkme_root}" -type f -not -name '.DS_Store' -not -path "${skills_root}/*/*" -print0 &&
			find "${skills_root}" -mindepth 1 -maxdepth 1 -type d -print0
	} |
		while IFS= read -r -d '' file; do
			relative_file="${file#"${linkme_root}/"}"
			# ln can't replace a real directory (e.g. a skill folder from older syncs), so drop it.
			if [[ -d ${HOME}/${relative_file} && ! -L ${HOME}/${relative_file} ]]; then
				rm -rf "${HOME:?}/${relative_file}" || exit 1
			fi
			echo -e "\033[1;32m✅ Linked linkme/${relative_file} -> ~/${relative_file}\033[0m"
			ln -fvns "${linkme_root}/${relative_file}" "${HOME}/${relative_file}" 1>/dev/null || exit 1
		done; then
		echo -e "❌ \033[1;31mFailed to link files from linkme/.\033[0m" >&2
		return 1
	fi

	# Symlinks in linkme/ are recreated as-is, so a relative link like ~/.codex/skills ->
	# ../.agents/skills resolves inside $HOME rather than inside the repo.
	if ! find "${linkme_root}" -type l -not -path "${skills_root}/*/*" -print0 |
		while IFS= read -r -d '' link; do
			relative_link="${link#"${linkme_root}/"}"
			if [[ -d ${HOME}/${relative_link} && ! -L ${HOME}/${relative_link} ]]; then
				echo -e "❌ \033[1;31m~/${relative_link} is a real directory; move its contents and remove it.\033[0m" >&2
				exit 1
			fi
			echo -e "\033[1;32m✅ Linked ~/${relative_link} -> $(readlink "${link}")\033[0m"
			ln -fvns "$(readlink "${link}")" "${HOME}/${relative_link}" 1>/dev/null || exit 1
		done; then
		echo -e "❌ \033[1;31mFailed to recreate symlinks from linkme/.\033[0m" >&2
		return 1
	fi
}

function dotunlink() {
	if ! rsync -av --exclude='.DS_Store' "${root}/linkme/" "${HOME}" |
		awk '/building file list ... done/ { next } /^$/ { exit } !/\/$/ { printf "\033[1;32m🔙 Restored %s\033[0m\n", $0; }'; then
		echo -e "❌ \033[1;31mFailed to restore files from linkme/.\033[0m" >&2
		return 1
	fi
}

# Copy all files from copyme/ to $HOME
if [[ ${1-} == "unlink" ]]; then
	echo -e "📋 \033[1;34mRestoring dotfiles...\033[0m"
	if ! dotunlink; then
		exit 1
	fi
else
	echo -e "🔗 \033[1;34mLinking dotfiles...\033[0m"
	if [[ ${1-} != "-y" ]] && [[ ${1-} != "--yes" ]]; then
		read -rp $'❓ \e[1;31mOverwrite existing dotfiles with symlinks to stored dotfiles? (y/n)\e[0m ' LINK
	else
		LINK="y"
	fi

	if [[ ${LINK} =~ ^[Yy]$ ]]; then
		if ! dotlink; then
			exit 1
		fi
	fi
fi

# shellcheck source=/dev/null
source "${HOME}/.zprofile"
