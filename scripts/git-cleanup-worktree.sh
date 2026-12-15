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

[[ $(checkout_git rev-parse HEAD) == "$tip" ]] || exit 0
if [[ $ref == :* ]]; then
	if checkout_git symbolic-ref -q HEAD >/dev/null; then
		exit 0
	else
		[[ $? == 1 ]] || exit 0
	fi
else
	[[ $(checkout_git symbolic-ref -q HEAD) == "refs/heads/$ref" ]] || exit 0
fi
dir=$(checkout_git rev-parse --absolute-git-dir) || exit 0
for state in rebase-merge rebase-apply BISECT_START MERGE_HEAD CHERRY_PICK_HEAD REVERT_HEAD sequencer; do
	[[ ! -e $dir/$state ]] || exit 0
done

# Finder can write .DS_Store while Git is deleting the checkout. Only retry
# in the original directory after Git has removed its registration.
directory_id() {
	stat -c '%d:%i' "$path" 2>/dev/null || stat -f '%d:%i' "$path"
}

cleanup_remainder() (
	[[ -d $path && ! -L $path && $(directory_id) == "$original" ]] || return 1
	[[ ! -e $dir && ! -L $dir ]] || return 1
	nested=$(find "$path" -name .git -print -quit) || return 1
	[[ -z $nested ]] || return 1

	# Compare survivors with the original commit using a disposable index.
	# Deleted files are expected. Keep changed or unknown files for inspection.
	scratch=$(mktemp -d) || return 1
	trap 'rm -f -- "$scratch/index"; rmdir "$scratch"' EXIT
	export GIT_INDEX_FILE="$scratch/index" GIT_WORK_TREE="$path"
	git read-tree "$tip" || return 1
	git diff --quiet --no-ext-diff --diff-filter=d "$tip" -- || return 1
	others=$(git ls-files --others --directory --exclude-standard --exclude=.DS_Store) || return 1
	[[ -z $others && ! -L $path && $(directory_id) == "$original" ]] || return 1
	[[ ! -e $dir && ! -e $path/.git && ! -L $path/.git ]] || return 1
	rm -r -- "$path"
)

[[ -d $path && ! -L $path && -f $path/.git ]] || exit 0
original=$(directory_id)
# Never force a dirty or locked checkout. A partial failure can leave files
# behind even after the registration is gone.
if ! git worktree remove -- "$path"; then
	[[ ! -e $dir ]] || exit 0
fi
if [[ -e $path || -L $path ]]; then
	if ! cleanup_remainder || [[ -e $path || -L $path ]]; then
		echo "Worktree directory remains at $path. Inspect it before deleting." >&2
		exit 1
	fi
fi
echo "Removed $path"
