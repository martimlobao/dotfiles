# GitHub fetches, pulls and pushes use the agent key (injected from 1Password by local.sh) for
# everyone, so nothing waits on a 1Password prompt. It comes first because ssh keeps the first value
# it finds. Commit signing stays separate: yours goes through 1Password, agents' through their key.
Host github.com
	IdentityFile ~/.config/git/agent_ed25519
	IdentitiesOnly yes
	IdentityAgent none

Host *
	IdentityAgent "~/Library/Group Containers/2BUA8C4S2C.com.1password/t/agent.sock"

Host {{ op://5ebyeb4rgmu73mcoodmzro4kyu/sbpc6n3eorvjrlpyzhioxuture/name }}
	HostName {{ op://5ebyeb4rgmu73mcoodmzro4kyu/sbpc6n3eorvjrlpyzhioxuture/URL }}
	User {{ op://5ebyeb4rgmu73mcoodmzro4kyu/sbpc6n3eorvjrlpyzhioxuture/username }}

Host {{ op://5ebyeb4rgmu73mcoodmzro4kyu/2zumvkvybp4oqesi7ls7g3ptqq/name }}
	HostName {{ op://5ebyeb4rgmu73mcoodmzro4kyu/2zumvkvybp4oqesi7ls7g3ptqq/URL }}
	User {{ op://5ebyeb4rgmu73mcoodmzro4kyu/2zumvkvybp4oqesi7ls7g3ptqq/username }}
	Port {{ op://5ebyeb4rgmu73mcoodmzro4kyu/2zumvkvybp4oqesi7ls7g3ptqq/port }}
	ProxyCommand {{ op://5ebyeb4rgmu73mcoodmzro4kyu/2zumvkvybp4oqesi7ls7g3ptqq/command }}

Host {{ op://5ebyeb4rgmu73mcoodmzro4kyu/exely6m4mmyhfy5chd7se7ph5a/name }}
	HostName {{ op://5ebyeb4rgmu73mcoodmzro4kyu/exely6m4mmyhfy5chd7se7ph5a/URL }}
	User {{ op://5ebyeb4rgmu73mcoodmzro4kyu/exely6m4mmyhfy5chd7se7ph5a/username }}
	Port {{ op://5ebyeb4rgmu73mcoodmzro4kyu/exely6m4mmyhfy5chd7se7ph5a/port }}
