#!/usr/bin/env bash
set -eo pipefail

[[ -n ${1:-} ]] || exit 0
path=$1
tip=$2
ref=$3

# Aliases invoked from linked worktrees can inherit GIT_DIR.
checkout_git() (
	unset GIT_DIR GIT_WORK_TREE
	git -C "$path" "$@"
)

[[ -d $path && ! -L $path && -f $path/.git ]] || exit 0
dir=$(checkout_git rev-parse --absolute-git-dir) || exit 0

# Hold Git's index and HEAD locks through removal. Preparing a verify-only
# transaction also locks the branch HEAD points to. EOF releases the locks.
scratch=$(mktemp -d)
trap 'rm -f -- "$scratch/commands"; rmdir "$scratch"' EXIT
mkfifo "$scratch/commands"
exec 3< <(checkout_git update-ref --stdin <"$scratch/commands")
exec 4>"$scratch/commands"
printf 'verify HEAD %s\nprepare\n' "$tip" >&4
read -r response <&3 && [[ $response == 'prepare: ok' ]] || exit 1
(
	set -C
	: >"$dir/index.lock"
) || exit 0
trap 'rm -f -- "$dir/index.lock" "$scratch/commands"; rmdir "$scratch"' EXIT

if [[ $ref == :* ]]; then
	if checkout_git symbolic-ref -q HEAD >/dev/null; then
		exit 0
	else
		[[ $? == 1 ]] || exit 0
	fi
else
	[[ $(checkout_git symbolic-ref -q HEAD) == "refs/heads/$ref" ]] || exit 0
fi
for state in rebase-merge rebase-apply BISECT_START MERGE_HEAD CHERRY_PICK_HEAD REVERT_HEAD sequencer; do
	[[ ! -e $dir/$state ]] || exit 0
done

# Finder may leave metadata behind. Stay in the original directory and
# never recursively delete surviving checkout files or newly written data.
cleanup_remainder() (
	[[ ! -e $dir && ! -L $dir && ! -L $path ]] || return 1
	[[ . -ef $path && ! -e .git && ! -L .git ]] || return 1
	find . -depth -mindepth 1 -type f -name .DS_Store -delete || return 1
	find . -depth -mindepth 1 -type d -empty -delete || return 1
	rmdir -- "$path"
)

[[ $(git show-ref --verify --hash "$CLEANUP_TARGET_REF") == "$CLEANUP_TARGET_TIP" ]] || exit 1
repo=$PWD
cd -P -- "$path"
if ! git -C "$repo" worktree remove -- "$path"; then
	[[ ! -e $dir ]] || exit 0
fi
if [[ -e $path || -L $path ]]; then
	if ! cleanup_remainder || [[ -e $path || -L $path ]]; then
		echo "Worktree directory remains at $path. Inspect it before deleting." >&2
		exit 1
	fi
fi
echo "Removed $path"
