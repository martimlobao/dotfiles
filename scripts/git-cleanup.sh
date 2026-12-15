#!/usr/bin/env bash
set -eo pipefail

target=${1:-main}
CLEANUP_TARGET_REF="refs/heads/$target"
if ! git check-ref-format "$CLEANUP_TARGET_REF" || ! CLEANUP_TARGET_TIP=$(git show-ref --verify --hash "$CLEANUP_TARGET_REF"); then
	echo "Specify an existing local branch with git cleanup <branch>." >&2
	exit 1
fi
export CLEANUP_TARGET_REF CLEANUP_TARGET_TIP

# Walk shared history once. Ask Git directly for ambiguous bases and tips
# omitted from the history walk (including already merged detached checkouts).
branch_bases() {
	cut -d ' ' -f1 <<<"$1" | git rev-list --stdin --not "$CLEANUP_TARGET_TIP" --boundary --parents --topo-order --reverse |
		awk '
			NR == FNR { tips[$1] = 1; next }
			END { for (tip in tips) print tip, base[tip] }
			/^-/{ h = substr($1, 2); base[h] = h; next }
			{
				base[$1] = base[$2]
				for (i = 3; i <= NF; i++)
					if (base[$i] != base[$1]) base[$1] = ""
			}
		' <(echo "$1") - |
		while read -r tip base; do
			[[ -n $base ]] || base=$(git merge-base "$CLEANUP_TARGET_TIP" "$tip") || continue
			echo "$tip $base"
		done
}

squash_candidates() {
	local common
	# Limit the search to history since the oldest shared base.
	common=$(cut -d ' ' -f2 <<<"$1" | sort -u | xargs git merge-base --octopus "$CLEANUP_TARGET_TIP") || common=
	# If xargs split the input, no single result bounds the whole search.
	[[ $common != *$'\n'* ]] || common=
	{
		git rev-list --no-merges "$CLEANUP_TARGET_TIP" ${common:+^"$common"}
		echo "$1"
	} | git diff-tree --stdin -r --raw --no-renames --no-abbrev |
		awk '
			NR == FNR { base[$1] = $2; next }
			function finish() {
				if (!paths) return
				if (!(tip in base)) seen[paths] = 1
				else if (paths in seen) print tip, base[tip]
			}
			/^:/ { sub(/^[^\t]*\t/, ""); paths = paths "\n" $0; next }
			{ finish(); tip = $0; paths = "" }
			END { finish() }
		' <(echo "$1") -
}

merged_branches() {
	local branches pairs matches
	git for-each-ref --merged "$CLEANUP_TARGET_TIP" --format='%(objectname) %(refname:strip=2) %(upstream:trackshort)' refs/heads/
	branches=$(
		git for-each-ref --no-merged "$CLEANUP_TARGET_TIP" --format='%(objectname) %(refname:strip=2)' refs/heads/
		for i in "${!paths[@]}"; do
			if [[ ${refs[i]} == :* && -n ${paths[i]} ]]; then
				echo "${heads[i]} ${refs[i]}"
			fi
		done
	)
	[[ -n $branches ]] || return 0
	pairs=$(branch_bases "$branches")
	[[ -n $pairs ]] || return 0
	# A detached commit already on the target is its own merge base.
	awk 'NR == FNR { if ($1 == $2) merged[$1] = 1; next } $1 in merged { print }' <(echo "$pairs") - <<<"$branches"
	pairs=$(awk '$1 != $2' <<<"$pairs")
	[[ -n $pairs ]] || return 0
	# File names only narrow the search. Git still verifies each combined patch.
	# shellcheck disable=SC2016
	matches=$(squash_candidates "$pairs" | xargs -P 8 -n 2 sh -c '
		[ -n "$1" ] || exit 0
		squash=$(git commit-tree "$1^{tree}" -p "$2" -m _) || exit 1
		case $(git cherry "$CLEANUP_TARGET_TIP" "$squash") in
			-*) echo "$1" ;;
		esac
	' sh)
	awk 'NR == FNR { matched[$1] = 1; next } $1 in matched { print }' <(echo "$matches") - <<<"$branches"
}

# A colon cannot occur in a branch name, so :index uniquely identifies a detached checkout.
paths=()
refs=()
heads=()
while IFS= read -r -d '' field; do
	case $field in
	"worktree "*)
		i=${#paths[@]}
		paths[i]=${field#worktree }
		refs[i]=""
		;;
	"HEAD "*) heads[i]=${field#HEAD } ;;
	"branch "*) refs[i]=${field#branch refs/heads/} ;;
	detached) refs[i]=:$i ;;
	locked | "locked "*) paths[i]="" ;;
	esac
done < <(git worktree list --porcelain -z)

removals() {
	while read -r tip branch; do
		[[ $branch == "$target" ]] && continue
		for i in "${!paths[@]}"; do
			[[ $i != 0 && -n ${paths[i]} && ${paths[i]} != "$PWD" ]] || continue
			[[ $branch == "${refs[i]}" ]] || continue
			printf '%s\0' "${paths[i]}" "$tip" "${refs[i]}"
		done
	done
}

matches=$(merged_branches)
# Preserve git branch -d's upstream check without blocking independent squashes.
status=0
merged=
while read -r tip branch tracking; do
	[[ -n $branch && $branch != "$target" ]] || continue
	if [[ $tracking == *'>'* ]]; then
		echo "Keeping $branch because its upstream lacks local commits." >&2
		status=1
		continue
	fi
	merged+="$tip $branch"$'\n'
done <<<"$matches"
[[ -n $merged ]] || exit "$status"
removals <<<"$merged" | xargs -0 -P 4 -n 3 bash "$(dirname "$0")/git-cleanup-worktree.sh"

# Refuse the whole transaction if the target or any candidate has moved.
# update-ref bypasses git branch's protection for checked-out branches.
common_dir=$(git rev-parse --path-format=absolute --git-common-dir)
protected=("$CLEANUP_TARGET_REF")
for state in "$common_dir" "$common_dir"/worktrees/*; do
	for file in "$state"/rebase-{merge,apply}/head-name "$state"/rebase-merge/update-refs "$state"/BISECT_START; do
		[[ -f $file ]] || continue
		while IFS= read -r name; do
			protected+=("refs/heads/${name#refs/heads/}")
		done <"$file"
	done
done
available=$(git for-each-ref --format='%(if)%(worktreepath)%(symref)%(then)%(else)%(refname)%(end)' refs/heads/)
deletes=$(awk '
	NR == FNR { tip["refs/heads/" $2] = $1; next }
	NF == 1 && $1 in tip { print "delete", $1, tip[$1] }
' <(echo "$merged") - <<<"$available" | awk 'NR == FNR { keep[$1] = 1; next } !($2 in keep)' <(printf '%s\n' "${protected[@]}") -)
[[ -n $deletes ]] || exit "$status"
printf 'verify %s %s\n%s\n' "$CLEANUP_TARGET_REF" "$CLEANUP_TARGET_TIP" "$deletes" | git update-ref --no-deref --stdin
while read -r _ ref _; do
	echo "Deleted branch ${ref#refs/heads/}"
done <<<"$deletes"
exit "$status"
