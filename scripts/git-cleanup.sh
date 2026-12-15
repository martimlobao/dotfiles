#!/usr/bin/env bash
set -eo pipefail

target=${1:-main}
if [[ $(git symbolic-ref -q HEAD) != "refs/heads/$target" ]]; then
	git checkout -q "$target"
fi

# Walk shared history once. Ask Git directly for ambiguous bases and tips
# omitted by --not HEAD (including already merged detached checkouts).
branch_bases() {
	cut -d ' ' -f1 <<<"$1" | git rev-list --stdin --not HEAD --boundary --parents --topo-order --reverse |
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
			[[ -n $base ]] || base=$(git merge-base HEAD "$tip") || continue
			echo "$tip $base"
		done
}

squash_candidates() {
	local common
	# Limit the search to history since the oldest shared base.
	common=$(cut -d ' ' -f2 <<<"$1" | sort -u | xargs git merge-base --octopus HEAD) || common=
	{
		git rev-list --no-merges HEAD ${common:+^"$common"}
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
	git for-each-ref --merged HEAD --format='-d %(objectname) %(refname:strip=2)' refs/heads/
	branches=$(
		git for-each-ref --no-merged HEAD --format='%(objectname) %(refname:strip=2)' refs/heads/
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
	awk 'NR == FNR { if ($1 == $2) merged[$1] = 1; next } $1 in merged { print "-d", $0 }' <(echo "$pairs") - <<<"$branches"
	pairs=$(awk '$1 != $2' <<<"$pairs")
	[[ -n $pairs ]] || return 0
	# File names only narrow the search. Git still verifies each combined patch.
	# shellcheck disable=SC2016
	matches=$(squash_candidates "$pairs" | xargs -P 8 -n 2 sh -c '
		[ -n "$1" ] || exit 0
		squash=$(git commit-tree "$1^{tree}" -p "$2" -m _) || exit 1
		case $(git cherry HEAD "$squash") in
			-*) echo "$1" ;;
		esac
	' sh)
	awk 'NR == FNR { matched[$1] = 1; next } $1 in matched { print "-D", $0 }' <(echo "$matches") - <<<"$branches"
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
	while read -r _ tip branch; do
		[[ $branch == "$target" ]] && continue
		for i in "${!paths[@]}"; do
			[[ $i != 0 && -n ${paths[i]} && ${paths[i]} != "$PWD" ]] || continue
			[[ $branch == "${refs[i]}" ]] || continue
			printf '%s\0' "${paths[i]}" "$tip" "${refs[i]}"
		done
	done
}

merged=$(merged_branches)
[[ -n $merged ]] || exit 0
removals <<<"$merged" | xargs -0 -P 4 -n 3 bash "$(dirname "$0")/git-cleanup-worktree.sh"

# Check tips again after directory removal and skip any branch still checked out.
regular=()
squashed=()
while read -r delete branch; do
	if [[ $delete == -d ]]; then
		regular+=("$branch")
	else
		squashed+=("$branch")
	fi
done < <(git for-each-ref --format='%(objectname) %(refname:strip=2) %(worktreepath)' refs/heads/ |
	awk 'NR == FNR { tip[$3] = $2; flag[$3] = $1; next }
		NF == 2 && $1 == tip[$2] { print flag[$2], $2 }' <(echo "$merged") -)
if ((${#regular[@]})); then git branch -d -- "${regular[@]}"; fi
if ((${#squashed[@]})); then git branch -D -- "${squashed[@]}"; fi
